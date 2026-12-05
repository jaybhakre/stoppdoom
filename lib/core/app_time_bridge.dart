import 'package:flutter/services.dart';

class TrackedApp {
  TrackedApp(Map data)
    : id = data['packageId'] as String,
      name = data['name'] as String,
      selected = data['selected'] == true,
      canIntervene = data['canIntervene'] == true,
      usageMs = data['usageMs'] as int,
      limitMinutes = data['limitMinutes'] as int?,
      strict = data['strict'] == true,
      savedEntryPause = data['entryPause'] == true,
      savedSessionPauseMinutes = data['sessionPauseMinutes'] as int?,
      pausePointsEnabled = data['pausePointsEnabled'] as bool?;

  final String id, name;
  final bool selected, canIntervene, strict, savedEntryPause;
  final bool? pausePointsEnabled;
  final int usageMs;
  final int? limitMinutes, savedSessionPauseMinutes;

  bool get pausesActive =>
      canIntervene &&
      (pausePointsEnabled ??
          (savedEntryPause || savedSessionPauseMinutes != null));
  bool get entryPause => pausesActive && savedEntryPause;
  int? get sessionPauseMinutes => pausesActive ? savedSessionPauseMinutes : null;
}

class AppTimeData {
  AppTimeData(Map data)
    : supported = data['supported'] == true,
      permission = data['permission'] == true,
      sourceReady = data['sourceReady'] == true,
      accessibility = data['accessibility'] == true,
      apps = [for (final row in data['apps'] as List) TrackedApp(row as Map)];

  final bool supported, permission, sourceReady, accessibility;
  final List<TrackedApp> apps;

  String? get status {
    if (!supported) return 'App usage tracking requires Android 9 or later.';
    if (!permission) {
      return 'Allow Usage Access to measure time in selected apps.';
    }
    if (!sourceReady) return 'Android usage data is temporarily unavailable.';
    if (!accessibility) {
      return 'Enable Stoppdoom accessibility in Settings to show interventions.';
    }
    return null;
  }
}

class AppTimeBridge {
  const AppTimeBridge();
  static const channel = MethodChannel('com.stoppdoom.stoppdoom/v1/app-time');

  Future<AppTimeData> read({bool allApps = false}) async {
    final result = await channel.invokeMapMethod<Object?, Object?>(
      allApps ? 'apps' : 'summary',
    );
    if (result == null) throw PlatformException(code: 'unavailable');
    return AppTimeData(result);
  }

  Future<Uint8List?> icon(String id) =>
      channel.invokeMethod<Uint8List>('icon', id);

  Future<void> openUsageAccess() =>
      channel.invokeMethod<void>('openUsageAccess');

  Future<void> select(String id, bool selected) => channel.invokeMethod<void>(
    'select',
    {'packageId': id, 'selected': selected},
  );

  Future<void> configure(
    String id, {
    required int? limitMinutes,
    required bool strict,
    required bool entryPause,
    required int? sessionPauseMinutes,
    required bool? pausePointsEnabled,
  }) => channel.invokeMethod<void>('configure', {
    'packageId': id,
    'limitMinutes': limitMinutes,
    'strict': strict,
    'entryPause': entryPause,
    'sessionPauseMinutes': sessionPauseMinutes,
    'pausePointsEnabled': pausePointsEnabled,
  });
}
