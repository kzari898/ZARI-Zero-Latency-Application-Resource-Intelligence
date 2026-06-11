// ============================================================
//  ZARI  –  main.dart
//  Zero-latency Application Resource Intelligence
//  Entry point: Firebase init, global providers, ThemeData,
//  GoRouter, and Windows-desktop window configuration.
// ============================================================

import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/window_manager.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/firebase/firebase_init_state.dart';
import 'firebase_options.dart';
import 'services/sqlite_service.dart';
import 'services/theme_service.dart';

// ── Entry point ──────────────────────────────────────────────
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ① Firebase (non-blocking: app still boots if misconfigured)
  FirebaseInitState firebaseInitState;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseInitState = const FirebaseInitState.ready();
  } catch (e) {
    firebaseInitState = FirebaseInitState.failed(e);
  }

  // ① SQLite FFI (required for Windows Desktop)
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // ② Pre-warm local DB
  await DatabaseHelper.instance.database;

  // ③ Windows window chrome
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1440, 900),
      minimumSize: Size(1024, 700),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'ZARI',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(
    ProviderScope(
      overrides: [
        firebaseInitStateProvider.overrideWithValue(firebaseInitState),
      ],
      child: const ZariApp(),
    ),
  );
}

// ── Root widget ──────────────────────────────────────────────
class ZariApp extends ConsumerWidget {
  const ZariApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router    = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.light;

    return MaterialApp.router(
      title: 'ZARI',
      debugShowCheckedModeBanner: false,
      theme:     AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}