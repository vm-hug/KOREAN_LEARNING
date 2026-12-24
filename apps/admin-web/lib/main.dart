import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:platform_client/platform_client.dart';

import 'app/admin_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final auth = await AppConfig.initializeAuth();
    runApp(
      ProviderScope(
        overrides: [
          platformClientProvider.overrideWithValue(PlatformClient(auth)),
        ],
        child: const AdminApp(),
      ),
    );
  } catch (error) {
    runApp(StartupError(error: error));
  }
}
