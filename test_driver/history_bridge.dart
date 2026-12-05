import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:stoppdoom/core/native_bridge.dart';

void main() {
  enableFlutterDriverExtension(
    handler: (request) async {
      const bridge = NativeBridge();
      final subscription = bridge.historyRevisions.listen((_) {});
      try {
        if (request == 'invalid-budget') {
          await bridge.configure(platform: 'REELS', budget: 0);
        }
        if (request?.startsWith('budget:') ?? false) {
          await bridge.configure(
            platform: 'REELS',
            budget: int.parse(request!.substring(7)),
          );
        }
        if (request == 'clock') {
          final changes = bridge.clockChanges.listen((_) {});
          try {
            return jsonEncode(await bridge.civilClock());
          } finally {
            await changes.cancel();
          }
        }
        if (request?.startsWith('dob:') ?? false) {
          final value = request!.substring(4);
          await bridge.setDateOfBirth(value.isEmpty ? null : value);
        }
        final first = request == 'invalid' ? '' : '2026-12-01';
        final snapshot = await bridge.historySnapshot(first, '2026-12-31');
        return jsonEncode(snapshot);
      } on PlatformException catch (error) {
        return error.code;
      } finally {
        await subscription.cancel();
      }
    },
  );
  runApp(const MaterialApp(home: SizedBox()));
}
