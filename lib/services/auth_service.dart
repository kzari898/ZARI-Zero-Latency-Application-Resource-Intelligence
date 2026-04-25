// ============================================================
//  services/auth_service.dart
//  Thin auth provider used by AppRouter's redirect guard.
//  Delegates to FirebaseService for actual auth operations.
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'firebase_service.dart';

/// Exposes the [FirebaseService] under the name the router expects.
/// The router only needs `currentUser` – everything else is on
/// [FirebaseService] directly.
final authServiceProvider = Provider<FirebaseService>((ref) {
  return ref.watch(firebaseServiceProvider);
});
