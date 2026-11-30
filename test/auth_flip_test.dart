import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:zari/widgets/auth_split_layout.dart';

void main() {
  testWidgets('sign in card sits right, sign up left, and it flips between them', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AuthSplitLayout.resetFlip();

    Page<void> page(GoRouterState s, Widget child) => CustomTransitionPage(
          key: s.pageKey,
          child: child,
          transitionDuration: const Duration(milliseconds: 400),
          transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
        );
    final router = GoRouter(routes: [
      GoRoute(path: '/', pageBuilder: (_, s) => page(s, const AuthSplitLayout(
            panelOnRight: true, headline: 'Sign in card', body: 'b', child: Text('sign in form')))),
      GoRoute(path: '/up', pageBuilder: (_, s) => page(s, const AuthSplitLayout(
            headline: 'Sign up card', body: 'b', child: Text('sign up form')))),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    double x(String t) => tester.getCenter(find.text(t)).dx;
    expect(x('Sign in card'), greaterThan(x('sign in form')));

    router.go('/up');
    // GoRouter resolves the new location asynchronously; wait for the page.
    for (var i = 0; i < 10 && find.text('sign up form', skipOffstage: false).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('auth-card-flip')), findsOneWidget);

    await tester.pumpAndSettle();
    expect(x('Sign up card'), lessThan(x('sign up form')));
  });
}
