import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/core/native_bridge.dart';
import 'package:stoppdoom/features/time/time_screen.dart';
import 'package:stoppdoom/features/time/civil_time.dart';
import 'package:stoppdoom/features/time/daily_countdown.dart';

void main() {
  testWidgets('Countdown schedules animation frames only while visible', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final clock = CivilClock({
      'now': 43200000,
      'offsetMs': 0,
      'start': 0,
      'end': 86400000,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              DailyCountdown(clock: clock, active: true),
              const SizedBox(height: 1600),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    scroll.jumpTo(350);
    await tester.pump();
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    scroll.jumpTo(0);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
  });

  testWidgets(
    'Time updates clock, supports optional DOB and respects reduced motion',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = 'com.stoppdoom.stoppdoom/v1/clock';
      messenger.setMockMethodCallHandler(
        const MethodChannel(channel),
        (_) async => null,
      );
      var instant = DateTime.utc(2026, 12, 31, 23, 59, 30);
      var offset = Duration.zero;
      String? dob = '2000-02-29';
      messenger.setMockMethodCallHandler(NativeBridge.channel, (call) async {
        switch (call.method) {
          case 'civilClock':
            final wall = instant.add(offset);
            final start = DateTime.utc(
              wall.year,
              wall.month,
              wall.day,
            ).subtract(offset);
            return {
              'now': instant.millisecondsSinceEpoch,
              'offsetMs': offset.inMilliseconds,
              'start': start.millisecondsSinceEpoch,
              'end': start.add(const Duration(days: 1)).millisecondsSinceEpoch,
            };
        }
        throw MissingPluginException(call.method);
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      late StateSetter redraw;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                redraw = setState;
                return TimeScreen(
                  bridge: const NativeBridge(),
                  dob: dob,
                  preferencesAvailable: true,
                  saveDateOfBirth: (_) async => true,
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('26 years'), findsOneWidget);
      expect(find.text('Set date of birth'), findsNothing);
      expect(find.text('Edit date of birth'), findsNothing);
      expect(find.text('Remove date of birth'), findsNothing);
      redraw(() => dob = null);
      await tester.pumpAndSettle();
      expect(find.text('Set date of birth'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(find.text('<1m'), 180);
      expect(find.text('<1m'), findsOneWidget);

      offset = const Duration(hours: 1);
      await messenger.handlePlatformMessage(
        channel,
        const StandardMethodCodec().encodeSuccessEnvelope(null),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('23h 0m'), findsOneWidget);
      instant = DateTime.utc(2027, 2, 1, 15);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('8h 0m'), 180);
      expect(find.text('8h 0m'), findsOneWidget);
    },
  );
}
