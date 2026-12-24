import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_config.dart';
import 'session.dart';

const ink = Color(0xff17364a);
const teal = Color(0xff127773);
const canvas = Color(0xfff4f8f7);

ThemeData learningTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: teal,
    primary: teal,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: canvas,
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(80, 48)),
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: teal,
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Text(
      '한',
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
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
                    const Icon(Icons.info_outline, color: teal, size: 34),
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
