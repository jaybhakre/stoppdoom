import 'package:flutter/services.dart';

class NativeBridge {
  const NativeBridge();

  static const channel = MethodChannel('com.stoppdoom.stoppdoom/v1/tracking');

  Future<void> openProbeSettings({required bool acceptedDisclosure}) =>
      channel.invokeMethod<void>('openProbeSettings', acceptedDisclosure);

  Future<void> revokeProbeConsent() =>
      channel.invokeMethod<void>('revokeProbeConsent');

  Future<bool> trackingReady() async {
    final ready = await channel.invokeMethod<bool>('trackingReady');
    if (ready == null) {
      throw PlatformException(
        code: 'unavailable',
        message: 'Missing readiness',
      );
    }
    return ready;
  }
}

extension TrackingHistoryBridge on NativeBridge {
  static const _events = EventChannel('com.stoppdoom.stoppdoom/v1/revisions');

  Stream<int> get historyRevisions => _events.receiveBroadcastStream().map(
    (event) => (event as Map)['revision'] as int,
  );

  Future<void> configure({
    String? platform,
    int? budget,
    bool? enabled,
    String? theme,
  }) => NativeBridge.channel.invokeMethod<void>('configureTracking', {
    'platform': ?platform,
    'budget': ?budget,
    'enabled': ?enabled,
    'theme': ?theme,
  });

  Future<void> setScrollPause(String platform, bool entry, int? every) =>
      NativeBridge.channel.invokeMethod<void>('setScrollPause', {
        'platform': platform,
        'entry': entry,
        'every': every,
      });

  Future<void> setEnforcementMode(String mode) =>
      NativeBridge.channel.invokeMethod<void>('setEnforcementMode', mode);

  Future<void> setIslandEnabled(bool enabled) =>
      NativeBridge.channel.invokeMethod<void>('setIslandEnabled', enabled);

  /// Inclusive ISO local dates, using the observed civil date for each record.
  Future<Map<Object?, Object?>> historySnapshot(
    String first,
    String last, {
    String? before,
    bool home = false,
  }) async {
    final snapshot = await NativeBridge.channel
        .invokeMapMethod<Object?, Object?>('historySnapshot', {
          'first': first,
          'last': last,
          'before': ?before,
          if (home) 'home': true,
        });
    if (snapshot == null) {
      throw PlatformException(code: 'unavailable', message: 'Missing history');
    }
    return snapshot;
  }
}

extension MindfulnessBridge on NativeBridge {
  Future<Map<String, Object?>> mindfulnessSettings() async {
    final settings = await NativeBridge.channel
        .invokeMapMethod<String, Object?>('mindfulnessSettings');
    if (settings == null) {
      throw PlatformException(
        code: 'unavailable',
        message: 'Activities are unavailable.',
      );
    }
    return settings;
  }

  Future<void> saveMindfulnessSettings(
    Set<String> enabled,
    String? preferred,
  ) => NativeBridge.channel.invokeMethod<void>('saveMindfulnessSettings', {
    'enabled': enabled.toList(),
    'preferred': preferred,
  });
}

extension CivilTimeBridge on NativeBridge {
  static const _clock = EventChannel('com.stoppdoom.stoppdoom/v1/clock');
  static final _clockChanges = _clock.receiveBroadcastStream().map<void>(
    (_) {},
  );

  Stream<void> get clockChanges => _clockChanges;

  Future<Map<String, int>> civilClock() async {
    final clock = await NativeBridge.channel.invokeMapMethod<String, int>(
      'civilClock',
    );
    if (clock == null) {
      throw PlatformException(
        code: 'unavailable',
        message: 'Missing civil clock',
      );
    }
    return clock;
  }

  Future<void> setDateOfBirth(String? dob) =>
      NativeBridge.channel.invokeMethod<void>('setDateOfBirth', dob);
}
