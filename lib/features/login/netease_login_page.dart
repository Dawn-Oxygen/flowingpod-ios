import 'package:flowingpod/core/api/api_exception.dart';
import 'package:flowingpod/state/account_controller.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// NetEase Cloud Music login: QR code, SMS, password or cookie import.
class NeteaseLoginPage extends StatelessWidget {
  const NeteaseLoginPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('登录网易云音乐'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: '扫码登录（推荐）'),
            Tab(text: '手机号登录'),
            Tab(text: '密码登录'),
            Tab(text: 'Cookie 导入'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [
          _QrLoginView(),
          _PhoneLoginView(),
          _PasswordLoginView(),
          _CookieLoginView(),
        ],
      ),
    ),
  );
}

class _QrLoginView extends ConsumerStatefulWidget {
  const _QrLoginView();

  @override
  ConsumerState<_QrLoginView> createState() => _QrLoginViewState();
}

class _QrLoginViewState extends ConsumerState<_QrLoginView> {
  TabController? _tabs;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(neteaseQrProvider.notifier).start();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.maybeOf(context);
    if (!identical(tabs, _tabs)) {
      _tabs?.removeListener(_syncActive);
      _tabs = tabs;
      _tabs?.addListener(_syncActive);
      _syncActive();
    }
  }

  /// The QR tab is the first one on the NetEase login page.
  void _syncActive() {
    if (!mounted) return;
    ref
        .read(neteaseQrProvider.notifier)
        .setActive(_tabs == null || _tabs!.index == 0);
  }

  @override
  void dispose() {
    _tabs?.removeListener(_syncActive);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(neteaseQrProvider);

    ref.listen(neteaseQrProvider, (previous, next) {
      if (next.status == NeteaseQrViewStatus.success) {
        ref.read(savedAccountsProvider.notifier).rememberCurrent();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('登录成功')));
        Navigator.of(context).maybePop();
      }
    });

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _QrArea(state: state),
            const SizedBox(height: 24),
            Text(
              _statusText(state),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            if (state.status == NeteaseQrViewStatus.expired ||
                state.status == NeteaseQrViewStatus.failed)
              FilledButton.icon(
                onPressed: () => ref.read(neteaseQrProvider.notifier).start(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('刷新二维码'),
              ),
          ],
        ),
      ),
    );
  }

  String _statusText(NeteaseQrViewState state) => switch (state.status) {
    NeteaseQrViewStatus.loading => '正在获取二维码…',
    NeteaseQrViewStatus.waiting => '请使用网易云音乐 App 扫描二维码',
    NeteaseQrViewStatus.scanned => '扫描成功，请在手机上确认登录',
    NeteaseQrViewStatus.expired => '二维码已过期，请点击刷新',
    NeteaseQrViewStatus.success => '登录成功',
    NeteaseQrViewStatus.failed => state.message ?? '登录失败，请重试',
  };
}

class _QrArea extends StatelessWidget {
  const _QrArea({required this.state});

  final NeteaseQrViewState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = state.qrContent;

    if (state.status == NeteaseQrViewStatus.success) {
      return Icon(Icons.check_circle_rounded, size: 180, color: scheme.primary);
    }
    if (content == null) {
      return const SizedBox(
        width: 220,
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: QrImageView(
          data: content,
          size: 200,
          backgroundColor: Colors.white,
        ),
      ),
    );
  }
}

class _PhoneLoginView extends ConsumerStatefulWidget {
  const _PhoneLoginView();

  @override
  ConsumerState<_PhoneLoginView> createState() => _PhoneLoginViewState();
}

class _PhoneLoginViewState extends ConsumerState<_PhoneLoginView> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final state = ref.read(neteaseSmsProvider);
    _phoneController.text = state.phone;
    _codeController.text = state.code;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(neteaseSmsProvider);
    final controller = ref.read(neteaseSmsProvider.notifier);
    final theme = Theme.of(context);

    ref.listen(neteaseSmsProvider, (previous, next) {
      if (next.succeeded && !(previous?.succeeded ?? false)) {
        ref.read(savedAccountsProvider.notifier).rememberCurrent();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('登录成功')));
        Navigator.of(context).maybePop();
      }
    });

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 11,
              onChanged: controller.setPhone,
              decoration: const InputDecoration(
                labelText: '手机号',
                prefixText: '+86 ',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 4,
              onChanged: controller.setCode,
              decoration: InputDecoration(
                labelText: '短信验证码',
                counterText: '',
                border: const OutlineInputBorder(),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton(
                    onPressed: state.canSendCode ? controller.sendCode : null,
                    child: Text(
                      state.resendIn > 0 ? '重新发送(${state.resendIn}s)' : '获取验证码',
                    ),
                  ),
                ),
                suffixIconConstraints: const BoxConstraints(minWidth: 0),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: state.canSubmit ? controller.submit : null,
              child: state.busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('登录'),
            ),
            if (state.message != null) ...[
              const SizedBox(height: 16),
              Text(
                state.message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Email / account + password login.
class _PasswordLoginView extends ConsumerStatefulWidget {
  const _PasswordLoginView();

  @override
  ConsumerState<_PasswordLoginView> createState() => _PasswordLoginViewState();
}

class _PasswordLoginViewState extends ConsumerState<_PasswordLoginView> {
  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(neteaseAuthProvider.notifier)
          .loginWithPassword(account: account, password: password);
      await ref.read(savedAccountsProvider.notifier).rememberCurrent();
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('登录成功')));
      Navigator.of(context).maybePop();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('password_account_field'),
              controller: _accountController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '网易云账号（邮箱 / 手机号）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('password_input_field'),
              controller: _passwordController,
              obscureText: _obscure,
              onSubmitted: (_) {
                if (!_busy) _submit();
              },
              decoration: InputDecoration(
                labelText: '密码',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscure ? '显示密码' : '隐藏密码',
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('password_login_button'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('登录'),
            ),
            const SizedBox(height: 12),
            Text(
              '密码登录可能触发网易云风控验证；若一直失败，请改用扫码登录或 Cookie 导入。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Imports the cookie header from a signed-in music.163.com web session.
class _CookieLoginView extends ConsumerStatefulWidget {
  const _CookieLoginView();

  @override
  ConsumerState<_CookieLoginView> createState() => _CookieLoginViewState();
}

class _CookieLoginViewState extends ConsumerState<_CookieLoginView> {
  final TextEditingController _cookieController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _cookieController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _cookieController.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请粘贴网页版 Cookie');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(neteaseAuthProvider.notifier).loginWithCookie(raw);
      await ref.read(savedAccountsProvider.notifier).rememberCurrent();
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('登录成功')));
      Navigator.of(context).maybePop();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('cookie_input_field'),
              controller: _cookieController,
              minLines: 4,
              maxLines: 8,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Cookie（需包含 MUSIC_U）',
                hintText: 'MUSIC_U=...; __csrf=...;',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('cookie_login_button'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('使用 Cookie 登录'),
            ),
            const SizedBox(height: 12),
            Text(
              '在浏览器登录 music.163.com 后，从开发者工具复制请求头里的 Cookie 粘贴到上方。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
