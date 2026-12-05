import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppdoom/app/navigation_dock.dart';
import 'package:stoppdoom/app/theme.dart';
import 'package:stoppdoom/features/activity_bars.dart';

const _boundary = ValueKey('ink-surface');

Future<List<int>> _pixels(WidgetTester tester, List<Offset> points) async {
  final finder = find.byKey(_boundary);
  final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
  final origin = tester.getTopLeft(finder);
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return [
        for (final point in points)
          rgba.getUint32(
            ((point.dy - origin.dy).floor() * image.width +
                    (point.dx - origin.dx).floor()) *
                4,
          ),
      ];
    } finally {
      image.dispose();
    }
  }))!;
}

Future<void> _mount(WidgetTester tester, Brightness brightness, Widget child) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(brightness),
        home: Scaffold(
          body: RepaintBoundary(
            key: _boundary,
            child: ColoredBox(
              color: AppTheme.build(brightness).scaffoldBackgroundColor,
              child: Center(child: SizedBox(width: 320, child: child)),
            ),
          ),
        ),
      ),
    );

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Dock tab shows clipped feedback in ${brightness.name}',
      (tester) async {
        await _mount(
          tester,
          brightness,
          NavigationDock(selected: 0, onSelect: (_) {}),
        );
        final tab = find
            .descendant(
              of: find.byType(NavigationDock),
              matching: find.byType(InkWell),
            )
            .last;
        final bounds = tester.getRect(tab);
        final points = [
          bounds.topLeft + const Offset(2, 2),
          bounds.centerLeft + const Offset(13, 0),
        ];
        final before = await _pixels(tester, points);
        final press = await tester.startGesture(bounds.center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        final during = await _pixels(tester, points);
        expect(during.first, before.first);
        expect(during.last, isNot(before.last));
        await press.cancel();
        await tester.pumpAndSettle();
      },
    );

    testWidgets('Card and expansion ink stays rounded in ${brightness.name}', (
      tester,
    ) async {
      await _mount(
        tester,
        brightness,
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            title: const Text('Tracked apps'),
            children: [
              SwitchListTile(
                value: true,
                title: const Text('Instagram'),
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      final card = find.byType(Card);
      final header = find.byType(ListTile).first;
      final top = tester.getTopLeft(card);
      final offCorner = top + const Offset(2, 2);
      final inHeader = top + const Offset(32, 38);
      final before = await _pixels(tester, [offCorner, inHeader]);
      final press = await tester.startGesture(tester.getCenter(header));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final during = await _pixels(tester, [offCorner, inHeader]);
      expect(during.first, before.first);
      expect(during.last, isNot(before.last));
      await press.up();
      await tester.pumpAndSettle();

      expect(find.text('Instagram'), findsOneWidget);
      final bottom = tester.getBottomLeft(card);
      final expandedCorner = bottom + const Offset(2, -2);
      final inRow = bottom + const Offset(32, -13);
      final expanded = await _pixels(tester, [expandedCorner, inRow]);
      final rowPress = await tester.startGesture(
        tester.getCenter(find.byType(SwitchListTile)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final rowDuring = await _pixels(tester, [expandedCorner, inRow]);
      expect(rowDuring.first, before.first);
      expect(rowDuring.last, isNot(expanded.last));
      await rowPress.cancel();
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(tester.getSize(card).height, tester.getSize(header).height);
    });

    testWidgets('Chart hover and press stay on the bar in ${brightness.name}', (
      tester,
    ) async {
      await _mount(
        tester,
        brightness,
        const ActivityBars([
          ActivitySample(label: 'Monday', tick: 'M', views: 2, complete: true),
          ActivitySample(label: 'Tuesday', tick: 'T', views: 4, complete: true),
        ], highlight: 1, showCoverageHelp: false),
      );
      final columns = find
          .descendant(
            of: find.byType(ActivityBars),
            matching: find.byType(InkWell),
          );
      final rect = tester.getRect(columns.first);
      final defaultRect = tester.getRect(columns.last);
      final aboveBar = Offset(rect.center.dx, rect.top + 12);
      final inBar = Offset(rect.center.dx, rect.bottom - 22);
      final besideBar = Offset(rect.left + 5, rect.bottom - 22);
      final defaultBar = Offset(defaultRect.center.dx, defaultRect.bottom - 22);
      final points = [aboveBar, inBar, besideBar, defaultBar];
      final before = await _pixels(tester, points);

      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: aboveBar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final hovered = await _pixels(tester, points);
      expect(hovered[0], before[0]);
      expect(hovered[1], isNot(before[1]));
      expect(hovered[2], before[2]);
      await mouse.removePointer();
      await tester.pumpAndSettle();

      final touch = await tester.startGesture(aboveBar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final pressed = await _pixels(tester, points);
      expect(pressed[0], before[0]);
      expect(pressed[1], isNot(before[1]));
      expect(pressed[2], before[2]);
      await touch.up();
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('2 views'), findsOneWidget);
      final selected = await _pixels(tester, points);
      expect(selected[0], before[0]);
      expect(selected[1], isNot(before[1]));
      expect(selected[2], before[2]);
      expect(selected[1], before[3]);
      expect(selected[3], before[1]);
    });
  }
}
