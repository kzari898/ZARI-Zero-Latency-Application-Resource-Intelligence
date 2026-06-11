import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';

class PermissionsGateScreen extends StatefulWidget {
  const PermissionsGateScreen({super.key});

  @override
  State<PermissionsGateScreen> createState() => _PermissionsGateScreenState();
}

class _PermissionsGateScreenState extends State<PermissionsGateScreen> {
  @override
  void initState() {
    super.initState();
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    // Delay slightly to allow the screen to render
    await Future.delayed(const Duration(milliseconds: 300));
    
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      if (!mounted) return;
      context.go(AppRoutes.dashboard);
      return;
    }

    // Request Notification, Location, and Battery Optimization bypass
    final Map<Permission, PermissionStatus> statuses = await [
      Permission.notification,
      Permission.location,
      Permission.ignoreBatteryOptimizations,
    ].request();

    bool allGranted = true;
    for (var status in statuses.values) {
      if (status != PermissionStatus.granted) {
        allGranted = false;
        break;
      }
    }

    if (!mounted) return;
    if (allGranted) {
      context.go(AppRoutes.dashboard);
    } else {
      context.go(AppRoutes.permissionsExplanation);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GlassConstants.scaffoldBg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            CircularProgressIndicator(color: GlassConstants.neonCyan),
            SizedBox(height: 16),
            Text(
              'Configuring application...',
              style: TextStyle(
                color: GlassConstants.textPrimary,
                fontFamily: 'JetBrainsMono',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
