import 'dart:async';

import 'package:flutter/material.dart';

import '../core/native_bridge.dart';
import '../core/usage.dart';
import '../features/app_time/manage_apps.dart';
import '../features/home/home_cards.dart' show MascotFeedback;
import '../features/home/home_screen.dart';
import '../features/insights_screen.dart';
import '../features/settings.dart';
import '../features/setup/accessibility_disclosure.dart';
import '../features/setup/onboarding.dart';
import '../features/time/time_screen.dart';
import '../features/usage_screens.dart';
import '../features/usage_widgets.dart';
import 'mascot_accent.dart';
import 'motion.dart';
import 'navigation_dock.dart';
import 'theme.dart';

class StoppdoomApp extends StatefulWidget {
  const StoppdoomApp({super.key, this.now = DateTime.now, this.palettes});
  final DateTime Function() now;
  final MascotPalettes? palettes;

  @override
  State<StoppdoomApp> createState() => _StoppdoomAppState();
}

class _StoppdoomAppState extends State<StoppdoomApp>
    with WidgetsBindingObserver {
  late final _UsageState usage = _UsageState(widget.now);
  StreamSubscription<int>? revisions;
  StreamSubscription<void>? clockChanges;
  Timer? clock;
  TrackingStatus trackingStatus = TrackingStatus.checking;
  int _statusRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    resume();
  }

  void resume() {
    revisions ??= usage.bridge.historyRevisions.listen(
      (_) {
        usage.invalidateSnapshots();
        unawaited(usage.refresh());
      },
      onError: (Object _) {
        usage.invalidateSnapshots();
        unawaited(usage.refresh());
      },
    );
    clockChanges ??= usage.bridge.clockChanges.listen(
      (_) => resume(),
      onError: (Object _) {},
    );
    usage.invalidateSnapshots();
    unawaited(usage.refresh());
    unawaited(refreshTrackingStatus());
    final now = widget.now();
    clock?.cancel();
    clock = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      tick,
    );
  }

  Future<void> refreshTrackingStatus() async {
    final request = ++_statusRequest;
    var next = TrackingStatus.unavailable;
    try {
      final active = await usage.bridge.trackingReady();
      next = active ? TrackingStatus.active : TrackingStatus.inactive;
    } on Exception {
      // Keep the unavailable state when the readiness bridge fails.
    }
    if (mounted && request == _statusRequest && trackingStatus != next) {
      setState(() => trackingStatus = next);
    }
  }

  void tick() {
    final now = widget.now();
    final dayChanged = civil(now) != usage.today;
    if (dayChanged) usage.invalidateSnapshots();
    if (dayChanged || usage.tab == 1) unawaited(usage.refresh());
    if (usage.tab == 0) unawaited(refreshTrackingStatus());
    clock = Timer(const Duration(minutes: 1), tick);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resume();
    } else if (state == AppLifecycleState.paused) {
      clock?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    revisions?.cancel();
    clockChanges?.cancel();
    clock?.cancel();
    usage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: usage,
    builder: (_, _) {
      final today = civil(widget.now());
      final mood = MascotFeedback.forDay(
        usage.today == today && !usage.error ? usage.daily : null,
        active: trackingStatus == TrackingStatus.active,
      );
      ThemeData theme(Brightness brightness) => AppTheme.build(
        brightness,
        accent: widget.palettes?.forState(mood?.asset, brightness),
      );
      final reduceMotion =
          WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
      return MaterialApp(
        title: 'Stoppdoom',
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeAnimationDuration: reduceMotion ? Duration.zero : AppMotion.standard,
        themeAnimationCurve: Curves.easeInOutCubic,
        themeMode: ThemeMode.values.byName(usage.daily?.theme ?? 'system'),
        home: SetupGate(
          child: _Shell(
            usage,
            trackingStatus,
            uiRevision: usage.uiRevision,
            refreshTrackingStatus: refreshTrackingStatus,
          ),
        ),
      );
    },
  );
}

class _UsageState extends ChangeNotifier {
  _UsageState(this.now);
  final DateTime Function() now;
  final bridge = const NativeBridge();
  int tab = 0;
  Period period = Period.week;
  DateTime? today;
  Usage? daily, weekly, insights, previous;
  PeriodWindow? insightWindow;
  bool error = false;
  int uiRevision = 0;
  int _refreshId = 0;
  bool _dailyStale = true, _homeStale = true, _insightsStale = true;
  DateTime? _insightsFetchedAt;

  Future<Usage> read(
    DateTime start,
    DateTime end, {
    String? before,
    bool home = false,
  }) async => Usage(
    await bridge.historySnapshot(
      dateKey(start),
      dateKey(end),
      before: before,
      home: home,
    ),
  );

  void invalidateSnapshots() {
    _dailyStale = true;
    _homeStale = true;
    _insightsStale = true;
  }

