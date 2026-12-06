import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/app/mascot_accent.dart';
import 'package:stoppdoom/app/shell.dart';
import 'package:stoppdoom/core/app_time_bridge.dart';
import 'package:stoppdoom/core/native_bridge.dart';
import 'package:stoppdoom/core/sound_bridge.dart';
import 'package:stoppdoom/core/setup_bridge.dart';
import 'package:stoppdoom/core/usage.dart';

import 'package:stoppdoom/features/home/home_cards.dart';

void main() {
  var now = DateTime(2026, 12, 2, 12, 13);
  var reelsEnabled = true;
  var reelsBudget = 60;
  var theme = 'system';
  final ranges = <Map>[];
  var hasHistory = true;
  var trackingReady = false;
  var openedAccessibility = false;
  var shortsEnabled = true;
  var viewCount = 7;
  var enforcementMode = "awareness";
  final scrollPauses = <String, ScrollPauseSettings>{};

  setUp(() {
    ranges.clear();
    scrollPauses.clear();
    now = DateTime(2026, 12, 2, 12, 13);
    reelsEnabled = true;
    reelsBudget = 60;
    theme = 'system';
    hasHistory = true;
    trackingReady = false;
    openedAccessibility = false;
    shortsEnabled = true;
    viewCount = 7;
    enforcementMode = "awareness";
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.stoppdoom.stoppdoom/v1/revisions'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.stoppdoom.stoppdoom/v1/clock'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      SetupBridge.channel,
      (_) async => {'onboarded': true, 'feeds': []},
    );
    messenger.setMockMethodCallHandler(
      AppTimeBridge.channel,
      (_) async => {
        'supported': true,
        'permission': true,
        'sourceReady': true,
        'accessibility': true,
        'apps': [],
      },
    );
    messenger.setMockMethodCallHandler(NativeBridge.channel, (call) async {
      switch (call.method) {
        case 'trackingReady':
          return trackingReady;
        case 'openProbeSettings':
          openedAccessibility = call.arguments == true;
          return null;
        case 'revokeProbeConsent':
          trackingReady = false;
          return null;
        case 'civilClock':
          final start = DateTime.utc(now.year, now.month, now.day);
          return {
            'now': start.add(const Duration(hours: 12)).millisecondsSinceEpoch,
            'offsetMs': 0,
            'start': start.millisecondsSinceEpoch,
            'end': start.add(const Duration(days: 1)).millisecondsSinceEpoch,
          };
        case 'setScrollPause':
          final args = call.arguments as Map;
          scrollPauses[args['platform'] as String] = (
            entry: args['entry'] as bool,
            every: args['every'] as int?,
          );
          return null;
        case 'setEnforcementMode':
          enforcementMode = call.arguments as String;
          return null;
        case 'configureTracking':
          final args = call.arguments as Map;
          reelsBudget = args['budget'] as int? ?? reelsBudget;
          if (args['enabled'] case final bool enabled) {
            if (args['platform'] == 'REELS') {
              reelsEnabled = enabled;
            } else {
              shortsEnabled = enabled;
            }
          }
          theme = args['theme'] as String? ?? theme;
          return null;
        case 'historySnapshot':
          final args = call.arguments as Map;
          ranges.add(args);
          const date = '2026-12-02';
          final hasViews =
              hasHistory &&
              (args['first'] as String).compareTo(date) <= 0 &&
              (args['last'] as String).compareTo(date) >= 0;
          return {
            'views': hasViews ? viewCount : 0,
            'elapsedMs': hasViews ? 122000 : 0,
            'longestSessionMs': hasViews ? 90000 : 0,
            'sessions': [
              if (hasViews)
                {'id': 'reels', 'platform': 'REELS', 'elapsedMs': 122000},
            ],
            'peakHour': hasViews ? 11 : -1,
            'theme': theme,
            'mode': enforcementMode,
            if (args['home'] == true)
              'streak': {
                'count': 2,
                'todayCovered': trackingReady,
                'completed': {'2026-11-30': true, '2026-12-01': true},
              },
            'bins': [
              if (hasViews)
                {
                  'date': date,
                  'hour': 11,
                  'platform': 'REELS',
                  'views': viewCount,
                },
            ],
            'platforms': [
              {
                'platform': 'REELS',
                'enabled': reelsEnabled,
                'budget': reelsBudget,
                'pauseOnEntry': scrollPauses['REELS']?.entry,
                'pauseEvery': scrollPauses['REELS']?.every,
              },
              {
                'platform': 'SHORTS',
                'enabled': shortsEnabled,
                'budget': 40,
                'pauseOnEntry': scrollPauses['SHORTS']?.entry,
                'pauseEvery': scrollPauses['SHORTS']?.every,
              },
            ],
          };
      }
      throw MissingPluginException(call.method);
    });
  });

  for (final appearance in ['light', 'dark']) {
    testWidgets(
      'Dashboard uses daily data and exposes four tabs and Settings in $appearance',
      (tester) async {
        final semantics = tester.ensureSemantics();
        trackingReady = true;
        theme = appearance;
        await tester.pumpWidget(StoppdoomApp(now: () => now));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(Scaffold))).brightness,
          appearance == 'dark' ? Brightness.dark : Brightness.light,
        );
        expect(find.text('93 views remaining today'), findsOneWidget);
        final date = find.text('Wednesday, 2 December 2026');
        expect(date, findsOneWidget);
        expect(tester.widget<Text>(date).maxLines, 1);
        expect(
          tester.getCenter(date).dy,
          tester.getCenter(find.text('Active')).dy,
        );
        await tester.scrollUntilVisible(find.text('Streak'), 200);
        expect(find.text('2 days'), findsOneWidget);
        expect(find.text('Last 7 days · 7 views'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('^Today.*2 December 2026.*7 views')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('1 December 2026.*0 views')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('29 November 2026.*unavailable')),
          findsOneWidget,
        );
        final bar = find.bySemanticsLabel(RegExp('Today.*7 views'));
        await tester.ensureVisible(bar);
        await tester.tap(bar);
        await tester.ensureVisible(find.text('7 views').last);
        await tester.pumpAndSettle();
        final footerDate = find.text('2 December 2026');
        expect(footerDate, findsOneWidget);
        expect(tester.widget<Text>(footerDate).maxLines, 1);
        expect(
          find.text('Outlined marks indicate unavailable days.'),
          findsNothing,
        );
        expect(
          find.bySemanticsLabel(
            'Day details · Wednesday, 2 December 2026 · 7 views',
          ),
          findsOneWidget,
        );
        final chartHelp = find.byTooltip('About scrolling activity');
        await tester.ensureVisible(chartHelp);
        await tester.tap(chartHelp);
        await tester.pumpAndSettle();
        final explanation = find.byType(AlertDialog);
        expect(
          find.widgetWithText(AlertDialog, 'Partial coverage'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(AlertDialog, 'Unavailable days'),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(of: explanation, matching: find.text('Done')),
        );
        await tester.pumpAndSettle();
        expect(explanation, findsNothing);
        await tester.scrollUntilVisible(find.text('stoppdoom.'), -220);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        expect(find.text('Time settings'), findsOneWidget);
        expect(find.text('Run setup again'), findsNothing);
        expect(find.text('Appearance'), findsNothing);
        await tester.tap(find.text('Time settings'));
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(SwitchListTile, 'Show age in Time'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tracking'));
        await tester.pumpAndSettle();
        expect(find.text('Tracking active'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        semantics.dispose();
        for (final tab in ['Insights', 'Limits', 'Time']) {
          await tester.tap(find.text(tab));
          if (tab == 'Time') {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            expect(find.text('Set date of birth'), findsOneWidget);
          } else {
            await tester.pumpAndSettle();
          }
          expect(
            find.descendant(of: find.byType(AppBar), matching: find.text(tab)),
            findsOneWidget,
          );
        }
      },
    );
  }

  testWidgets('Home indicator follows Android readiness on resume', (
    tester,
  ) async {
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    expect(find.text('Enable tracking'), findsOneWidget);
    expect(find.text('Tracking is off'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Enable'));
    await tester.pumpAndSettle();
    expect(openedAccessibility, isFalse);
    await tester.tap(find.text('Agree and open settings'));
    await tester.pumpAndSettle();
    expect(openedAccessibility, isTrue);
    await tester.tap(find.text('Enable tracking'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(SwitchListTile, 'Stoppdoom accessibility'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    trackingReady = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Active'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Enable'), findsNothing);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracking'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracked apps'));
    await tester.pumpAndSettle();
    expect(find.text('Manage Apps'), findsOneWidget);
    await tester.tap(find.text('Scroll tracking'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Instagram'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'YouTube'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Enable tracking'), findsOneWidget);
  });

  testWidgets('Tracking settings can withdraw Accessibility consent', (
    tester,
  ) async {
    trackingReady = true;
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracking'));
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(
      SwitchListTile,
      'Stoppdoom accessibility',
    );
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Tracking is off'), findsOneWidget);
  });

  testWidgets('Insights filters civil ranges and handles zero baseline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 980);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('No previous usage to compare'), findsOneWidget);
    expect(find.text('Peak scrolling hour'), findsOneWidget);
    expect(
      ranges.any(
        (m) => m['first'] == '2026-11-30' && m['last'] == '2026-12-02',
      ),
      isTrue,
    );
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    expect(ranges.last, {
      'first': '2026-12-01',
      'last': '2026-12-01',
      'before': '12:13:00.000',
    });
    for (final tick in ['12:00 AM', '6:00 AM', '12:00 PM', '6:00 PM']) {
      expect(find.text(tick), findsNothing);
    }
    expect(find.text('Peak scrolling hour'), findsOneWidget);
    final hour = find.bySemanticsLabel(RegExp(r'^10:00 AM.*0 views$'));
    await tester.ensureVisible(hour);
    await tester.tap(hour);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'^Selected interval.*10:00 AM.*0 views$')),
      findsOneWidget,
    );
    final filter = find.byTooltip('Filter views by platform');
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube Shorts'));
    await tester.pumpAndSettle();

    expect(find.text('Total views'), findsOneWidget);
    expect(find.text('No scrolling activity in this period'), findsOneWidget);
    expect(find.text('No activity yet'), findsOneWidget);
    expect(find.text('0s'), findsOneWidget);
    expect(find.text('By platform'), findsNothing);

    await tester.scrollUntilVisible(find.text('Month'), -120);
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.text('YouTube Shorts'), findsOneWidget);
    expect(find.text('No scrolling activity in this period'), findsOneWidget);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All apps'));
    await tester.pumpAndSettle();
    expect(find.text('2m'), findsOneWidget);
    expect(ranges.last, {
      'first': '2026-11-01',
      'last': '2026-11-02',
      'before': '12:13:00.000',
    });
    expect(find.text('Peak scrolling hour'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'Budget edits, deselection and theme changes reload preferences',
    (tester) async {
      await tester.pumpWidget(StoppdoomApp(now: () => now));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limits'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('60'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(reelsBudget, 5);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Combined daily budget'), findsNothing);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tracking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tracked apps'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scroll tracking'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Instagram'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Personalization'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SegmentedButton<String>>(
          find.byType(SegmentedButton<String>),
        ).selected,
        {'dark'},
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('/ 40 views'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Reels watched'), 160);
      expect(find.text('7'), findsWidgets);
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        Brightness.dark,
      );
    },
  );

  testWidgets('Narrow large text and day change show real empty history', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    trackingReady = true;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    final date = find.text('Wednesday, 2 December 2026');
    final settings = find.byTooltip('Settings');
    expect(tester.widget<Text>(date).maxLines, 1);
    expect(
      tester.getRect(date).bottom,
      lessThan(tester.getRect(find.text('Active')).top),
    );
    expect(tester.getSize(settings), const Size.square(48));
    expect(tester.getRect(settings).right, 300);
    expect(tester.getRect(settings).bottom, lessThan(tester.getRect(date).top));
    now = DateTime(2026, 12, 3);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('100 views remaining today'),
      180,
    );
    await tester.scrollUntilVisible(find.text('Streak'), 200);
    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byType(StreakCard)).dy,
      lessThan(tester.getTopLeft(find.text('Home')).dy),
    );
    expect(tester.takeException(), isNull);
    hasHistory = false;
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('No scrolling activity in this period'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (count, mood, remaining, lightBackground, darkBackground) in [
    (0, MascotFeedback.healthy, '100 views remaining today', 0xfff6f8f1, 0xff141813),
    (50, MascotFeedback.tired, '50 views remaining today', 0xfffcf9f1, 0xff191710),
    (70, MascotFeedback.exhausted, '30 views remaining today', 0xfff8f5fb, 0xff17141b),
    (101, MascotFeedback.wilted, '1 view over budget', 0xfffcf5f6, 0xff1b1416),
  ]) {
    testWidgets('Home displays ${mood.name} for $count recorded views', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      trackingReady = true;
      viewCount = count;
      final palettes = await tester.runAsync(MascotPalettes.load);
      expect(palettes, isNotNull);
      for (final (mode, background) in [
        ('light', lightBackground),
        ('dark', darkBackground),
      ]) {
        theme = mode;
        await tester.pumpWidget(
          StoppdoomApp(
            key: ValueKey(mode),
            now: () => now,
            palettes: palettes,
          ),
        );
        await tester.pumpAndSettle();
        final mascotTitle = find.text(mood.title);
        expect(mascotTitle, findsOneWidget);
        expect(find.byKey(ValueKey(mood)), findsOneWidget);
        expect(find.text(remaining), findsOneWidget);
        expect(
          Theme.of(tester.element(mascotTitle)).scaffoldBackgroundColor,
          Color(background),
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Scroll Pause Points save entry and view intervals per app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Limits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause Points').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Entry pause'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change scroll pause interval'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20 reels').last);
    await tester.pumpAndSettle();
    expect(scrollPauses, {'REELS': (entry: true, every: null)});
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(scrollPauses, {'REELS': (entry: true, every: 20)});

    await tester.tap(find.byTooltip('Change scroll pause interval'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Custom'));
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Done'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField), '27');
    await tester.pumpAndSettle();
    expect(scrollPauses, {'REELS': (entry: true, every: 20)});
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(scrollPauses, {'REELS': (entry: true, every: 27)});
    expect(enforcementMode, 'awareness');
  });

  testWidgets('Limits tabs keep separate scroll positions on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      AppTimeBridge.channel,
      (call) async => call.method == 'icon'
          ? null
          : {
              'supported': true,
              'permission': true,
              'sourceReady': true,
              'accessibility': true,
              'apps': [
                for (var i = 1; i <= 6; i++)
                  {
                    'packageId': 'example.app$i',
                    'name': 'App $i',
                    'selected': true,
                    'canIntervene': true,
                    'usageMs': 60_000,
                    'limitMinutes': 20,
                  },
              ],
            },
    );
    await tester.pumpWidget(StoppdoomApp(now: () => now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Limits'));
    await tester.pumpAndSettle();

    final list = find.byType(Scrollable);
    double position() => tester.state<ScrollableState>(list).position.pixels;
    expect(find.text('Scroll Budgets'), findsOneWidget);
    expect(find.text('Managed apps'), findsNothing);
    await tester.drag(list, const Offset(0, -180));
    await tester.pumpAndSettle();
    final scrollPosition = position();
    expect(scrollPosition, greaterThan(0));

    await tester.tap(find.text('Time limits'));
    await tester.pumpAndSettle();
    expect(find.text('Scroll Budgets'), findsNothing);
    expect(find.text('Managed apps'), findsOneWidget);
    expect(position(), 0);
    await tester.drag(list, const Offset(0, -160));
    await tester.pumpAndSettle();
    final timePosition = position();
    expect(timePosition, greaterThan(0));

    await tester.tap(find.text('Scroll limits'));
    await tester.pumpAndSettle();
    expect(position(), scrollPosition);
    await tester.tap(find.text('Time limits'));
    await tester.pumpAndSettle();
    expect(position(), timePosition);
    expect(tester.takeException(), isNull);
  });

  for (final appearance in ['light', 'dark']) {
    testWidgets(
      'Limits keeps mode control and Settings opens Doom Sounds in $appearance',
      (tester) async {
        theme = appearance;
        tester.view.physicalSize = const Size(500, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SoundBridge.channel, (call) async {
              switch (call.method) {
                case 'soundSettings':
                  return {
                    'enabled': false,
                    'id': 'tap',
                    'volume': 50,
                    'random': false,
                    'haptics': false,
                    'assets': [
                      {'id': 'tap', 'name': 'Soft tap'},
                    ],
                  };
                case 'stopSoundPreview':
                  return null;
              }
              throw MissingPluginException(call.method);
            });
        await tester.pumpWidget(StoppdoomApp(now: () => now));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Limits'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Enforcement Mode'), 120);
        await tester.ensureVisible(find.text('Strict'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Strict'));
        await tester.pumpAndSettle();
        expect(enforcementMode, 'strict');
        expect(
          find.text('Pause the feed when that app reaches its daily limit.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Time limits'));
        await tester.pumpAndSettle();
        expect(find.text('Enforcement Mode'), findsNothing);
        expect(find.text('Managed apps'), findsOneWidget);
        await tester.tap(find.text('Add app'));
        await tester.pumpAndSettle();
        expect(find.text('Search installed apps'), findsOneWidget);
        expect(find.text('Scroll tracking'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Managed apps'), findsOneWidget);
        expect(find.text('Doom Sounds'), findsNothing);
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Personalization'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Doom Sounds'), 140);
        await tester.tap(find.text('Doom Sounds'));
        await tester.pumpAndSettle();
        expect(find.text('Sound cues'), findsOneWidget);
        expect(find.text('Preview'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Personalization'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Settings'), findsOneWidget);
      },
    );
  }

  test('Mascot thresholds and unavailable data use exact cutoffs', () {
    MascotFeedback? mood(int count, {bool active = true, int? limit = 100}) =>
        MascotFeedback.forUsage(active: active, count: count, limit: limit);
    expect(mood(49), MascotFeedback.healthy);
    expect(mood(69), MascotFeedback.tired);
    expect(mood(99), MascotFeedback.exhausted);
    expect(mood(100), MascotFeedback.wilted);
    expect(mood(0, active: false), isNull);
    expect(mood(0, limit: 0), isNull);
    expect(mood(0, limit: null), isNull);
  });

  test('Comparison clamps to the end of shorter previous months', () {
    final window = Period.month.window(DateTime(2026, 3, 31, 12));
    expect(dateKey(window.previousEnd), '2026-02-28');
    expect(window.before, isNull);
    expect(window.daysElapsed, 31);
  });
}
