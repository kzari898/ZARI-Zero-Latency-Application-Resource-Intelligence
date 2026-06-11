import 'package:flutter_riverpod/flutter_riverpod.dart';

class FirebaseInitState {
  final bool isReady;
  final Object? error;

  const FirebaseInitState._({required this.isReady, this.error});

  const FirebaseInitState.ready() : this._(isReady: true);

  const FirebaseInitState.failed(Object error)
      : this._(isReady: false, error: error);
}

final firebaseInitStateProvider = Provider<FirebaseInitState>((ref) {
  return const FirebaseInitState.failed(
    'Firebase not initialized. This provider must be overridden in main().',
  );
});

