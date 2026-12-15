import 'package:flutter/foundation.dart';

import '../models/contact_group.dart';
import '../services/api_client.dart';

class GroupsState extends ChangeNotifier {
  GroupsState(this._client);

  final ApiClient _client;

  List<ContactGroup> groups = [];
  bool loading = false;
  String? error;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final json = await _client.request('GET', '/groups');
      groups = ((json['groups'] as List?) ?? [])
          .map((e) => ContactGroup.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<ContactGroup> getGroup(String id) async {
    final json = await _client.request('GET', '/groups/$id');
    return ContactGroup.fromJson(json['group'] as Map<String, dynamic>);
  }

  Future<ContactGroup> createGroup(Map<String, dynamic> body) async {
    final json = await _client.request('POST', '/groups', body: body);
    final group = ContactGroup.fromJson(json['group'] as Map<String, dynamic>);
    groups = [group, ...groups.where((g) => g.id != group.id)];
    notifyListeners();
    return group;
  }

  Future<ContactGroup> updateGroup(String id, Map<String, dynamic> body) async {
    final json = await _client.request('PATCH', '/groups/$id', body: body);
    final group = ContactGroup.fromJson(json['group'] as Map<String, dynamic>);
    groups = groups.map((g) => g.id == id ? group : g).toList();
    notifyListeners();
    return group;
  }

  Future<ContactGroup> logMessage(String id) async {
    final json = await _client.request('POST', '/groups/$id/message');
    final group = ContactGroup.fromJson(json['group'] as Map<String, dynamic>);
    groups = groups.map((g) => g.id == id ? group : g).toList();
    notifyListeners();
    return group;
  }

  Future<ContactGroup> snooze(String id, int days) async {
    final json = await _client.request(
      'POST',
      '/groups/$id/snooze',
      body: {'days': days},
    );
    final group = ContactGroup.fromJson(json['group'] as Map<String, dynamic>);
    groups = groups.map((g) => g.id == id ? group : g).toList();
    notifyListeners();
    return group;
  }

  Future<void> deleteGroup(String id) async {
    await _client.request('DELETE', '/groups/$id');
    groups = groups.where((g) => g.id != id).toList();
    notifyListeners();
  }
}
