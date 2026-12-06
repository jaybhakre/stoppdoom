import 'package:flutter/material.dart';

import '../../core/setup_bridge.dart';
import '../usage_widgets.dart';

class DataControls extends StatefulWidget {
  const DataControls({super.key});

  @override
  State<DataControls> createState() => _DataControlsState();
}

class _DataControlsState extends State<DataControls> {
  static const _bridge = SetupBridge();
  bool _busy = false;

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _operate(Future<void> Function() action, String error) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) _message(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() => _operate(() async {
    if (await _bridge.export() && mounted) _message('History exported as CSV.');
  }, 'Could not export history.');

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset tracking history?'),
        scrollable: true,
        content: const Text(
          'This permanently clears recorded views, scrolling time, app time and '
          'streaks. Your selected apps, budgets, settings and exported files are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset history'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _operate(() async {
      await _bridge.reset();
      if (mounted) _message('Tracking history cleared.');
    }, 'Could not reset tracking history.');
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Column(
      children: [
        const ListTile(
          leading: Icon(Icons.lock_outline_rounded),
          title: Text('Stored on this device'),
          subtitle: Text(
            'Stoppdoom stores usage and settings locally. It works offline and '
            'does not save messages, screenshots or video content.',
          ),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.policy_outlined),
          title: const Text('Privacy policy'),
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: _busy
              ? null
              : () => _operate(
                  () => _bridge.openSettingsLink(SettingsExternalLink.privacy),
                  'Could not open the privacy policy.',
                ),
        ),
        ListTile(
          leading: const Icon(Icons.file_download_outlined),
          title: const Text('Export history'),
          subtitle: const Text(
            'Save a CSV of views, scrolling time and app time',
          ),
          onTap: _busy ? null : _export,
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline_rounded),
          title: const Text('Reset history'),
          onTap: _busy ? null : _reset,
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.info_outline_rounded),
          title: const Text('About Stoppdoom'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const _About()),
          ),
        ),
      ],
    ),
  );
}

class _About extends StatefulWidget {
  const _About();

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  late final _status = const SetupBridge().status();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About')),
    body: ScreenList([
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stoppdoom', style: Theme.of(context).textTheme.titleLarge),
            const Caption('Control the scroll, not the app.'),
            FutureBuilder(
              future: _status,
              builder: (context, snapshot) => switch (snapshot.data?.version) {
                final String version => Caption('Version $version'),
                null => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
      Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          title: const Text('Open-source licenses'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              showLicensePage(context: context, applicationName: 'Stoppdoom'),
        ),
      ),
    ]),
  );
}

class BudgetNotificationSetting extends StatefulWidget {
  const BudgetNotificationSetting({super.key});

  @override
  State<BudgetNotificationSetting> createState() =>
      _BudgetNotificationSettingState();
}

class _BudgetNotificationSettingState extends State<BudgetNotificationSetting>
    with WidgetsBindingObserver {
  static const _bridge = SetupBridge();
  late Future<SetupStatus> _status = _bridge.status();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _status = _bridge.status());
    }
  }

  Future<void> _change(bool enabled) async {
    setState(() => _busy = true);
    try {
      final saved = await _bridge.setNotifications(enabled);
      if (enabled &&
          mounted &&
          (!saved || !(await _bridge.status()).notificationsAllowed)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Android notifications are turned off.'),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () async {
                try {
                  await _bridge.openNotificationSettings();
                } catch (_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Could not open notification settings.'),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save notifications.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = _bridge.status();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _status,
    builder: (context, snapshot) {
      final status = snapshot.data;
      return Card(
        margin: EdgeInsets.zero,
        child: SwitchListTile(
          title: const Text('Scroll budget notifications'),
          subtitle: Text(
            snapshot.hasError
                ? 'Notification status is unavailable'
                : status?.notifications == true && !status!.notificationsAllowed
                ? 'Enabled here · blocked in Android settings'
                : 'Notify me when I reach a daily scroll budget',
          ),
          value: status?.notifications == true,
          onChanged: status == null || _busy ? null : _change,
        ),
      );
    },
  );
}
