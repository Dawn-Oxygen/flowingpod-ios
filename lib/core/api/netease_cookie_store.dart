import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'cookie_vault.dart';

/// Persistent cookie jar for the NetEase Cloud Music session.
///
/// The web API expects the cookies in a `Cookie` header, so the jar is kept
/// in memory and persisted through [CookieVault] (Android keystore). Anonymous
/// client cookies are generated on first use, matching the web player's device
/// identity.
class NeteaseCookieStore {
  NeteaseCookieStore._(this._vault, this._cookies);

  static const String storageKey = 'netease_cookie_jar_v1';

  final CookieVault _vault;
  final Map<String, String> _cookies;
  static final Random _random = Random.secure();

  /// Loads (or creates) the persisted jar, migrating the legacy plaintext key.
  static Future<NeteaseCookieStore> load(SharedPreferences prefs) async {
    final vault = CookieVault.create(prefs);
    final legacy = prefs.getString(storageKey);
    final raw = await vault.read(storageKey);
    final cookies = <String, String>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final name = '$key';
            final text = value == null ? '' : '$value';
            if (text.isNotEmpty && !_isAttribute(name)) cookies[name] = text;
          });
        }
      } on FormatException {
        // Corrupted jar: start fresh rather than failing at startup.
      }
    }
    final store = NeteaseCookieStore._(vault, cookies);
    if (store._ensureClientCookies()) await store._persist();
    if (legacy != null) {
      // Move a pre-encryption jar into the keystore and drop the plaintext.
      await store._persist();
    }
    return store;
  }

  String? operator [](String name) => _cookies[name];

  /// `MUSIC_U` is only present once a user has logged in.
  bool get hasSession => (_cookies['MUSIC_U'] ?? '').isNotEmpty;

  /// Cookies that identify the signed-in account rather than the device.
  static const Set<String> _accountCookies = {
    'MUSIC_U',
    'MUSIC_A',
    'MUSIC_U_INST',
    'MUSIC_R_T',
    'MUSIC_SNS',
    '__csrf',
  };

  /// Value for the API's `Cookie` header, scoped to NetEase hosts only.
  ///
  /// With [includeAccount] `false` the login cookies are dropped while the
  /// anonymous device cookies stay, so the request still looks like a normal
  /// signed-out browser.
  String headerFor(Uri uri, {bool includeAccount = true}) {
    if (!_isNeteaseHost(uri.host)) return '';
    return _cookies.entries
        .where((e) => includeAccount || !_accountCookies.contains(e.key))
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  static bool _isNeteaseHost(String host) =>
      host == 'music.163.com' || host.endsWith('.music.163.com');

  /// Merges a raw `name=value; name2=value2` string (e.g. a login response).
  Future<void> mergeHeader(String? raw) async {
    if (raw == null || raw.isEmpty) return;
    var changed = false;
    for (final part in raw.split(';')) {
      final pair = part.trim();
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      final name = pair.substring(0, separator).trim();
      final value = pair.substring(separator + 1).trim();
      if (name.isEmpty || value.isEmpty || _isAttribute(name)) continue;
      _cookies[name] = value;
      changed = true;
    }
    if (changed) await _persist();
  }

  /// Parses one or more raw `Set-Cookie` header values.
  Future<void> applySetCookie(Iterable<String> setCookies) async {
    var changed = false;
    for (final raw in setCookies) {
      final pair = raw.split(';').first.trim();
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      final name = pair.substring(0, separator).trim();
      final value = pair.substring(separator + 1).trim();
      if (name.isEmpty || _isAttribute(name)) continue;
      if (value.isEmpty) {
        changed = _cookies.remove(name) != null || changed;
      } else {
        _cookies[name] = value;
        changed = true;
      }
    }
    if (changed) await _persist();
  }

  /// Copy of the current jar, stored as an account snapshot.
  Map<String, String> snapshot() => Map<String, String>.unmodifiable(_cookies);

  /// Replaces the jar with a saved snapshot (account switching).
  Future<void> restore(Map<String, String> cookies) async {
    _cookies
      ..clear()
      ..addAll(cookies);
    _ensureClientCookies();
    await _persist();
  }

  /// Parses a manually pasted cookie header (`name=value; ...`).
  ///
  /// Newlines and a leading `Cookie:` label (copied from browser dev tools)
  /// are accepted. Returns only non-empty pairs that are not cookie attributes.
  static Map<String, String> parseCookieHeader(String raw) {
    final result = <String, String>{};
    final normalized = raw
        .replaceAll(
          RegExp(
            r'^\s*cookie\s*:\s*',
            caseSensitive: false,
            multiLine: true,
          ),
          '',
        )
        .replaceAll(RegExp(r'[\r\n]+'), '; ');
    for (final part in normalized.split(';')) {
      final pair = part.trim();
      final separator = pair.indexOf('=');
      if (separator <= 0) continue;
      final name = pair.substring(0, separator).trim();
      final value = pair.substring(separator + 1).trim();
      if (name.isEmpty || value.isEmpty || _isAttribute(name)) continue;
      // Values may be quoted in exported cookie strings.
      result[name] = value.length > 1 &&
              value.startsWith('"') &&
              value.endsWith('"')
          ? value.substring(1, value.length - 1)
          : value;
    }
    return result;
  }

  /// Imports a pasted cookie string, requiring a NetEase session cookie.
  ///
  /// Throws [FormatException] when `MUSIC_U` is missing or the input has no
  /// cookie pairs at all.
  Future<void> importCookieHeader(String raw) async {
    final parsed = parseCookieHeader(raw);
    if (parsed.isEmpty) {
      throw const FormatException('没有解析到有效的 Cookie');
    }
    if ((parsed['MUSIC_U'] ?? '').isEmpty) {
      throw const FormatException('Cookie 中缺少 MUSIC_U，请确认已登录网页版网易云');
    }
    _cookies.addAll(parsed);
    await _persist();
  }

  static const Set<String> _attributes = {
    'path',
    'domain',
    'expires',
    'max-age',
    'httponly',
    'secure',
    'samesite',
    'version',
    'comment',
    'priority',
  };

  static bool _isAttribute(String name) =>
      _attributes.contains(name.toLowerCase());

  /// Regenerates the anonymous device cookies after a logout.
  Future<void> clear() async {
    _cookies.clear();
    _ensureClientCookies();
    await _persist();
  }

  bool _ensureClientCookies() {
    var changed = false;
    void put(String name, String value) {
      if ((_cookies[name] ?? '').isNotEmpty) return;
      _cookies[name] = value;
      changed = true;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    put('_ntes_nuid', _randomHex(32));
    put('_ntes_nnid', '${_cookies['_ntes_nuid']},$now');
    put('WNMCID', '${_randomLetters(6)}.$now.01.0');
    put('os', 'pc');
    put('appver', '3.1.17.204416');
    put('osver', 'Microsoft-Windows-10-Professional-build-19045-64bit');
    put('channel', 'netease');
    put('__remember_me', 'true');
    put('ntes_kaola_ad', '1');
    put('WEVNSM', '1.0.0');
    // Stable per-install device identity for the eapi desktop header/cookie.
    // The service trusts a device it has seen before; a shared constant (or an
    // empty value) looks like no device at all and trips -460 risk control.
    put('deviceId', _randomHex(26).toUpperCase()); // 52 hex chars (kumone#236)
    put('NMTID', _randomHex(16));
    return changed;
  }

  static String _randomHex(int bytes) => [
    for (var index = 0; index < bytes; index++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  static String _randomLetters(int count) => [
    for (var index = 0; index < count; index++)
      String.fromCharCode(0x61 + _random.nextInt(26)),
  ].join();

  Future<void> _persist() => _vault.write(storageKey, jsonEncode(_cookies));
}
