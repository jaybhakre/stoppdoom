import 'package:flutter/services.dart';

import 'usage.dart';

class SetupStatus {
  SetupStatus(Map data)
    : onboarded = data['onboarded'] == true,
      accessibility = data['accessibility'] == true,
      connected = data['connected'] == true,
      appTimeSupported = data['appTimeSupported'] == true,
      usageAccess = data['usageAccess'] == true,
      notifications = data['notifications'] == true,
      notificationsAllowed = data['notificationsAllowed'] == true,
      version = data['version'] as String?,
      feeds = {
        for (final row in data['feeds'] as List)
          Feed.values.byName((row['key'] as String).toLowerCase()): (
            enabled: row['enabled'] as bool,
            limit: row['budget'] as int,
            pause: (entry: row['entry'] as bool, every: row['every'] as int?),
          ),
      };

  final bool onboarded, accessibility, connected, appTimeSupported, usageAccess;
  final bool notifications, notificationsAllowed;
  final String? version;
  final Map<Feed, Budget> feeds;
}

enum SettingsExternalLink { coffee, kulhad, feedback, privacy }

class SetupBridge {
  const SetupBridge();

  static const channel = MethodChannel('com.stoppdoom.stoppdoom/v1/setup');

  Future<SetupStatus> status() async {
    final response = await channel.invokeMapMethod<Object?, Object?>('status');
    if (response == null) throw PlatformException(code: 'unavailable');
    return SetupStatus(response);
  }

  Future<void> complete() => channel.invokeMethod<void>('complete');
  Future<bool> export() async =>
      await channel.invokeMethod<bool>('export') == true;
  Future<void> reset() => channel.invokeMethod<void>('reset');
  Future<bool> setNotifications(bool enabled) async =>
      await channel.invokeMethod<bool>('notifications', enabled) == true;
  Future<void> openNotificationSettings() =>
      channel.invokeMethod<void>('openNotificationSettings');
  Future<void> openSettingsLink(SettingsExternalLink link) =>
      channel.invokeMethod<void>('openSupportLink', link.name);
}
