import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/native_bridge.dart';
import '../settings.dart' show showSaveError;
import '../usage_widgets.dart';
import 'calendar_cards.dart';
import 'civil_time.dart';
import 'daily_countdown.dart';
import 'date_of_birth_picker.dart';

class TimeScreen extends StatefulWidget {
  const TimeScreen({
    required this.bridge,
    required this.dob,
    required this.preferencesAvailable,
    required this.saveDateOfBirth,
    this.visible = true,
    super.key,
  });

  final NativeBridge bridge;
  final String? dob;
  final bool preferencesAvailable;
  final bool visible;
  final Future<bool> Function(DateTime?) saveDateOfBirth;

  @override
  State<TimeScreen> createState() => _TimeScreenState();
}

class _TimeScreenState extends State<TimeScreen> with WidgetsBindingObserver {
  CivilClock? clock;
  Timer? timer;
  StreamSubscription<void>? changes;
  bool appResumed = true;
  bool get active => widget.visible && appResumed;
  bool clockError = false;
  bool saving = false;
  int request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (active) startClock();
  }

  @override
  void didUpdateWidget(covariant TimeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) {
      if (active) {
        startClock();
      } else {
        timer?.cancel();
        request++;
      }
    }
  }

  void startClock() {
    changes ??= widget.bridge.clockChanges.listen((_) {
      if (active) unawaited(refresh());
    }, onError: (Object _) {});
    unawaited(refresh());
  }

  Future<void> refresh() async {
    timer?.cancel();
    final ticket = ++request;
    try {
      final next = CivilClock(await widget.bridge.civilClock());
      if (!mounted || ticket != request) return;
      setState(() {
        clock = next;
        clockError = false;
      });
      if (active) timer = Timer(next.untilRefresh, refresh);
    } catch (_) {
      if (!mounted || ticket != request) return;
      setState(() => clockError = true);
      if (active) timer = Timer(const Duration(minutes: 1), refresh);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    setState(() => appResumed = resumed);
    if (active) {
      startClock();
    } else {
      timer?.cancel();
      request++;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    changes?.cancel();
    super.dispose();
  }

  Future<void> setDateOfBirth(DateTime today) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final date = await pickDateOfBirth(context, today: today);
      if (date == null || !mounted) return;
      final saved = await widget.saveDateOfBirth(date);
      if (!saved && mounted) showSaveError(context);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = clock;
    final dob = DateTime.tryParse(widget.dob ?? '');
    if (current == null || clockError) {
      return ScreenList([
        if (clockError) ...[
          const Panel(child: Caption('Could not read the device clock.')),
          OutlinedButton(onPressed: refresh, child: const Text('Retry')),
        ] else
          const Center(child: CircularProgressIndicator()),
      ]);
    }
    final today = current.today;
    return ScreenList([
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Caption('Make the remaining time yours.'),
      ),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Caption('YOUR LIFE SO FAR'),
            const SizedBox(height: 8),
            if (dob != null)
              LifeYears(completedYears(dob, today), today: today)
            else if (widget.preferencesAvailable) ...[
              const Caption('See how many years you’ve completed.'),
              const SizedBox(height: 4),
              TextButton(
                onPressed: saving ? null : () => setDateOfBirth(today),
                child: const Text('Set date of birth'),
              ),
            ] else
              const Caption('Date of birth settings unavailable'),
          ],
        ),
      ),
      DailyCountdown(clock: current, active: active),
      MonthCard(span: CalendarSpan.month(today)),
      YearCard(span: CalendarSpan.year(today)),
    ]);
  }
}
