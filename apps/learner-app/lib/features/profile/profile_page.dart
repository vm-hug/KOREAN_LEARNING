import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:platform_client/platform_client.dart';

import 'avatar_editor.dart';

const _levels = {
  'BEGINNER': 'Sơ cấp',
  'INTERMEDIATE': 'Trung cấp',
  'ADVANCED': 'Nâng cao',
};

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    required this.session,
    this.onboarding = false,
    this.onSignOut,
    super.key,
  });

  final SessionController session;
  final bool onboarding;
  final Future<void> Function()? onSignOut;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<Map<String, dynamic>> _settings = _getSettings();

  Future<Map<String, dynamic>> _getSettings() =>
      widget.session.api.get('/api/v1/me/settings');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.onboarding ? 'Thiết lập hồ sơ' : 'Cá nhân'),
      leading: widget.onboarding
          ? null
          : IconButton(
              tooltip: 'Trang chủ',
              onPressed: () => context.go('/home'),
              icon: const Icon(Icons.arrow_back),
            ),
      actions: [
        const ThemeToggleButton(),
        IconButton(
          tooltip: 'Đăng xuất',
          onPressed: () => learningAction(
            context,
            widget.onSignOut ?? widget.session.signOut,
          ),
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 590),
          child: FutureBuilder<Map<String, dynamic>>(
            future: _settings,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(ClientFailure.messageFor(snapshot.error!)),
                    TextButton(
                      onPressed: () =>
                          setState(() => _settings = _getSettings()),
                      child: const Text('Thử lại'),
                    ),
                  ],
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return _ProfileForm(
                session: widget.session,
                settings: snapshot.data!,
                onboarding: widget.onboarding,
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({
    required this.session,
    required this.settings,
    required this.onboarding,
  });

  final SessionController session;
  final Map<String, dynamic> settings;
  final bool onboarding;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _displayName = TextEditingController(
    text: widget.session.profile?['displayName'] as String?,
  );
  late final _words = TextEditingController(
    text: widget.settings['dailyNewLimit'].toString(),
  );
  late final _minutes = TextEditingController(
    text: widget.settings['dailyMinutesGoal'].toString(),
  );
  late final _timezone = TextEditingController(
    text: widget.settings['timezone'] as String?,
  );
  late String? _level = widget.session.profile?['level'] as String?;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _displayName.dispose();
    _words.dispose();
    _minutes.dispose();
    _timezone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api.patch('/api/v1/me/settings', {
        'dailyNewLimit': int.parse(_words.text.trim()),
        'dailyMinutesGoal': int.parse(_minutes.text.trim()),
        'timezone': _timezone.text.trim(),
      });
      final profile = await widget.session.api.patch('/api/v1/me', {
        'displayName': _displayName.text.trim(),
        'level': _level,
      });
      widget.session.updateProfile(profile);
      if (!mounted || widget.onboarding) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã lưu hồ sơ.')));
    } catch (error) {
      if (mounted) setState(() => _error = ClientFailure.messageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _emailAction({required bool refresh}) async {
    try {
      if (refresh) {
        await widget.session.refreshVerification();
      } else {
        await widget.session.resendVerification();
      }
      if (!mounted) return;
      final message = refresh
          ? (widget.session.profile?['emailVerified'] == true
                ? 'Email đã được xác minh.'
                : 'Email chưa được xác minh.')
          : 'Đã gửi liên kết xác minh email.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (mounted) setState(() => _error = ClientFailure.messageFor(error));
    }
  }

  String? _number(String? value, int max) {
    final number = int.tryParse(value?.trim() ?? '');
    return number == null || number < 1 || number > max
        ? 'Nhập số từ 1 đến $max.'
        : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final account = widget.session.profile;
      if (account == null) return const SizedBox.shrink();
      return Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            if (!widget.onboarding)
              AvatarEditor(
                session: widget.session,
                id: account['avatarMediaId'] as String?,
              ),
            const SizedBox(height: 10),
            Text(
              account['email'] as String? ?? '',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (account['emailVerified'] != true)
              Wrap(
                spacing: 6,
                children: [
                  TextButton(
                    onPressed: () => _emailAction(refresh: false),
                    child: const Text('Gửi email xác minh'),
                  ),
                  TextButton(
                    onPressed: () => _emailAction(refresh: true),
                    child: const Text('Kiểm tra xác minh'),
                  ),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Email đã xác minh',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _displayName,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Tên hiển thị'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nhập tên hiển thị.'
                  : null,
            ),
            DropdownButtonFormField<String>(
              initialValue: _level,
              decoration: const InputDecoration(labelText: 'Trình độ'),
              items: _levels.entries
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.key,
                      child: Text(item.value),
                    ),
                  )
                  .toList(),
              onChanged: (value) => _level = value,
              validator: (value) => value == null ? 'Chọn trình độ.' : null,
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _words,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Từ mới mỗi ngày',
                    ),
                    validator: (value) => _number(value, 100),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Phút học mỗi ngày',
                    ),
                    validator: (value) => _number(value, 180),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _timezone,
              decoration: const InputDecoration(
                labelText: 'Múi giờ',
                hintText: 'Asia/Ho_Chi_Minh',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Nhập múi giờ.'
                  : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(
                _busy
                    ? 'Đang lưu…'
                    : widget.onboarding
                    ? 'Hoàn tất thiết lập'
                    : 'Lưu hồ sơ',
              ),
            ),
          ],
        ),
      );
    },
  );
}
