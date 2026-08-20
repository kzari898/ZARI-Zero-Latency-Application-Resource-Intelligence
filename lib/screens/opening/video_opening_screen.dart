// ============================================================
//  screens/opening/video_opening_screen.dart
//  ZARI – Pure cinematic video opening screen
//  Plays opening.mp4 once on launch (for fresh / logged out state)
//  and automatically navigates to WelcomeScreen when playback completes.
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_win/video_player_win.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/firebase_service.dart';

class VideoOpeningScreen extends ConsumerStatefulWidget {
  const VideoOpeningScreen({super.key});

  @override
  ConsumerState<VideoOpeningScreen> createState() => _VideoOpeningScreenState();
}

class _VideoOpeningScreenState extends ConsumerState<VideoOpeningScreen> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasNavigated = false;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _initVideoPlayer();
  }

  Future<void> _initVideoPlayer() async {
    // 0. If user is already authenticated, jump straight to dashboard without playing video
    final user = ref.read(firebaseServiceProvider).currentUser;
    if (user != null) {
      _hasNavigated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.dashboard);
        }
      });
      return;
    }

    // 1. Register Windows platform player if running on Windows
    if (Platform.isWindows) {
      try {
        WindowsVideoPlayer.registerWith();
      } catch (e) {
        debugPrint('[VideoOpeningScreen] WindowsVideoPlayer registration info: $e');
      }
    }

    // 2. Set up fallback safety timer in case video asset is missing or fails to initialize
    _fallbackTimer = Timer(const Duration(seconds: 4), () {
      if (!_isInitialized && !_hasNavigated) {
        debugPrint('[VideoOpeningScreen] Fallback timeout triggered. Transitioning to welcome screen.');
        _navigateToWelcome();
      }
    });

    try {
      final controller = VideoPlayerController.asset('assets/videos/opening.mp4');
      _controller = controller;

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      controller.setLooping(false);
      controller.addListener(_videoListener);

      setState(() {
        _isInitialized = true;
      });

      await controller.play();
    } catch (e) {
      debugPrint('[VideoOpeningScreen] Could not load opening video ($e). Using resilient fallback.');
      if (mounted && !_hasNavigated) {
        // Allow brief visual moment before navigating if video is not yet placed
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted && !_hasNavigated) {
            _navigateToWelcome();
          }
        });
      }
    }
  }

  void _videoListener() {
    if (_controller == null || _hasNavigated) return;

    final value = _controller!.value;
    if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration) {
      _navigateToWelcome();
    }
  }

  void _navigateToWelcome() {
    if (_hasNavigated) return;
    _hasNavigated = true;
    _fallbackTimer?.cancel();
    if (mounted) {
      context.go(AppRoutes.welcome);
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0B14),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ① Video Player Layer
          if (_isInitialized && _controller != null && _controller!.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: _controller!.value.aspectRatio,
                child: VideoPlayer(_controller!),
              ),
            )
          else
            // ② Ambient Fallback / Loading Visual
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: GlassConstants.cyanGradient,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: GlassConstants.accentShadow,
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Z',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ShaderMask(
                    shaderCallback: (bounds) =>
                        GlassConstants.cyanGradient.createShader(bounds),
                    child: const Text(
                      'Z.A.R.I.',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'ZERO-LATENCY APPLICATION RESOURCE INTELLIGENCE',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10,
                      letterSpacing: 2,
                      color: GlassConstants.textMuted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
