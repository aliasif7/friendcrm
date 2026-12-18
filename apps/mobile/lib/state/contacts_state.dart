import 'package:flutter/foundation.dart';

import '../models/contact.dart';
import '../services/api_client.dart';
import '../services/reach_out_texts.dart';
import '../services/share_ingest.dart';

class ContactsState extends ChangeNotifier {
  ContactsState(this._client);

  final ApiClient _client;

  HomeBuckets home = HomeBuckets(overdue: [], due: [], upcoming: [], warm: []);
  List<Contact> active = [];
  List<Contact> archived = [];
  bool loadingHome = false;
  bool loadingContacts = false;
  String? error;

  /// Set briefly after a reach-out so the avatar can pulse.
  String? lastLoggedContactId;
  DateTime? lastLoggedAt;

  bool recentlyLogged(String contactId) {
    if (lastLoggedContactId != contactId || lastLoggedAt == null) return false;
    return DateTime.now().difference(lastLoggedAt!) < const Duration(seconds: 2);
  }

  Future<void> refreshHome() async {
    loadingHome = true;
    error = null;
    notifyListeners();
    try {
      final json = await _client.request('GET', '/home');
      home = HomeBuckets.fromJson(json);
    } catch (e) {
      error = e.toString();
    } finally {
      loadingHome = false;
      notifyListeners();
    }
  }

  Future<void> refreshContacts({String? q, String status = 'active'}) async {
    loadingContacts = true;
    error = null;
    notifyListeners();
    try {
      final json = await _client.request(
        'GET',
        '/contacts',
        query: {
          'status': status,
          'sort': 'due_soonest',
          if (q != null && q.isNotEmpty) 'q': q,
        },
      );
      final list = ((json['contacts'] as List?) ?? [])
          .map((e) => Contact.fromJson(e as Map<String, dynamic>))
          .toList();
      if (status == 'archived') {
        archived = list;
      } else {
        active = list;
      }
    } catch (e) {
      error = e.toString();
    } finally {
      loadingContacts = false;
      notifyListeners();
    }
  }

  Future<Contact> getContact(String id) async {
    final json = await _client.request('GET', '/contacts/$id');
    return Contact.fromJson(json['contact'] as Map<String, dynamic>);
  }

  Future<List<ReachOutEvent>> getReachOuts(String id) async {
    final json = await _client.request('GET', '/contacts/$id/reach-outs');
    return ((json['reachOuts'] as List?) ?? [])
        .map((e) => ReachOutEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  List<Contact> _replaceOrPrepend(List<Contact> list, Contact contact) {
    final out = <Contact>[];
    var found = false;
    for (final c in list) {
      if (c.id == contact.id) {
        out.add(contact);
        found = true;
      } else {
        out.add(c);
      }
    }
    if (!found) out.insert(0, contact);
    return out;
  }

  List<Contact> _withoutId(List<Contact> list, String id) =>
      list.where((c) => c.id != id).toList();

  /// Immediately patch list/home caches so tiles show new cadenceDays before refetch.
  void upsertContact(Contact contact) {
    if (contact.archivedAt != null) {
      active = _withoutId(active, contact.id);
      archived = _replaceOrPrepend(_withoutId(archived, contact.id), contact);
    } else {
      archived = _withoutId(archived, contact.id);
      active = _replaceOrPrepend(_withoutId(active, contact.id), contact);
    }

    // Rebuild Home buckets from current lists + updated contact membership.
    final overdue = _withoutId(home.overdue, contact.id);
    final due = _withoutId(home.due, contact.id);
    final upcoming = _withoutId(home.upcoming, contact.id);
    final warm = _withoutId(home.warm, contact.id);
    if (contact.archivedAt == null) {
      switch (contact.homeBucket) {
        case 'overdue':
          overdue.insert(0, contact);
        case 'due':
          due.insert(0, contact);
        case 'upcoming':
          upcoming.insert(0, contact);
        case 'ok':
          warm.insert(0, contact);
        default:
          // No cadence (null bucket) still belongs on Home under warm.
          warm.insert(0, contact);
      }
    }

    home = HomeBuckets(
      overdue: overdue,
      due: due,
      upcoming: upcoming,
      warm: warm,
      dueGroups: home.dueGroups,
      upcomingGroups: home.upcomingGroups,
      activeCount: home.activeCount,
      okCount: home.okCount,
    );
    notifyListeners();
  }

  Future<Contact> createContact(
    Map<String, dynamic> body, {
    bool refreshLists = true,
  }) async {
    final json = await _client.request('POST', '/contacts', body: body);
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    if (refreshLists) {
      await Future.wait([refreshHome(), refreshContacts()]);
    }
    return contact;
  }

  Future<Contact> updateContact(String id, Map<String, dynamic> body) async {
    final json = await _client.request('PATCH', '/contacts/$id', body: body);
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  Future<Contact> logReachOut(String id, {String? note}) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/reach-outs',
      body: {if (note != null && note.isNotEmpty) 'note': note},
    );
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    lastLoggedContactId = id;
    lastLoggedAt = DateTime.now();
    upsertContact(contact);
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  /// Parse a LinkedIn share / screenshot and suggest friend matches.
  Future<ShareInterpretResult> interpretShare(SharePayload payload) async {
    final json = await _client.request(
      'POST',
      '/share/interpret',
      body: shareInterpretBody(payload),
      // Vision + Claude can exceed the default 12s client timeout.
      requestTimeout: const Duration(seconds: 45),
    );
    final extract = ShareExtract.fromJson(
      json['extract'] as Map<String, dynamic>? ?? const {},
    );
    final matches = ((json['matches'] as List?) ?? [])
        .map((e) => ShareMatch.fromJson(e as Map<String, dynamic>))
        .toList();
    return ShareInterpretResult(
      extract: extract,
      matches: matches,
      canAutoSave: json['canAutoSave'] as bool? ?? false,
    );
  }

  /// Confirm a share: learn identity maps, save life update, skip duplicates.
  Future<ShareConfirmResult> confirmShare({
    required String contactId,
    required String summary,
    required String updateType,
    String? personName,
    String? linkedinUrl,
    String? instagramHandle,
    String? sourceUrl,
    String? imageData,
  }) async {
    final json = await _client.request(
      'POST',
      '/share/confirm',
      body: {
        'contactId': contactId,
        'summary': summary,
        'updateType': updateType,
        if (personName != null && personName.isNotEmpty) 'personName': personName,
        if (linkedinUrl != null && linkedinUrl.isNotEmpty) 'linkedinUrl': linkedinUrl,
        if (instagramHandle != null && instagramHandle.isNotEmpty)
          'instagramHandle': instagramHandle,
        if (sourceUrl != null && sourceUrl.isNotEmpty) 'sourceUrl': sourceUrl,
        if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
      },
    );
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    return ShareConfirmResult(
      reachOut: ReachOutEvent.fromJson(json['reachOut'] as Map<String, dynamic>),
      contact: contact,
      duplicate: json['duplicate'] as bool? ?? false,
    );
  }

  /// Undo a share life update (high-confidence auto-save snackbar).
  Future<void> undoShareLifeUpdate(String eventId) async {
    await _client.request('DELETE', '/share/life-updates/$eventId');
  }

  /// Manual life update (does not count as a hello / change cadence).
  Future<ReachOutEvent> addLifeUpdate(
    String id, {
    required String summary,
    required String updateType,
    String? sourceUrl,
    String? imageData,
  }) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/life-updates',
      body: {
        'summary': summary,
        'updateType': updateType,
        if (sourceUrl != null && sourceUrl.isNotEmpty) 'sourceUrl': sourceUrl,
        if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
      },
    );
    return ReachOutEvent.fromJson(json['reachOut'] as Map<String, dynamic>);
  }

