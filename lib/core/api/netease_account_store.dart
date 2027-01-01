import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cookie_vault.dart';

/// A saved NetEase session that can be restored without logging in again.
class NeteaseSavedAccount {
  const NeteaseSavedAccount({
    required this.userId,
    required this.nickname,
    this.avatarUrl = '',
    required this.cookies,
    required this.savedAt,
  });

  final int userId;
  final String nickname;
  final String avatarUrl;
  final Map<String, String> cookies;
  final int savedAt;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
    'cookies': cookies,
    'savedAt': savedAt,
  };

  factory NeteaseSavedAccount.fromJson(Map<String, dynamic> json) {
    final rawCookies = json['cookies'];
    final cookies = <String, String>{};
    if (rawCookies is Map) {
      rawCookies.forEach((key, value) {
        if (value != null && '$value'.isNotEmpty) {
          cookies['$key'] = '$value';
        }
      });
    }
    return NeteaseSavedAccount(
      userId: json['userId'] is num
          ? (json['userId'] as num).toInt()
          : int.tryParse('${json['userId']}') ?? 0,
      nickname: '${json['nickname'] ?? '网易云用户'}',
      avatarUrl: '${json['avatarUrl'] ?? ''}',
      cookies: cookies,
      savedAt: json['savedAt'] is num
          ? (json['savedAt'] as num).toInt()
          : int.tryParse('${json['savedAt']}') ?? 0,
    );
  }
}

/// Persists snapshots of signed-in accounts for switching.
///
/// The whole list is encrypted through [CookieVault], the same storage used
/// for the live cookie jar, so tokens are never written in plain text.
class NeteaseAccountStore {
  NeteaseAccountStore(SharedPreferences prefs)
    : _vault = CookieVault.create(prefs);

  static const String storageKey = 'netease_saved_accounts_v1';

  /// How many accounts are kept; the most recently saved ones win.
  static const int maxAccounts = 5;

  final CookieVault _vault;

  Future<List<NeteaseSavedAccount>> load() async {
    final raw = await _vault.read(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            NeteaseSavedAccount.fromJson(
              item.map((key, value) => MapEntry('$key', value)),
            ),
      ];
    } on FormatException {
      return const [];
    }
  }

  /// Adds or refreshes [account] and returns the stored list, newest first.
  Future<List<NeteaseSavedAccount>> upsert(NeteaseSavedAccount account) async {
    final current = await load();
    final next = [
      account,
      for (final saved in current)
        if (saved.userId != account.userId) saved,
    ].take(maxAccounts).toList();
    await _write(next);
    return next;
  }

  Future<List<NeteaseSavedAccount>> remove(int userId) async {
    final next = [
      for (final saved in await load())
        if (saved.userId != userId) saved,
    ];
    await _write(next);
    return next;
  }

  Future<void> _write(List<NeteaseSavedAccount> accounts) => _vault.write(
    storageKey,
    jsonEncode([for (final account in accounts) account.toJson()]),
  );
}
