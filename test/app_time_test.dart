import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/core/app_time_bridge.dart';
import 'package:stoppdoom/features/app_time/app_time_sections.dart';
import 'package:stoppdoom/features/app_time/manage_apps.dart';

void main() {
  final apps = <Map<String, Object?>>[];
  var permission = false;
  var openedUsageSettings = false;
  var accessibility = true;

  setUp(() {
    apps
      ..clear()
      ..addAll([
        {
          'packageId': 'com.example.reader',
          'name': 'Reader',
          'usageMs': 150000,
          'selected': false,
          'canIntervene': true,
        },
        {
          'packageId': 'com.example.notes',
          'name': 'Notes',
          'usageMs': 0,
          'selected': false,
          'canIntervene': true,
        },
      ]);
    permission = false;
    openedUsageSettings = false;
    accessibility = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppTimeBridge.channel, (call) async {
          switch (call.method) {
            case 'summary':
            case 'apps':
              return {
                'supported': true,
                'permission': permission,
                'sourceReady': permission,
                'accessibility': accessibility,
                'apps': call.method == 'apps'
                    ? apps
                    : apps.where((app) => app['selected'] == true).toList(),
              };
            case 'openUsageAccess':
              openedUsageSettings = true;
              return null;
            case 'icon':
              return null;
            case 'select':
            case 'configure':
              final args = call.arguments as Map;
              final app = apps.singleWhere(
                (app) => app['packageId'] == args['packageId'],
              );
              if (call.method == 'select') app['selected'] = args['selected'];
              if (call.method == 'configure') {
                for (final key in [
                  'limitMinutes',
                  'strict',
                  'entryPause',
                  'sessionPauseMinutes',
                  'pausePointsEnabled',
                ]) {
                  app[key] = args[key];
                }
              }
              return null;
          }
          throw MissingPluginException(call.method);
        });
  });

  testWidgets('Manage Apps searches package IDs and selects without a limit', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ManageAppsScreen(
          scrollUsage: null,
          saveFeed: (_, _) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Usage Access settings'));
    expect(openedUsageSettings, isTrue);
    permission = true;
    accessibility = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Open Usage Access settings'), findsNothing);
    expect(find.textContaining('accessibility in Settings'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'example.reader');
    await tester.pumpAndSettle();
    expect(find.text('Notes'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Reader'));
    await tester.pumpAndSettle();
    expect(apps.first['selected'], isTrue);
    expect(apps.first['limitMinutes'], isNull);
  });

  testWidgets(
    'Unified app editor saves precise daily and session durations together',
    (tester) async {
      permission = true;
      apps.first['selected'] = true;
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [AppTimeSections(openManageApps: () async {})],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Notes'), findsNothing);
      expect(find.textContaining('No daily limit'), findsOneWidget);
      await tester.tap(find.text('Reader').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily time limit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 min'));
      await tester.pumpAndSettle();
      final wheels = find.byType(ListWheelScrollView);
      void selectWheel(int wheel, int value) {
        final controller =
            tester.widget<ListWheelScrollView>(wheels.at(wheel)).controller!
                as FixedExtentScrollController;
        controller.jumpToItem(value);
      }

      selectWheel(0, 1);
      selectWheel(1, 35);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Strict'));

      await tester.ensureVisible(find.text('Pause points'));
      await tester.tap(find.text('Pause points'));
      await tester.pumpAndSettle();
      expect(find.text('5 min'), findsOneWidget);
      final entrySwitch = find.widgetWithText(SwitchListTile, 'On app opening');
      expect(tester.widget<SwitchListTile>(entrySwitch).value, isFalse);
      await tester.ensureVisible(find.byTooltip('Change pause interval'));
      await tester.tap(find.byTooltip('Change pause interval'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      selectWheel(1, 7);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(apps.first['limitMinutes'], isNull);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(apps.first['strict'], true);
      expect(apps.first['pausePointsEnabled'], true);
      expect(apps.first['entryPause'], false);
      expect(apps.first['sessionPauseMinutes'], 7);
      expect(apps.first['limitMinutes'], 95);

      await tester.tap(find.text('Reader').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pause points'));
      await tester.tap(find.text('Pause points'));
      await tester.pumpAndSettle();
      expect(find.text('During usage'), findsNothing);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(apps.first['pausePointsEnabled'], false);
      expect(apps.first['sessionPauseMinutes'], 7);

      await tester.tap(find.text('Reader').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Pause points'));
      await tester.tap(find.text('Pause points'));
      await tester.pumpAndSettle();
      expect(find.text('7 min'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(entrySwitch).value, isFalse);
    },
  );
}
