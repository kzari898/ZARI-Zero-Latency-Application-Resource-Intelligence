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

import 'package:video_player_win/video_player_win.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/firebase/firebase_init_state.dart';
import 'firebase_options.dart';
import 'services/context_collector_service.dart';
import 'services/firebase_service.dart' as zari_firebase;
import 'services/sqlite_service.dart';
import 'services/theme_service.dart';
import 'services/tflite_inference.dart';

// ── Entry point ──────────────────────────────────────────────
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ① Windows / Desktop platform initializations
  if (Platform.isWindows) {
    WindowsVideoPlayer.registerWith();
  }

  // ② Firebase (non-blocking: app still boots if misconfigured)
  FirebaseInitState firebaseInitState;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseInitState = const FirebaseInitState.ready();
  } catch (e) {
    firebaseInitState = FirebaseInitState.failed(e);
  }

  // ③ SQLite FFI (required for Windows Desktop)
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // ② Pre-warm local DB
  await DatabaseHelper.instance.database;

  // ③ Create Riverpod ProviderContainer
  final container = ProviderContainer(
    overrides: [
      firebaseInitStateProvider.overrideWithValue(firebaseInitState),
    ],
  );

  // ④ Wire up background context collector and sync tasks ── runs silently
  // Start immediately for local collection
  ContextCollectorService.instance.start(userId: 'local_user');

  // Switch to authenticated user on login, or continue local
  container.read(zari_firebase.firebaseServiceProvider).authStateChanges.listen((user) {
    if (user != null) {
      ContextCollectorService.instance.start(userId: user.uid);

      // Perform initial telemetry synchronization and model update on background thread
      Future(() async {
        try {
          debugPrint('[main] Triggering background telemetry cloud synchronization...');
          final fbService = container.read(zari_firebase.firebaseServiceProvider);

          // Bidirectional sync
          await fbService.syncBehavioralLogs(user.uid);
          await fbService.syncContextSnapshots(user.uid);

          // Dump SQLite to CSV
          await ContextCollectorService.instance.exportAllToCsv(user.uid);

          // Dynamic model update
          final didDownload = await fbService.downloadLatestModel(user.uid);
          if (didDownload) {
            debugPrint('[main] Custom model downloaded. Loading into inference engine...');
          } else {
            debugPrint('[main] No new custom model found. Loading existing/default model...');
          }

          // Preload model
          await container.read(tfliteServiceProvider).loadModel();

          debugPrint('[main] Telemetry sync and model load complete.');
        } catch (e) {
          debugPrint('[main] Error in background sync lifecycle: $e');
        }
      });
    } else {
      ContextCollectorService.instance.stop();
    }
  });

  // ⑤ Windows window chrome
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
    UncontrolledProviderScope(
      container: container,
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