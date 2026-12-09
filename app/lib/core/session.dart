import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/auth.dart';

const kDemoHost = String.fromEnvironment('DEMO_HOST');

/// Stores the cabinet tokens, identity and server mode in secure storage.
///
/// SECURITY: unlike the original app (which wrote the raw login+password to
/// localStorage as `logpassCache`), we NEVER persist the password. Only the
/// access/refresh tokens, personId and demo flag are stored in the platform
/// keystore/keychain via flutter_secure_storage.
class Session {
  Session({FlutterSecureStorage? storage, String demoHost = kDemoHost})
      : demoOrigin = demoHost.isEmpty ? null : 'https://$demoHost',
        _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _s;
  final String? demoOrigin;

  static const _kAccess = 'accessToken';
  static const _kRefresh = 'refreshToken';
  static const _kPersonId = 'personId';
  static const _kDemo = 'demoSession';

  // In-memory cache so the hot path (attaching the bearer header) is sync-fast.
  String? _accessCache;
  String? _refreshCache;
  int? _personIdCache;
  bool? _demoCache;
  int _revision = 0;
  Future<void> _pendingWrite = Future<void>.value();

  /// Changes when sign-in saves tokens or the session ends.
  int get revision => _revision;

  Future<bool> get isDemo async {
    if (_demoCache case final cached?) return cached;
    final stored = await _s.read(key: _kDemo);
    return _demoCache ??= stored == 'true';
  }

  Future<String?> get accessToken async {
    if (_accessCache case final cached?) return cached;
    final revision = _revision;
    await _pendingWrite;
    final stored = await _s.read(key: _kAccess);
    if (revision != _revision) return _accessCache;
    return _accessCache ??= stored;
  }

  Future<String?> get refreshToken async {
    if (_refreshCache case final cached?) return cached;
    final revision = _revision;
    await _pendingWrite;
    final stored = await _s.read(key: _kRefresh);
    if (revision != _revision) return _refreshCache;
    return _refreshCache ??= stored;
  }

  Future<int?> get personId async {
    if (_personIdCache != null) return _personIdCache;
    final v = await _s.read(key: _kPersonId);
    return _personIdCache = (v == null ? null : int.tryParse(v));
  }

  Future<void> saveTokens(AuthTokens t, {bool? demo}) {
    final removeDemoFlag = demo == false && _demoCache != false;
    if (demo != null) {
      _revision++;
      _demoCache = demo;
    }
    _accessCache = t.accessToken;
    _refreshCache = t.refreshToken;
    return _write(() async {
      if (demo == true) {
        await _s.write(key: _kDemo, value: 'true');
      } else if (removeDemoFlag) {
        await _s.delete(key: _kDemo);
      }
      await _s.write(key: _kAccess, value: t.accessToken);
      await _s.write(key: _kRefresh, value: t.refreshToken);
    });
  }

  Future<void> savePersonId(int id) {
    _personIdCache = id;
    return _write(() => _s.write(key: _kPersonId, value: id.toString()));
  }

  Future<bool> get hasSession async => (await accessToken)?.isNotEmpty == true;

  Future<void> clear() {
    _revision++;
    _demoCache = false;
    _accessCache = null;
    _refreshCache = null;
    _personIdCache = null;
    return _write(_s.deleteAll);
  }

  Future<void> _write(Future<void> Function() action) {
    final write = _pendingWrite.then((_) => action());
    _pendingWrite = write.catchError((Object _) {});
    return write;
  }

  final _expired = StreamController<void>.broadcast();

  /// Fires when the server rejects the refresh token, so the UI can go back
  /// to the login screen instead of failing every request.
  Stream<void> get onExpired => _expired.stream;

  /// Drops the tokens because the server ended the session.
  Future<void> expire() async {
    await clear();
    _expired.add(null);
  }

  // Helper for callers that need the raw map form.
  static Map<String, dynamic> decode(String s) =>
      jsonDecode(s) as Map<String, dynamic>;
}
