import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/native_bridge.dart';
import 'usage_widgets.dart';

class MindfulnessActivitiesScreen extends StatefulWidget {
  const MindfulnessActivitiesScreen({required this.bridge, super.key});

  final NativeBridge bridge;

  @override
  State<MindfulnessActivitiesScreen> createState() =>
      _MindfulnessActivitiesScreenState();
}

class _MindfulnessActivitiesScreenState
    extends State<MindfulnessActivitiesScreen> {
  static const activities = {
    'breathing': 'Guided breathing',
    'lookAway': 'Look away',
    'stretch': 'Micro stretch',
    'grounding': 'Grounding',
    'reset': 'Quick reset',
  };
  Set<String>? enabled;
  bool busy = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() => update(() async {
    final settings = await widget.bridge.mindfulnessSettings();
    if (!mounted) return;
    setState(() {
      enabled = (settings['enabled'] as List).cast<String>().toSet();
    });
  });

  Future<void> save(Set<String> next) => update(() async {
    await widget.bridge.saveMindfulnessSettings(next, null);
    if (!mounted) return;
    setState(() => enabled = next);
  });

  Future<void> update(Future<void> Function() operation) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
    } on PlatformException catch (exception) {
      if (mounted) setState(() => error = exception.message);
    } on MissingPluginException {
      if (mounted) setState(() => error = 'Activities are unavailable.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = enabled;
    return Scaffold(
      appBar: AppBar(title: const Text('Mindfulness Activities')),
      body: ScreenList([
        const Caption(
          'Scroll and Time Pause Points pick an exercise at random from the activities you enable.',
        ),
        if (error case final message?) Caption(message),
        if (selected == null)
          if (busy)
            const Center(child: CircularProgressIndicator())
          else
            OutlinedButton(onPressed: load, child: const Text('Retry'))
        else ...[
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final activity in activities.entries)
                  SwitchListTile(
                    title: Text(activity.value),
                    value: selected.contains(activity.key),
                    onChanged: busy
                        ? null
                        : (on) {
                            final next = {...selected};
                            if (on) {
                              next.add(activity.key);
                            } else {
                              next.remove(activity.key);
                            }
                            save(next);
                          },
                  ),
              ],
            ),
          ),
          if (selected.isEmpty)
            const Caption(
              'Scroll and Time pauses will let you continue without an exercise.',
            ),
        ],
      ]),
    );
  }
}
