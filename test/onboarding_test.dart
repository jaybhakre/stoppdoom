import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/app/theme.dart';
import 'package:stoppdoom/core/app_time_bridge.dart';
import 'package:stoppdoom/core/native_bridge.dart';
import 'package:stoppdoom/core/setup_bridge.dart';
import 'package:stoppdoom/features/setup/data_controls.dart';
import 'package:stoppdoom/features/setup/onboarding.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  var completed = false;
  var accessible = false;
  var usageAccess = false;
  var failCompletion = false;
  var reelsEnabled = true;
  var reelsBudget = 60;
  var hasShorts = false;
  final operations = <String>[];
  final saves = <Map>[];
  final accessibilityChoices = <Object?>[];

  setUp(() {
    completed = false;
    accessible = false;
    usageAccess = false;
    failCompletion = false;
    reelsEnabled = true;
    reelsBudget = 60;
    hasShorts = false;
    operations.clear();
    saves.clear();
    accessibilityChoices.clear();
    messenger.setMockMethodCallHandler(SetupBridge.channel, (call) async {
      switch (call.method) {
        case 'status':
          return {
            'onboarded': completed,
            'accessibility': accessible,
            'connected': accessible,
            'usageAccess': usageAccess,
            'appTimeSupported': true,
            'version': '1.0.0',
            'feeds': [
              {
                'key': 'REELS',
                'enabled': reelsEnabled,
                'budget': reelsBudget,
                'entry': false,
              },
              if (hasShorts)
                {
                  'key': 'SHORTS',
                  'enabled': true,
                  'budget': 40,
                  'entry': false,
                },
            ],
          };
        case 'complete':
          if (failCompletion) throw PlatformException(code: 'storage');
          completed = true;
          operations.add('complete');
        case 'openSupportLink':
          operations.add(call.arguments as String);
        case 'export':
          operations.add('export');
          return false;
        case 'reset':
          operations.add('reset');
      }
      return null;
    });
    messenger.setMockMethodCallHandler(NativeBridge.channel, (call) async {
      operations.add(call.method);
      if (call.method == 'openProbeSettings') {
        accessibilityChoices.add(call.arguments);
      }
      if (call.arguments case final Map options) {
        saves.add(options);
        if (call.method == 'configureTracking' &&
            options['platform'] == 'REELS') {
          reelsEnabled = options['enabled'] as bool;
          reelsBudget = options['budget'] as int;
        }
      }
      return null;
    });
    messenger.setMockMethodCallHandler(AppTimeBridge.channel, (call) async {
      if (call.method != 'icon') operations.add(call.method);
      return null;
    });
  });

  tearDown(() {
    for (final channel in [
      SetupBridge.channel,
      NativeBridge.channel,
      AppTimeBridge.channel,
    ]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  Future<void> press(WidgetTester tester, String label) async {
    final target = find.text(label);
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        120,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    if (target.hitTestable().evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target.hitTestable(),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Widget host(Widget child, {Brightness theme = Brightness.light}) =>
      MaterialApp(theme: AppTheme.build(theme), home: child);

  testWidgets('leaving setup unfinished shows Welcome on next launch', (
    tester,
  ) async {
    const gate = SetupGate(child: Scaffold(body: Text('Home fixture')));
    await tester.pumpWidget(host(gate));
    await tester.pumpAndSettle();
    await press(tester, 'Get started');
    expect(find.text('Permissions'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(host(gate));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Home fixture'), findsNothing);
    expect(operations, isEmpty);
  });

  for (final theme in Brightness.values) {
    testWidgets(
      'setup handles denial and persists completion in ${theme.name}',
      (tester) async {
        const gate = SetupGate(child: Scaffold(body: Text('Home fixture')));
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(host(gate, theme: theme));
        await tester.pumpAndSettle();
        await press(tester, 'Get started');
        expect(find.text('Off'), findsWidgets);
        await press(tester, 'Enable Accessibility');
        expect(find.text('Accessibility disclosure'), findsOneWidget);
        expect(operations, isEmpty);
        await press(tester, 'Not now');
        expect(operations, isEmpty);
        await press(tester, 'Enable Accessibility');
        await press(tester, 'Agree and open settings');
        expect(operations, ['openProbeSettings']);
        expect(accessibilityChoices, [true]);
        await press(tester, 'Continue');
        expect(find.text('Instagram Reels'), findsOneWidget);
        expect(find.text('YouTube Shorts'), findsNothing);
        expect(find.text('Pause Points'), findsNothing);
        expect(find.text('App time'), findsNothing);
        await press(tester, 'Instagram Reels');
        await press(tester, 'Continue');
        expect(find.text('0 feeds selected · Saves on finish'), findsOneWidget);
        expect(reelsEnabled, true);
        await press(tester, 'Start using Stoppdoom');
        expect(operations, [
          'openProbeSettings',
          'configureTracking',
          'complete',
        ]);
        expect(saves.single['enabled'], false);
        expect(reelsEnabled, false);
        expect(find.text('Home fixture'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(host(gate, theme: theme));
        await tester.pumpAndSettle();
        expect(find.text('Home fixture'), findsOneWidget);
      },
    );
  }

  testWidgets('Usage Access and the privacy policy use separate actions', (
    tester,
  ) async {
    await tester.pumpWidget(host(OnboardingScreen(onComplete: () {})));
    await press(tester, 'Get started');
    await press(tester, 'Open Usage Access');
    expect(operations, ['openUsageAccess']);
    expect(accessibilityChoices, isEmpty);

    await tester.pumpWidget(host(const Scaffold(body: DataControls())));
    await press(tester, 'Privacy policy');
    expect(operations, ['openUsageAccess', 'privacy']);
  });

  testWidgets('setup rechecks permission grants and revocation on resume', (
    tester,
  ) async {
    completed = true;
    var didFinish = false;
    await tester.pumpWidget(
      host(OnboardingScreen(onComplete: () => didFinish = true)),
    );
    await press(tester, 'Get started');
    accessible = true;
    usageAccess = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Allowed'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    final allowed = find.text('Allowed');
    final connected = find.text('Connected');
    expect(allowed, findsOneWidget);
    expect(
      tester.getCenter(allowed).dy,
      closeTo(tester.getCenter(find.text('Usage Access')).dy, 1),
    );
    expect(tester.getTopRight(allowed).dx, tester.getTopRight(connected).dx);

    accessible = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await press(tester, 'Continue');
    await press(tester, '60 / day');
    await press(tester, '50');
    await press(tester, 'Save');
    await press(tester, 'Continue');
    expect(find.text('1 feed selected · Saves on finish'), findsOneWidget);
    expect(
      find.text('Off · feed tracking and overlays are paused'),
      findsOneWidget,
    );

    failCompletion = true;
    await press(tester, 'Start using Stoppdoom');
    expect(
      find.text('Could not save setup. Please try again.'),
      findsOneWidget,
    );
    failCompletion = false;
    await press(tester, 'Start using Stoppdoom');
    expect(didFinish, isTrue);
    expect(operations, ['configureTracking', 'complete']);
  });

  for (final (size, scale, brightness) in [
    (const Size(320, 500), 2.0, Brightness.dark),
    (const Size(900, 1000), 1.0, Brightness.light),
  ]) {
    testWidgets('all steps fit and actions stay reachable at $size, $scale×', (
      tester,
    ) async {
      hasShorts = true;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const SetupGate(child: Scaffold(body: Text('Home fixture'))),
        ),
      );
      await tester.pumpAndSettle();
      for (final (heading, action) in [
        ('Stoppdoom', 'Get started'),
        ('Permissions', 'Continue'),
        ('Make it yours.', 'Continue'),
        ('You’re all set!', 'Start using Stoppdoom'),
      ]) {
        expect(find.text(heading), findsOneWidget);
        final button = find.widgetWithText(FilledButton, action);
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(button).dy, lessThan(size.height - 24));
        if (heading == 'Make it yours.') {
          await tester.scrollUntilVisible(
            find.text('YouTube Shorts'),
            110,
            scrollable: find.byType(Scrollable).first,
          );
          final info = find.byTooltip('Customize anytime');
          await tester.scrollUntilVisible(
            info,
            100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(info);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
        await press(tester, action);
      }
      expect(find.text('Home fixture'), findsOneWidget);
    });
  }

  testWidgets('reset needs confirmation and a cancelled export stays quiet', (
    tester,
  ) async {
    await tester.pumpWidget(host(const Scaffold(body: DataControls())));
    await press(tester, 'Export history');
    expect(find.text('History exported as CSV.'), findsNothing);
    await press(tester, 'Reset history');
    await press(tester, 'Cancel');
    expect(operations, ['export']);
    await press(tester, 'Reset history');
    await tester.tap(find.widgetWithText(FilledButton, 'Reset history'));
    await tester.pumpAndSettle();
    expect(operations, ['export', 'reset']);
    expect(find.text('Tracking history cleared.'), findsOneWidget);
  });
}
