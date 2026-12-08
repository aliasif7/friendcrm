import 'package:flutter/foundation.dart';

import '../models/contact.dart';
import '../services/api_client.dart';

class ContactsState extends ChangeNotifier {
  ContactsState(this._client);

  final ApiClient _client;

  HomeBuckets home = HomeBuckets(overdue: [], due: [], upcoming: []);
  List<Contact> active = [];
  List<Contact> archived = [];
  bool loadingHome = false;
  bool loadingContacts = false;
  String? error;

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

  Future<Contact> createContact(Map<String, dynamic> body) async {
    final json = await _client.request('POST', '/contacts', body: body);
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  Future<Contact> updateContact(String id, Map<String, dynamic> body) async {
    final json = await _client.request('PATCH', '/contacts/$id', body: body);
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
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
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  Future<Contact> snooze(String id, int days) async {
    final json = await _client.request(
      'POST',
      '/contacts/$id/snooze',
      body: {'days': days},
    );
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
    await Future.wait([refreshHome(), refreshContacts()]);
    return contact;
  }

  Future<Contact> archive(String id) async {
    final json = await _client.request('POST', '/contacts/$id/archive');
    final contact = Contact.fromJson(json['contact'] as Map<String, dynamic>);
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
