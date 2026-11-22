import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zari/core/motion/motion.dart';
import 'package:zari/widgets/engine_pipeline_flow.dart';
import 'package:zari/widgets/status_indicator.dart';

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(body: child),
      ),
    );

void main() {
  group('AnimatedNumber.formatLike keeps the caller\'s shape', () {
    test('decimals, separators, prefix and suffix', () {
      expect(AnimatedNumber.formatLike('61.5', 12.34), '12.3');
      expect(AnimatedNumber.formatLike('1,234', 98765), '98,765');
      expect(AnimatedNumber.formatLike('87%', 42.4), '42%');
      expect(AnimatedNumber.formatLike('~2.50 GB', 1), '~1.00 GB');
      expect(AnimatedNumber.formatLike('-3', -1.6), '-2');
    });
    test('non-numbers are left alone', () {
      expect(AnimatedNumber.parse('—'), isNull);
      expect(AnimatedNumber.parse('N/A'), isNull);
      expect(AnimatedNumber.parse('1,024.5 MB'), 1024.5);
    });
  });

  testWidgets('AnimatedNumber counts up and ends on the exact text', (t) async {
    await t.pumpWidget(_app(const AnimatedNumber('1,234')));
    expect(find.text('0'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('1,234'), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('1,234'), findsOneWidget);
  });

  testWidgets('AnimatedNumber under reduced motion shows the value at once', (t) async {
    await t.pumpWidget(_app(const AnimatedNumber('1,234'), reduced: true));
    expect(find.text('1,234'), findsOneWidget);
  });

  testWidgets('motion rests while ZARI is not the focused window', (t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(() => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await t.pumpWidget(_app(const AnimatedNumber('1,234')));
    expect(find.text('1,234'), findsOneWidget);        // no count-up frames in the background
  });

  testWidgets('Entrance plays once per session id', (t) async {
    Entrance.resetSession();
    double opacity() => t.widget<Opacity>(find.byType(Opacity)).opacity;

    await t.pumpWidget(_app(const Entrance(id: 'screen', child: Text('a'))));
    expect(opacity(), 0);
    await t.pumpAndSettle();
    expect(opacity(), 1);

    // Revisit: a new widget with the same id is already at rest.
    await t.pumpWidget(_app(const SizedBox()));
    await t.pumpWidget(_app(const Entrance(id: 'screen', child: Text('a'))));
    expect(opacity(), 1);
  });

  testWidgets('Entrance under reduced motion never hides content', (t) async {
    Entrance.resetSession();
    await t.pumpWidget(_app(const Entrance(id: 'x', child: Text('a')), reduced: true));
    expect(t.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  group('live widgets move only when something happens', () {
    const stages = [
      PipelineStage(icon: Icons.sensors, label: 'Context', detail: 'a', color: Colors.blue),
      PipelineStage(icon: Icons.bolt, label: 'Ready', detail: 'b', color: Colors.green),
    ];
    Widget flow(Object tick, {bool live = true}) =>
        EnginePipelineFlow(tick: tick, live: live, stages: stages);

    testWidgets('one pulse per engine update, none when stopped or reduced', (t) async {
      await t.pumpWidget(_app(flow(1)));
      expect(t.hasRunningAnimations, isFalse);          // nothing moves on its own

      await t.pumpWidget(_app(flow(2)));                 // the engine wrote a new status
      expect(t.hasRunningAnimations, isTrue);
      await t.pumpAndSettle();                           // one pulse, then rest

      await t.pumpWidget(_app(flow(3, live: false)));    // engine stopped: no pulse
      expect(t.hasRunningAnimations, isFalse);

      await t.pumpWidget(_app(flow(4), reduced: true));  // reduced motion: no pulse
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('status ring: one ring when it turns running, then rest', (t) async {
      await t.pumpWidget(_app(const StatusIndicator(status: SystemStatus.blocked)));
      expect(t.hasRunningAnimations, isFalse);
      await t.pumpWidget(_app(const StatusIndicator(status: SystemStatus.running)));
      expect(t.hasRunningAnimations, isTrue);            // the change gets one ring
      await t.pumpAndSettle();                            // ... and then nothing repeats
      await t.pumpWidget(_app(const StatusIndicator(status: SystemStatus.blocked)));
      await t.pumpWidget(_app(const StatusIndicator(status: SystemStatus.running), reduced: true));
      expect(t.hasRunningAnimations, isFalse);           // reduced motion: no ring
    });
  });
}