  bool _insightsExpired(DateTime timestamp) {
    final fetched = _insightsFetchedAt;
    return fetched == null ||
        timestamp.isBefore(fetched) ||
        timestamp.difference(fetched) >= const Duration(minutes: 1);
  }

  Future<void> refresh({bool force = true, bool includeActivePage = true}) async {
    final timestamp = now();
    final date = civil(timestamp);
    final selected = period;
    final selectedTab = tab;
    final window = selected.window(timestamp);
    final loadDaily = force || _dailyStale || daily == null;
    final loadHome = includeActivePage &&
        selectedTab == 0 &&
        (force || _homeStale || weekly == null);
    final loadInsights = includeActivePage &&
        selectedTab == 1 &&
        (force || _insightsStale || insights == null || _insightsExpired(timestamp));
    if (!loadDaily && !loadHome && !loadInsights) return;
    final request = ++_refreshId;
    try {
      final requests = <Future<Usage>>[
        if (loadDaily) read(date, date),
        if (loadHome) read(civil(date, -6), date, home: true),
        if (loadInsights) ...[
          read(window.start, window.today),
          read(window.previous, window.previousEnd, before: window.before),
        ],
      ];
      final data = await Future.wait(requests);
      if (request != _refreshId) return;
      var index = 0;
      if (loadDaily) {
        today = date;
        daily = data[index++];
        _dailyStale = false;
      }
      if (loadHome) {
        weekly = data[index++];
        _homeStale = false;
      }
      if (loadInsights) {
        insights = data[index++];
        previous = data[index++];
        insightWindow = window;
        _insightsStale = false;
        _insightsFetchedAt = timestamp;
      }
      error = false;
    } catch (_) {
      if (request != _refreshId) return;
      error = true;
    }
    uiRevision++;
    notifyListeners();
  }

  void selectTab(int index) {
    if (index == tab) return;
    tab = index;
    unawaited(refresh(force: false));
  }

  void selectPeriod(Period value) {
    if (value == period) return;
    _refreshId++;
    period = value;
    insights = null;
    previous = null;
    _insightsStale = true;
    if (tab == 1) unawaited(refresh(force: false));
  }

  Future<bool> save({
    Feed? feed,
    int? budget,
    bool? enabled,
    String? theme,
    bool? island,
    EnforcementMode? mode,
    ScrollPauseSettings? scrollPause,
  }) async {
    try {
      if (island != null) {
        await bridge.setIslandEnabled(island);
      } else if (feed != null && scrollPause != null) {
        await bridge.setScrollPause(
          feed.key,
          scrollPause.entry,
          scrollPause.every,
        );
      } else if (mode != null) {
        await bridge.setEnforcementMode(mode.name);
      } else {
        await bridge.configure(
          platform: feed?.key,
          budget: budget,
          enabled: enabled,
          theme: theme,
        );
      }
      invalidateSnapshots();
      await refresh();
      return !error;
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveDateOfBirth(DateTime? date) async {
    try {
      await bridge.setDateOfBirth(date == null ? null : dateKey(date));
      _dailyStale = true;
      await refresh(force: false, includeActivePage: false);
      return !error;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _refreshId++;
    super.dispose();
  }
}

class _Shell extends StatefulWidget {
  const _Shell(
    this.usage,
    this.trackingStatus, {
    required this.uiRevision,
    required this.refreshTrackingStatus,
  });

  final TrackingStatus trackingStatus;
  final Future<void> Function() refreshTrackingStatus;
  final _UsageState usage;
  final int uiRevision;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  static const _titles = ['Home', 'Insights', 'Limits', 'Time'];
  final List<Widget?> _pages = List<Widget?>.filled(4, null);
  int _activeTab = 0;
  int? _outgoingTab;
  bool _animateHomeTransition = false;

  _UsageState get usage => widget.usage;

  @override
  void initState() {
    super.initState();
    _pages[0] = _buildPage(0);
  }

  @override
  void didUpdateWidget(covariant _Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uiRevision != widget.uiRevision ||
        oldWidget.trackingStatus != widget.trackingStatus) {
      _pages[_activeTab] = _buildPage(_activeTab);
    }
  }

  void _selectTab(int index) {
    if (index == _activeTab) return;
    usage.selectTab(index);
    setState(() {
      final previous = _activeTab;
      _animateHomeTransition = previous == 0 || index == 0;
      _outgoingTab = _animateHomeTransition ? previous : null;
      _activeTab = index;
      _pages[index] = _buildPage(index);
      if (previous == 3) _pages[previous] = _buildPage(previous);
    });
  }

  void _selectPeriod(Period period) {
    usage.selectPeriod(period);
    setState(() => _pages[1] = _buildPage(1));
  }

  void _finishHomeTransition(int index) {
    if (_outgoingTab == index && index != _activeTab) {
      setState(() => _outgoingTab = null);
    }
  }

  Future<void> _enableAccessibility() async {
    try {
      await openTrackingAccessibility(context, usage.bridge, enabling: true);
    } catch (_) {
      if (mounted) showSaveError(context);
    }
  }

  Future<void> _openSettings({SettingsSection? section}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (routeContext) {
          if (section == null) {
            return SettingsHome(
              openSection: (value) => _openSettings(section: value),
            );
          }
          return ListenableBuilder(
            listenable: usage,
            builder: (_, _) => SettingsScreen(
              section: section,
              bridge: usage.bridge,
              configuration: usage.daily,
              openManageApps: () =>
                  _openManageApps(includeScrollTracking: true),
              saveIsland: (enabled) => usage.save(island: enabled),
              saveTheme: (theme) => usage.save(theme: theme),
              saveDateOfBirth: usage.saveDateOfBirth,
            ),
          );
        },
      ),
    );
    if (mounted && section == SettingsSection.tracking) {
      await widget.refreshTrackingStatus();
    }
  }

