// ============================================================
//  services/auth_service.dart
//  Thin auth provider used by AppRouter's redirect guard.
//  Delegates to FirebaseService for actual auth operations.
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'firebase_service.dart';

/// Exposes the Firebase auth service for routing.
final authServiceProvider = Provider<FirebaseService>((ref) {
  return ref.watch(firebaseServiceProvider);
});
