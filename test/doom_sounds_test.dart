import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/core/sound_bridge.dart';
import 'package:stoppdoom/features/doom_sounds.dart';

void main() {
  testWidgets('Opt-in, selected preview, cancelled and successful import use the sound bridge', (tester) async {
    tester.view.physicalSize = const Size(500, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <MethodCall>[];
    final settings = <String, Object?>{
      'enabled': false,
      'id': 'tap',
      'volume': 50,
      'random': false,
      'haptics': false,
    };
    final clips = <Map<String, String>>[
      {'id': 'tap', 'name': 'Soft tap'},
      {'id': 'chime', 'name': 'Chime'},
    ];
    var cancel = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SoundBridge.channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'soundSettings':
              return {...settings, 'assets': clips};
            case 'configureSounds':
              settings.addAll(Map<String, Object?>.from(call.arguments as Map));
              return null;
            case 'previewSound':
              return true;
            case 'stopSoundPreview':
              return null;
            case 'importSound':
              if (cancel) return null;
              final clip = {'id': 'local', 'name': 'Imported tone'};
              clips.add(clip);
              return clip;
          }
          throw MissingPluginException(call.method);
        });

    await tester.pumpWidget(const MaterialApp(home: DoomSoundsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Sound cues'));
    await tester.pumpAndSettle();
    expect(settings['enabled'], true);
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    final preview = calls.singleWhere((call) => call.method == 'previewSound');
    expect(preview.arguments, {'id': 'tap', 'volume': 50});
    await tester.tap(find.text('Stop preview'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'stopSoundPreview');
    await tester.tap(find.text('Manage sounds'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import local audio'));
    await tester.pumpAndSettle();
    expect(settings['id'], 'tap');
    cancel = false;
    await tester.tap(find.text('Manage sounds'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import local audio'));
    await tester.pumpAndSettle();
    expect(settings['id'], 'local');
    expect(find.text('Imported tone'), findsOneWidget);
  });
}
