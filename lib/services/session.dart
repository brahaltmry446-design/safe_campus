import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'campus_client.dart';

String get _server {
  const provided = String.fromEnvironment('API_BASE_URL');

  if (provided.isNotEmpty) {
    return provided.replaceFirst(RegExp(r'/+$'), '');
  }

  if (kIsWeb) {
    if (Uri.base.scheme == 'https' || Uri.base.port == 8081) {
      return '${Uri.base.origin}/api';
    }
    return 'http://${Uri.base.host}:5000/api';
  }

  if (defaultTargetPlatform == TargetPlatform.android) {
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

  // تخزين احتياطي للويب عبر HTTP (مثل 192.168.1.160) أثناء التطوير فقط.
  static final Map<String, String> _memoryFallback = <String, String>{};

  bool get _useMemoryFallback => kIsWeb && Uri.base.scheme != 'https';

  @override
  Future<String?> read() async {
    if (_useMemoryFallback) return _memoryFallback[_key];
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return _memoryFallback[_key];
    }
  }

  @override
  Future<void> write(String token) async {
    if (_useMemoryFallback) {
      _memoryFallback[_key] = token;
      return;
    }
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {
      _memoryFallback[_key] = token;
    }
  }

  @override
  Future<void> delete() async {
    _memoryFallback.remove(_key);
    if (_useMemoryFallback) return;
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

final currentUser = ValueNotifier<CampusUser?>(null);
final api = CampusClient(
  baseUrl: _server,
  store: DeviceTokenStore(_server),
  onSessionChanged: (user) => currentUser.value = user,
  allowLocalHttp:
      kDebugMode ||
      (kIsWeb &&
          Uri.base.scheme == 'http' &&
          Uri.base.port == 8081 &&
          const {'localhost', '127.0.0.1'}.contains(Uri.base.host) &&
          _server == '${Uri.base.origin}/api'),
);

final sessionWarning = ValueNotifier<String?>(null);

Future<String?> getSessionToken() async {
  return DeviceTokenStore(_server).read();
}

Future<void> signOut() async {
  try {
    await api.logout();
  } catch (_) {
    sessionWarning.value =
        'تعذّر مسح الجلسة من الجهاز. أعد المحاولة قبل مشاركة الجهاز.';
  }
}

CampusUser? get activeUser => currentUser.value ?? api.user;

String get currentUserRole =>
    (activeUser?.role?.toString() ?? '').trim().toLowerCase();

bool get isSupervisor =>
    activeUser?.role == CampusRole.supervisor ||
    currentUserRole.contains('supervisor') ||
    currentUserRole.contains('admin');
