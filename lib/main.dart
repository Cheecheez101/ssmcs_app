import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/auth_session_store.dart';
import 'features/auth/auth_provider.dart';
import 'core/router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final cachedAuth = authStateFromCache(await AuthSessionStore().read());

  runApp(
    ProviderScope(
      overrides: [
        authBootstrapProvider.overrideWithValue(cachedAuth),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppRouter();
  }
}