  /// Remove one saved life update. Does not change cadence.
  Future<void> deleteLifeUpdate(String contactId, String eventId) async {
    await _client.request(
      'DELETE',
      '/contacts/$contactId/life-updates/$eventId',
    );
  }

  /// AI (or template) SMS drafts for a life update.
  Future<({List<ReachOutTextOption> options, String source})> fetchMessageDrafts(
    String id, {
    required String summary,
    required String updateType,
    String? company,
    String? role,
    int? years,
  }) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/message-drafts',
      body: {
        'kind': 'life_update',
        'summary': summary,
        'updateType': updateType,
        if (company != null && company.isNotEmpty) 'company': company,
        if (role != null && role.isNotEmpty) 'role': role,
        'years': ?years,
      },
      requestTimeout: const Duration(seconds: 25),
    );
    return _draftsFromJson(json);
  }

  /// AI (or template) SMS drafts for a normal reach-out.
  Future<({List<ReachOutTextOption> options, String source})> fetchReachOutDrafts(
    String id,
  ) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/message-drafts',
      body: {'kind': 'reach_out'},
      requestTimeout: const Duration(seconds: 25),
    );
    return _draftsFromJson(json);
  }

  ({List<ReachOutTextOption> options, String source}) _draftsFromJson(
    Map<String, dynamic> json,
  ) {
    final source = json['source'] as String? ?? 'template';
    final options = ((json['options'] as List?) ?? [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return ReachOutTextOption(
            id: m['id'] as String? ?? 'opt',
            label: m['label'] as String? ?? 'Suggestion',
            body: m['body'] as String? ?? '',
          );
        })
        .where((o) => o.body.trim().isNotEmpty)
        .toList();
    return (options: options, source: source);
  }

  Future<Contact> snooze(String id, int days) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/snooze',
      body: {'days': days},
    );
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  Future<Contact> archive(String id) async {
    final json = await _client.request('POST', '/contacts/$id/archive');
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    await Future.wait([
      refreshHome(),
      refreshContacts(),
      refreshContacts(status: 'archived'),
    ]);
    return contact;
  }

  Future<Contact> restore(String id) async {
    final json = await _client.request('POST', '/contacts/$id/restore');
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    upsertContact(contact);
    await Future.wait([
      refreshHome(),
      refreshContacts(),
      refreshContacts(status: 'archived'),
    ]);
    return contact;
  }

  Future<void> deleteContact(String id) async {
    await _client.request('DELETE', '/contacts/$id');
    await Future.wait([
      refreshHome(),
      refreshContacts(),
      refreshContacts(status: 'archived'),
    ]);
  }
}
