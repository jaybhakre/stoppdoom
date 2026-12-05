import 'package:flutter/services.dart';

typedef SoundClip = ({String id, String name, bool imported});

class SoundSettings {
  const SoundSettings({
    required this.enabled,
    required this.id,
    required this.volume,
    required this.random,
    required this.haptics,
    required this.clips,
  });

  final bool enabled, random, haptics;
  final String id;
  final int volume;
  final List<SoundClip> clips;

  SoundSettings copyWith({
    bool? enabled,
    String? id,
    int? volume,
    bool? random,
    bool? haptics,
  }) => SoundSettings(
    enabled: enabled ?? this.enabled,
    id: id ?? this.id,
    volume: volume ?? this.volume,
    random: random ?? this.random,
    haptics: haptics ?? this.haptics,
    clips: clips,
  );
}

class SoundBridge {
  const SoundBridge();
  static const channel = MethodChannel('com.stoppdoom.stoppdoom/v1/sounds');

  Future<SoundSettings> read() async {
    final data = await channel.invokeMapMethod<Object?, Object?>(
      'soundSettings',
    );
    if (data == null) throw PlatformException(code: 'unavailable');
    return SoundSettings(
      enabled: data['enabled'] as bool,
      id: data['id'] as String,
      volume: data['volume'] as int,
      random: data['random'] as bool,
      haptics: data['haptics'] as bool,
      clips: [
        for (final clip in data['assets'] as List)
          (
            id: clip['id'] as String,
            name: clip['name'] as String,
            imported: clip['imported'] as bool? ?? false,
          ),
      ],
    );
  }

  Future<void> save(SoundSettings value) =>
      channel.invokeMethod<void>('configureSounds', {
        'enabled': value.enabled,
        'id': value.id,
        'volume': value.volume,
        'random': value.random,
        'haptics': value.haptics,
      });

  Future<bool> preview(String id, int volume) async =>
      await channel.invokeMethod<bool>('previewSound', {
        'id': id,
        'volume': volume,
      }) ??
      false;

  Future<void> stopPreview() => channel.invokeMethod<void>('stopSoundPreview');

  Future<String?> importClip() async =>
      (await channel.invokeMapMethod<String, Object?>('importSound'))?['id']
          as String?;

  Future<void> removeImportedClip(String id) =>
      channel.invokeMethod<void>('removeImportedSound', {'id': id});
}
