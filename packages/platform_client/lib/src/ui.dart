import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_config.dart';
import 'session.dart';

import 'app_theme.dart';

export 'app_theme.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: canvas,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: seoulBorder),
    ),
    child: const BrandLogo(size: 38),
  );
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/hoc-han-mark.png',
    package: 'platform_client',
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}

class ConnectionIndicator extends StatefulWidget {
  const ConnectionIndicator({super.key});

  @override
  State<ConnectionIndicator> createState() => _ConnectionIndicatorState();
}

class _ConnectionIndicatorState extends State<ConnectionIndicator> {
  late Future<bool> _health = PlatformClient.backendHealthy();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _health,
    builder: (context, snapshot) {
      final online = snapshot.data == true;
      final waiting = snapshot.connectionState != ConnectionState.done;
      return TextButton.icon(
        onPressed: waiting
            ? null
            : () => setState(() => _health = PlatformClient.backendHealthy()),
        icon: Icon(online ? Icons.check_circle_outline : Icons.sync, size: 18),
        label: Text(
          waiting
              ? 'Đang kiểm tra backend'
              : online
              ? 'Backend và cơ sở dữ liệu đã kết nối'
              : 'Backend chưa kết nối · Thử lại',
        ),
      );
    },
  );
}

class SessionGate extends StatelessWidget {
  const SessionGate({required this.session, super.key});

  final SessionController session;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ListenableBuilder(
          listenable: session,
          builder: (context, child) => session.phase == SessionPhase.failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: Theme.of(context).colorScheme.primary,
                      size: 34,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      session.error ?? 'Không tải được phiên đăng nhập.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: session.retry,
                      child: const Text('Thử lại'),
                    ),
                    TextButton(
                      onPressed: session.signOut,
                      child: const Text('Đăng xuất'),
                    ),
                  ],
                )
              : const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Đang tải phiên đăng nhập'),
                  ],
                ),
        ),
      ),
    ),
  );
}

class StartupError extends StatelessWidget {
  const StartupError({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Học Hàn',
    theme: learningTheme(),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(),
              const SizedBox(height: 16),
              Text(
                error is StateError
                    ? (error as StateError).message
                    : ClientFailure.messageFor(error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const ConnectionIndicator(),
              Text(
                AppConfig.apiUrl,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
