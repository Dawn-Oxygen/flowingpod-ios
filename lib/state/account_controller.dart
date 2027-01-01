import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/core/api/netease_account_store.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Saved account snapshots, newest first.
final AsyncNotifierProvider<SavedAccountsController, List<NeteaseSavedAccount>>
savedAccountsProvider =
    AsyncNotifierProvider<SavedAccountsController, List<NeteaseSavedAccount>>(
      SavedAccountsController.new,
    );

class SavedAccountsController extends AsyncNotifier<List<NeteaseSavedAccount>> {
  NeteaseAccountStore get _store => ref.read(neteaseAccountStoreProvider);

  @override
  Future<List<NeteaseSavedAccount>> build() => _store.load();

  /// Stores a snapshot of the current session so it can be switched back to.
  Future<void> rememberCurrent() async {
    final user = ref.read(neteaseAuthProvider).user;
    final client = ref.read(neteaseClientProvider);
    if (user == null || !client.isLoggedIn) return;
    final account = NeteaseSavedAccount(
      userId: user.userId,
      nickname: user.nickname,
      avatarUrl: user.avatarUrl,
      cookies: client.cookies.snapshot(),
      savedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final accounts = await _store.upsert(account);
    if (ref.mounted) state = AsyncData(accounts);
  }

  /// Restores [account]'s cookie jar and reloads the signed-in profile.
  ///
  /// The current session is snapshotted first so switching back stays one tap.
  Future<void> switchTo(NeteaseSavedAccount account) async {
    await rememberCurrent();
    if (!ref.mounted) return;
    final client = ref.read(neteaseClientProvider);
    await client.cookies.restore(account.cookies);
    await ref.read(neteaseAuthProvider.notifier).refresh();
    if (!ref.read(neteaseAuthProvider).isLoggedIn) {
      throw const ApiException(
        code: 301,
        message: '该账号的登录状态已失效，请重新登录',
      );
    }
    await rememberCurrent();
  }

  Future<void> forget(int userId) async {
    final accounts = await _store.remove(userId);
    if (ref.mounted) state = AsyncData(accounts);
  }
}
