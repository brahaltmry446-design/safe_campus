import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'campus_client.dart';

String get _server {
  const provided = String.fromEnvironment('API_BASE_URL');
  if (provided.isNotEmpty) return provided.replaceFirst(RegExp(r'/+$'), '');
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:5000/api';
  }
  return 'http://localhost:5000/api';
}

class DeviceTokenStore implements TokenStore {
  // لا تُرسل جلسة محفوظة لمضيف مختلف عند تغيير عنوان السيرفر.
  DeviceTokenStore(String baseUrl)
    : _key = 'salamtak.v1.${base64Url.encode(utf8.encode(baseUrl))}';
  final String _key;
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  @override
  Future<void> delete() => _storage.delete(key: _key);
}

final currentUser = ValueNotifier<CampusUser?>(null);
final api = CampusClient(
  baseUrl: _server,
  store: DeviceTokenStore(_server),
  onSessionChanged: (user) => currentUser.value = user,
  allowLocalHttp: kDebugMode,
);

final sessionWarning = ValueNotifier<String?>(null);

Future<void> signOut() async {
  try {
    await api.logout();
  } catch (_) {
    sessionWarning.value =
        'تعذّر مسح الجلسة من الجهاز. أعد المحاولة قبل مشاركة الجهاز.';
  }
}
