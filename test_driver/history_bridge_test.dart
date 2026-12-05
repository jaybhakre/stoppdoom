import 'dart:convert';

import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  final driver = await FlutterDriver.connect();
  try {
    final first = await driver.requestData('snapshot');
    final snapshot = jsonDecode(first) as Map;
    if (snapshot['revision'] is! int || snapshot['views'] is! int) {
      throw StateError('Missing durable revision or view total');
    }
    if (await driver.requestData('snapshot') != first) {
      throw StateError('Resubscribing changed the stationary history');
    }
    if (await driver.requestData('invalid') != 'invalid') {
      throw StateError('Invalid dates must produce the typed bridge error');
    }
    if (await driver.requestData('invalid-budget') != 'invalid') {
      throw StateError('Invalid budgets must produce the typed bridge error');
    }
    final clock = jsonDecode(await driver.requestData('clock')) as Map;
    final now = clock['now'] as int;
    if ((clock['start'] as int) > now ||
        (clock['end'] as int) <= now ||
        clock['offsetMs'] is! int) {
      throw StateError(
        'Android clock must contain the current instant within its civil day',
      );
    }
    if (await driver.requestData('dob:2100-02-29') != 'invalid') {
      throw StateError('Impossible DOB must produce the typed bridge error');
    }
    try {
      final saved =
          jsonDecode(await driver.requestData('dob:2000-02-29')) as Map;
      final cleared = jsonDecode(await driver.requestData('dob:')) as Map;
      if (saved['dob'] != '2000-02-29' || cleared['dob'] != null) {
        throw StateError('DOB must round-trip and clear through Room');
      }
    } finally {
      await driver.requestData("dob:${snapshot['dob'] ?? ''}");
    }
    Map reels(Map response) => (response['platforms'] as List)
        .cast<Map>()
        .singleWhere((row) => row['platform'] == 'REELS');
    final budget = reels(snapshot)['budget'] as int;
    final edited = budget == 23 ? 24 : 23;
    try {
      final updated =
          jsonDecode(await driver.requestData('budget:$edited')) as Map;
      if (reels(updated)['budget'] != edited ||
          updated['views'] != snapshot['views'] ||
          (updated['revision'] as int) <= (snapshot['revision'] as int)) {
        throw StateError(
          'Budget changes must persist, advance revision and preserve views',
        );
      }
    } finally {
      await driver.requestData('budget:$budget');
    }
  } finally {
    await driver.close();
  }
}
