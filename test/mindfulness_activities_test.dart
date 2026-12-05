import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/core/native_bridge.dart';
import 'package:stoppdoom/features/mindfulness_activities.dart';

void main() {
  testWidgets('saves which exercises may be picked at random', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(NativeBridge.channel, (call) async {
      switch (call.method) {
        case 'mindfulnessSettings':
          return {
            'enabled': ['reset', 'breathing'],
            'preferred': 'reset',
          };
        case 'saveMindfulnessSettings':
          calls.add(call.arguments as Map<Object?, Object?>);
          return null;
        default:
          throw MissingPluginException(call.method);
      }
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(NativeBridge.channel, null);
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: MindfulnessActivitiesScreen(bridge: NativeBridge()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DropdownButton<String>), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Quick reset'));
    await tester.pumpAndSettle();
    expect(calls.last['enabled'], ['breathing']);
    expect(calls.last['preferred'], isNull);
  });
}