  Future<void> _openManageApps({bool includeScrollTracking = false}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: usage,
          builder: (_, _) => ManageAppsScreen(
            scrollUsage: includeScrollTracking ? usage.daily : null,
            saveFeed: (feed, enabled) =>
                usage.save(feed: feed, enabled: enabled),
          ),
        ),
      ),
    );
  }

  Widget _buildPage(int index) {
    final today = civil(usage.now());
    final daily = usage.daily;
    final weekly = usage.weekly;
    return switch (index) {
      0 => HomeDashboard(
        today: today,
        daily: !usage.error && usage.today == today ? daily : null,
        weekly: !usage.error && usage.today == today ? weekly : null,
        trackingStatus: usage.error
            ? TrackingStatus.unavailable
            : widget.trackingStatus,
        openSettings: _openSettings,
        openTrackingSettings: () =>
            _openSettings(section: SettingsSection.tracking),
        enableTracking: (accessibilityActive) {
          if (accessibilityActive) {
            _openManageApps(includeScrollTracking: true);
          } else {
            unawaited(_enableAccessibility());
          }
        },
        retry: usage.error ? usage.refresh : null,
      ),
      1 => InsightsDashboard(
        period: usage.period,
        onPeriod: _selectPeriod,
        window: usage.insightWindow ?? usage.period.window(usage.now()),
        currentHour: usage.now().hour,
        usage: usage.insights,
        previous: usage.previous,
        error: usage.error,
      ),
      3 => TimeScreen(
        bridge: usage.bridge,
        dob: daily?.dob,
        preferencesAvailable: daily != null && !usage.error,
        saveDateOfBirth: usage.saveDateOfBirth,
        visible: index == _activeTab,
      ),
      _ when usage.error => ScreenList([
        const Panel(child: Caption('Usage history unavailable')),
        OutlinedButton(onPressed: usage.refresh, child: const Text('Retry')),
      ]),
      2 when daily != null => LimitsScreen(
        daily,
        (feed, limit) async {
          final saved = await usage.save(feed: feed, budget: limit);
          if (!saved && context.mounted) showSaveError(context);
          return saved;
        },
        saveMode: (mode) async {
          final saved = await usage.save(mode: mode);
          if (!saved && context.mounted) showSaveError(context);
        },
        saveScrollPause: (feed, settings) async {
          final saved = await usage.save(feed: feed, scrollPause: settings);
          if (!saved && context.mounted) showSaveError(context);
        },
        openManageApps: _openManageApps,
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  @override
  Widget build(BuildContext context) {
    final duration = _animateHomeTransition
        ? AppMotion.duration(context, AppMotion.page)
        : Duration.zero;
    return Scaffold(
      appBar: _activeTab == 0
          ? null
          : AppBar(title: Text(_titles[_activeTab])),
      body: Stack(
        fit: StackFit.expand,
        children: [
          for (var index = 0; index < _pages.length; index++)
            Positioned.fill(
              child: Offstage(
                offstage: index != _activeTab && index != _outgoingTab,
                child: ExcludeSemantics(
                  excluding: index != _activeTab,
                  child: IgnorePointer(
                    ignoring: index != _activeTab,
                    child: AnimatedOpacity(
                      opacity: index == _activeTab ? 1 : 0,
                      duration: duration,
                      curve: Curves.easeInOutCubicEmphasized,
                      onEnd: () => _finishHomeTransition(index),
                      child: TickerMode(
                        enabled: index == _activeTab,
                        child: RepaintBoundary(
                          child: _pages[index] ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationDock(
        selected: _activeTab,
        onSelect: _selectTab,
      ),
    );
  }
}
