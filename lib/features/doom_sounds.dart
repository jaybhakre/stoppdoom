import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/sound_bridge.dart';
import 'usage_widgets.dart';

class DoomSoundsScreen extends StatefulWidget {
  const DoomSoundsScreen({super.key});

  @override
  State<DoomSoundsScreen> createState() => _DoomSoundsScreenState();
}

class _DoomSoundsScreenState extends State<DoomSoundsScreen> {
  static const _bridge = SoundBridge();
  SoundSettings? settings;
  bool busy = true;
  String? feedback;
  double? draftVolume;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() => run(() async {
    final value = await _bridge.read();
    if (mounted) setState(() => settings = value);
  });

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await action();
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => feedback = error.message ?? 'Doom Sounds unavailable.');
      }
    } on MissingPluginException {
      if (mounted) setState(() => feedback = 'Doom Sounds unavailable.');
    } finally {
      if (mounted) {
        setState(() {
          draftVolume = null;
          busy = false;
        });
      }
    }
  }

  Future<void> save(SoundSettings value) => run(() async {
    await _bridge.save(value);
    if (mounted) setState(() => settings = value);
  });

  Future<void> manageClips(SoundSettings value) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * .72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Cue sounds', style: Theme.of(sheetContext).textTheme.titleLarge),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final clip in value.clips)
                      ListTile(
                        leading: Icon(clip.imported ? Icons.audio_file_rounded : Icons.music_note_rounded),
                        title: Text(clip.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (value.id == clip.id) const Icon(Icons.check_rounded),
                            if (clip.imported)
                              IconButton(
                                tooltip: 'Remove ${clip.name}',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () => Navigator.pop(sheetContext, 'remove:${clip.id}'),
                              ),
                          ],
                        ),
                        onTap: () => Navigator.pop(sheetContext, 'select:${clip.id}'),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(sheetContext, 'import'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Import local audio'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'import') {
      await run(() async {
        final id = await _bridge.importClip();
        if (id == null) return;
        final updated = (await _bridge.read()).copyWith(id: id);
        await _bridge.save(updated);
        if (mounted) setState(() => settings = updated);
      });
      return;
    }
    final separator = action.indexOf(':');
    if (separator < 0) return;
    final operation = action.substring(0, separator);
    final id = action.substring(separator + 1);
    if (operation == 'select') {
      final updated = value.copyWith(id: id);
      await save(updated);
    } else if (operation == 'remove') {
      final clip = value.clips.where((clip) => clip.id == id).firstOrNull;
      if (clip == null) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Remove imported sound?'),
          content: Text('“${clip.name}” will be removed from this device.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remove')),
          ],
        ),
      );
      if (confirmed != true) return;
      await run(() async {
        await _bridge.removeImportedClip(id);
        final updated = await _bridge.read();
        if (mounted) setState(() => settings = updated);
      });
    }
  }

  @override
  void dispose() {
    unawaited(_bridge.stopPreview().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Doom Sounds')),
      body: ScreenList([
        const Caption(
          'In Discipline mode, a cue plays when a tracked app reaches its own daily limit and on each newly counted view after that.',
        ),
        if (value == null && busy)
          const Center(child: CircularProgressIndicator())
        else if (value == null)
          OutlinedButton(onPressed: load, child: const Text('Retry'))
        else ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sound cues'),
                  value: value.enabled,
                  onChanged: busy
                      ? null
                      : (enabled) => save(value.copyWith(enabled: enabled)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Haptics'),
                  subtitle: const Text(
                    'Vibrate for Discipline cues, subject to device settings.',
                  ),
                  value: value.haptics,
                  onChanged: busy
                      ? null
                      : (haptics) => save(value.copyWith(haptics: haptics)),
                ),
              ],
            ),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cue sound'),
                  subtitle: Text(value.clips.where((clip) => clip.id == value.id).firstOrNull?.name ?? 'Choose a sound'),
                  trailing: const Icon(Icons.expand_more_rounded),
                  onTap: busy ? null : () => manageClips(value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Random sound each time'),
                  value: value.random,
                  onChanged: busy
                      ? null
                      : (random) => save(value.copyWith(random: random)),
                ),
                Text('Volume ${(draftVolume ?? value.volume).round()}%'),
                Slider(
                  value: draftVolume ?? value.volume.toDouble(),
                  max: 100,
                  semanticFormatterCallback: (volume) =>
                      '${volume.round()} percent',
                  onChanged: busy
                      ? null
                      : (volume) => setState(() => draftVolume = volume),
                  onChangeEnd: busy
                      ? null
                      : (volume) =>
                            save(value.copyWith(volume: volume.round())),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              final allowed = await _bridge.preview(
                                value.id,
                                value.volume,
                              );
                              if (!allowed && mounted) {
                                setState(
                                  () => feedback =
                                      'Preview unavailable. Check volume, silent mode and Do Not Disturb.',
                                );
                              }
                            }),
                      child: const Text('Preview'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => run(_bridge.stopPreview),
                      child: const Text('Stop preview'),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => manageClips(value),
                      icon: const Icon(Icons.library_music_outlined),
                      label: const Text('Manage sounds'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Caption(
            'Android may limit sound while another app is in the foreground.',
          ),
        ],
        if (feedback case final message?)
          Semantics(liveRegion: true, child: Caption(message)),
      ]),
    );
  }
}
