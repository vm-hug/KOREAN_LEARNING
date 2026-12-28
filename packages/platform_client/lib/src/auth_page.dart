import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_config.dart';
import 'session.dart';
import 'theme_settings.dart';
import 'ui.dart';

enum AuthMode { signIn, register, reset }

class AuthPage extends StatefulWidget {
  const AuthPage({
    required this.session,
    required this.mode,
    required this.navigate,
    this.staffPortal = false,
    super.key,
  });

  final SessionController session;
  final AuthMode mode;
  final ValueChanged<AuthMode> navigate;
  final bool staffPortal;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _working = false;
  bool _obscure = true;
  String? _message;
  bool _failed = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _runAuth(Future<void> Function() action) async {
    if (_working) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _message = null;
      _failed = false;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = ClientFailure.messageFor(error);
        _failed = true;
      });
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _submit() async {
    if (_working || !_form.currentState!.validate()) return;
    final email = _email.text.trim();
    await _runAuth(() async {
      switch (widget.mode) {
        case AuthMode.signIn:
          await widget.session.signIn(email, _password.text);
        case AuthMode.register:
          await widget.session.register(email, _password.text);
        case AuthMode.reset:
          await widget.session.resetPassword(email);
          if (mounted) {
            setState(
              () => _message =
                  'Nếu email đã đăng ký, hãy kiểm tra hộp thư để đặt lại mật khẩu.',
            );
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.mode) {
      AuthMode.signIn => 'Đăng nhập',
      AuthMode.register => 'Tạo tài khoản',
      AuthMode.reset => 'Đặt lại mật khẩu',
    };
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _form,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const BrandMark(),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  widget.staffPortal
                                      ? 'Quản trị Học Hàn'
                                      : 'Học Hàn',
                                  style: text.titleLarge,
                                ),
                              ),
                              const ThemeToggleButton(),
                            ],
                          ),
                          const SizedBox(height: 22),
                          Text(
                            title,
                            style: text.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _email,
                            enabled: !_working,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                            ),
                            validator: (value) =>
                                value != null && value.trim().contains('@')
                                ? null
                                : 'Nhập email hợp lệ.',
                          ),
                          if (widget.mode != AuthMode.reset) ...[
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _password,
                              enabled: !_working,
                              obscureText: _obscure,
                              autofillHints: [
                                widget.mode == AuthMode.register
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              decoration: InputDecoration(
                                labelText: 'Mật khẩu',
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? 'Hiện mật khẩu'
                                      : 'Ẩn mật khẩu',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              onFieldSubmitted: (_) => _submit(),
                              validator: (value) =>
                                  (value?.length ?? 0) >=
                                      (widget.mode == AuthMode.register ? 6 : 1)
                                  ? null
                                  : widget.mode == AuthMode.register
                                  ? 'Nhập ít nhất 6 ký tự.'
                                  : 'Nhập mật khẩu.',
                            ),
                          ],
                          if (_message != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              _message!,
                              style: TextStyle(
                                color: _failed
                                    ? Theme.of(context).colorScheme.error
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _working ? null : _submit,
                            child: _working
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    widget.mode == AuthMode.reset
                                        ? 'Gửi email đặt lại'
                                        : title,
                                  ),
                          ),
                          if (widget.mode == AuthMode.signIn) ...[
                            if (widget.session.supportsGoogleSignIn) ...[
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: _working
                                    ? null
                                    : () => _runAuth(
                                        widget.session.signInWithGoogle,
                                      ),
                                child: const Text('Đăng nhập bằng Google'),
                              ),
                            ],
                            TextButton(
                              onPressed: _working
                                  ? null
                                  : () => widget.navigate(AuthMode.reset),
                              child: const Text('Quên mật khẩu?'),
                            ),
                            if (!widget.staffPortal)
                              TextButton(
                                onPressed: _working
                                    ? null
                                    : () => widget.navigate(AuthMode.register),
                                child: const Text('Tạo tài khoản học viên'),
                              ),
                          ] else
                            TextButton(
                              onPressed: _working
                                  ? null
                                  : () => widget.navigate(AuthMode.signIn),
                              child: const Text('Về trang đăng nhập'),
                            ),
                          const Divider(),
                          const ConnectionIndicator(),
                          if (AppConfig.usesEmulator)
                            Text(
                              'Đang dùng Firebase Auth Emulator',
                              textAlign: TextAlign.center,
                              style: text.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
