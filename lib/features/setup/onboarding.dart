import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_time_bridge.dart';
import '../../core/native_bridge.dart';
import '../../core/setup_bridge.dart';
import '../../core/usage.dart';
import '../app_time/app_time_widgets.dart';
import '../limit_sheets.dart';
import '../usage_widgets.dart';
import 'accessibility_disclosure.dart';
import 'onboarding_mascot.dart';

class SetupGate extends StatefulWidget {
  const SetupGate({required this.child, super.key});

  final Widget child;

  @override
  State<SetupGate> createState() => _SetupGateState();
}

class _SetupGateState extends State<SetupGate> {
  late Future<bool> _completed = _readCompletion();
  bool _finished = false;

  Future<bool> _readCompletion() async {
    try {
      return (await const SetupBridge().status()).onboarded;
    } on MissingPluginException {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return widget.child;
    return FutureBuilder(
      future: _completed,
      builder: (context, snapshot) {
        if (snapshot.data == true) return widget.child;
        if (snapshot.data == false) {
          return OnboardingScreen(
            onComplete: () => setState(() => _finished = true),
          );
        }
        return Scaffold(
          body: Center(
            child: snapshot.hasError
                ? TextButton(
                    onPressed: () =>
                        setState(() => _completed = _readCompletion()),
                    child: const Text('Could not load setup. Retry'),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({required this.onComplete, super.key});

  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  static const _bridge = SetupBridge();
  static const _tracking = NativeBridge();
  static const _appTime = AppTimeBridge();
  static const _labels = ['Welcome', 'Permissions', 'Personalize', 'Ready'];

  SetupStatus? _status;
  var _feeds = <Feed, Budget>{};
  Map<Feed, Budget> _initialFeeds = const {};
  var _step = 0;
  var _request = 0;
  var _forward = true;
  var _busy = false;
  var _completed = false;
  var _statusError = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final status = await _bridge.status();
      if (!mounted || request != _request) return;
      setState(() {
        if (_status == null) {
          _initialFeeds = status.feeds;
          _feeds = Map.of(status.feeds);
        }
        _status = status;
        _statusError = false;
      });
    } catch (_) {
      if (mounted && request == _request) setState(() => _statusError = true);
    }
  }

  Future<void> _run(Future<void> Function() work, String error) async {
    if (_busy || _completed) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => _errorMessage = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _goTo(int step) {
    setState(() {
      _forward = step > _step;
      _step = step;
      _errorMessage = null;
    });
    if (step == 1 || step == 3) _refresh();
  }

  Future<void> _next() async {
    if (_step < 3) {
      _goTo(_step + 1);
      return;
    }
    await _run(() async {
      final current = await _bridge.status();
      for (final MapEntry(key: feed, value: draft) in _feeds.entries) {
        final previous = current.feeds[feed];
        if (previous == null || draft == _initialFeeds[feed]) continue;
        if (previous.limit != draft.limit ||
            previous.enabled != draft.enabled) {
          await _tracking.configure(
            platform: feed.key,
            budget: draft.limit,
            enabled: draft.enabled,
          );
        }
      }
      await _bridge.complete();
      if (mounted) {
        // Enable the route to pop before returning to Settings.
        setState(() => _completed = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onComplete();
        });
      }
    }, 'Could not save setup. Please try again.');
    if (mounted && !_completed) await _refresh();
  }

  Future<void> _editFeedBudget(Feed feed, Budget draft) async {
    final value = await showScrollBudgetSheet(context, feed, draft.limit);
    if (mounted && value != null) {
      setState(
        () => _feeds[feed] = (
          enabled: draft.enabled,
          limit: value,
          pause: draft.pause,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final palette = Theme.of(context).colorScheme;
    final viewport = MediaQuery.sizeOf(context);
    final compact =
        viewport.height < 740 ||
        viewport.width < 350 ||
        MediaQuery.textScalerOf(context).scale(16) > 20;
    final actionLabel = _busy
        ? 'Working…'
        : switch (_step) {
            0 => 'Get started',
            3 => 'Start using Stoppdoom',
            _ => 'Continue',
          };
    return PopScope(
      canPop: _completed || (_step == 0 && !_busy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0 && !_busy) _goTo(_step - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                child: Column(
                  children: [
                    SizedBox(
                      height: compact ? 48 : 52,
                      child: Row(
                        children: [
                          if (_step > 0 || Navigator.canPop(context))
                            IconButton(
                              tooltip: 'Back',
                              onPressed: _busy
                                  ? null
                                  : () {
                                      if (_step > 0) {
                                        _goTo(_step - 1);
                                      } else {
                                        Navigator.pop(context);
                                      }
                                    },
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          const Spacer(),
                          Semantics(
                            label:
                                'Step ${_step + 1} of ${_labels.length}, ${_labels[_step]}',
                            child: ExcludeSemantics(
                              child: Row(
                                children: [
                                  for (
                                    var index = 0;
                                    index < _labels.length;
                                    index++
                                  )
                                    AnimatedContainer(
                                      duration: motion,
                                      width: _step == index ? 22 : 7,
                                      height: 7,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _step == index
                                            ? palette.primary
                                            : palette.outlineVariant,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: motion,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position:
                                Tween(
                                  begin: Offset(_forward ? .055 : -.055, 0),
                                  end: Offset.zero,
                                ).animate(
                                  CurvedAnimation(
                                    parent: animation,
                                    curve: Curves.easeOut,
                                  ),
                                ),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (active, previous) => Stack(
                          fit: StackFit.expand,
                          children: [
                            for (final child in previous)
                              IgnorePointer(
                                child: ExcludeSemantics(child: child),
                              ),
                            ?active,
                          ],
                        ),
                        child: ListView(
                          key: ValueKey(_step),
                          padding: EdgeInsets.only(
                            top: compact ? 4 : 10,
                            bottom: compact ? 8 : 20,
                          ),
                          children: switch (_step) {
                            0 => _welcome(compact),
                            1 => _permissions(compact),
                            2 => _personalize(compact),
                            _ => _ready(compact),
                          },
                        ),
                      ),
                    ),
                    if (_errorMessage case final message?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(message, textAlign: TextAlign.center),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 56),
                          backgroundColor: palette.primary,
                          foregroundColor: palette.onPrimary,
                        ),
                        onPressed: _busy || (_step == 1 && _status == null)
                            ? null
                            : _next,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                actionLabel,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _welcome(bool compact) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? const Color(0xffb5d88d) : const Color(0xff97bf69);
    final iconBackground = Color.alphaBlend(
      accent.withValues(alpha: dark ? .22 : .24),
      colors.surface,
    );

    return [
      _SproutMarks(accent),
      const SizedBox(height: 6),
      Semantics(
        header: true,
        child: Text(
          'Stoppdoom',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Control the scroll, not the app.',
        textAlign: TextAlign.center,
        style: theme.textTheme.titleMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      Padding(
        padding: EdgeInsets.only(
          top: compact ? 8 : 12,
          bottom: compact ? 14 : 24,
        ),
        child: OnboardingMascot.resting(height: compact ? 144 : 200),
      ),
      Card(
        margin: EdgeInsets.zero,
        color: Color.lerp(colors.surface, colors.surfaceContainer, .62),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
            children: [
              _Detail(
                Icons.bar_chart_rounded,
                'See your scrolling',
                'Understand where your time goes.',
                iconBackground: iconBackground,
              ),
              _Detail(
                Icons.tune_rounded,
                'Set your own limits',
                'Choose budgets for feeds and apps.',
                iconBackground: iconBackground,
              ),
              _Detail(
                Icons.spa_outlined,
                'Pause with intention',
                'Take a mindful break when you need one.',
                iconBackground: iconBackground,
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _permissions(bool compact) {
    final status = _status;
    final colors = Theme.of(context).colorScheme;
    return [
      const _Heading(
        'Permissions',
        'Choose what Stoppdoom can measure.',
        prominent: true,
      ),
      OnboardingMascot.protected(height: compact ? 100 : 150),
      SizedBox(height: compact ? 6 : 14),
      if (_statusError || (status?.accessibility == true && !status!.connected))
        TextButton(
          onPressed: _refresh,
          child: const Text('Check permission status again'),
        ),
      if (status != null) ...[
        _permission(
          icon: Icons.accessibility_new_rounded,
          title: 'Accessibility',
          description:
              'Detects apps and counts Reels and Shorts from visible controls. '
              'Enables Doom Island and pauses.',
          detail: status.connected
              ? 'Connected'
              : status.accessibility
              ? 'Waiting'
              : 'Off',
          active: status.connected,
          action: status.connected
              ? 'Manage Accessibility'
              : 'Enable Accessibility',
          open: () => openTrackingAccessibility(
            context,
            _tracking,
            enabling: !status.connected,
          ),
        ),
        if (status.appTimeSupported)
          _permission(
            icon: Icons.bar_chart_rounded,
            title: 'Usage Access',
            description: 'Tracks time in selected apps (optional).',
            detail: status.usageAccess ? 'Allowed' : 'Off',
            active: status.usageAccess,
            action: status.usageAccess
                ? 'Manage Usage Access'
                : 'Open Usage Access',
            open: _appTime.openUsageAccess,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _Detail(
            Icons.lock_outline_rounded,
            'Private, on your device',
            'Counts, time and settings stay here. Stoppdoom does not save '
                'messages, screenshots or videos.',
            iconBackground: colors.surfaceContainer,
            compact: true,
          ),
        ),
        if (!status.connected ||
            (status.appTimeSupported && !status.usageAccess))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Caption(
              'You can continue and grant access later in Settings.',
            ),
          ),
      ],
    ];
  }

  String _accessibilityLabel(SetupStatus status) {
    if (status.connected) return 'Connected';
    if (status.accessibility) {
      return 'Enabled in Android · waiting for the service';
    }
    return 'Off · feed tracking and overlays are paused';
  }

  Widget _permission({
    required IconData icon,
    required String title,
    required String description,
    required String detail,
    required bool active,
    required String action,
    required Future<void> Function() open,
  }) {
    final colors = Theme.of(context).colorScheme;
    final green = colors.brightness == Brightness.dark
        ? const Color(0xffb5d88d)
        : const Color(0xff97bf69);
    final iconBackground = Color.alphaBlend(
      green.withValues(alpha: .23),
      colors.surface,
    );
    final granted = active && !_statusError;
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: granted ? iconBackground : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              granted ? Icons.check_circle : Icons.info_outline,
              color: granted
                  ? colors.brightness == Brightness.dark
                        ? green
                        : const Color(0xff43783a)
                  : colors.onSurfaceVariant,
              size: 14,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _statusError ? 'Unavailable' : detail,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Color.lerp(colors.surface, colors.surfaceContainer, .62),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Detail(
              icon,
              title,
              description,
              iconBackground: iconBackground,
              compact: true,
              badge: badge,
            ),
            const SizedBox(height: 4),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(open, 'Could not open Android settings.'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(action, textAlign: TextAlign.center)),
                  const SizedBox(width: 8),
                  const Icon(Icons.open_in_new_rounded, size: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _personalize(bool compact) {
    return [
      OnboardingMascot.curious(height: compact ? 104 : 144),
      const SizedBox(height: 8),
      const _Heading(
        'Make it yours.',
        'Which feeds would you like to manage?',
        prominent: true,
      ),
      SizedBox(height: compact ? 10 : 22),
      if (_feeds.isEmpty)
        const Panel(
          child: Caption('No supported short-form apps are installed.'),
        ),
      for (final feed in Feed.values)
        if (_feeds[feed] case final draft?) _feedSetupCard(feed, draft),
      _setupNote(
        compact: compact,
        title: 'Customize anytime',
        message:
            'Start small. You can customize your limits and Pause Points anytime.',
        details:
            'Open Limits to change your daily scroll budgets, Pause Points or app time settings.',
      ),
    ];
  }

  Widget _feedSetupCard(Feed feed, Budget draft) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: ValueKey(feed),
      margin: const EdgeInsets.only(bottom: 14),
      color: Color.lerp(colors.surface, colors.surfaceContainer, .62),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: AppTimeIcon(
                    feed == Feed.reels
                        ? 'com.instagram.android'
                        : 'com.google.android.youtube',
                    size: 32,
                    fallback: feed == Feed.reels
                        ? Icons.camera_alt_outlined
                        : Icons.play_arrow_rounded,
                  ),
                ),
              ),
              title: Text(
                '${feed.app} ${feed.label}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              value: draft.enabled,
              onChanged: (enabled) => setState(
                () => _feeds[feed] = (
                  enabled: enabled,
                  limit: draft.limit,
                  pause: draft.pause,
                ),
              ),
            ),
            if (draft.enabled) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 22,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        const Flexible(child: Text('Daily scroll budget')),
                      ],
                    ),
                    OutlinedButton(
                      onPressed: () => _editFeedBudget(feed, draft),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: Text('${draft.limit} / day')),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _ready(bool compact) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final accent = dark ? const Color(0xffb5d88d) : const Color(0xff97bf69);
    final iconBackground = Color.alphaBlend(
      accent.withValues(alpha: .24),
      colors.surface,
    );
    final status = _status;
    final availableStatus = _statusError ? null : status;
    final accessible = availableStatus?.connected == true;
    final usageAllowed = availableStatus?.usageAccess == true;
    final savedFeeds = availableStatus?.feeds;
    final selectedFeeds = {
      for (final MapEntry(key: feed, value: saved)
          in (savedFeeds ?? _feeds).entries)
        feed: _feeds[feed] != null && _feeds[feed] != _initialFeeds[feed]
            ? _feeds[feed]!
            : saved,
    };
    final feeds = selectedFeeds.values.where((feed) => feed.enabled).length;
    final feedCount = '$feeds ${feeds == 1 ? 'feed' : 'feeds'} selected';
    final pending =
        savedFeeds != null &&
        selectedFeeds.entries.any(
          (entry) =>
              entry.value.enabled != savedFeeds[entry.key]?.enabled ||
              entry.value.limit != savedFeeds[entry.key]?.limit,
        );
    final savedLabel = savedFeeds == null
        ? 'Saved status unavailable'
        : pending
        ? 'Saves on finish'
        : 'Limits saved';

    Widget statusIcon(bool ready) => ExcludeSemantics(
      child: CircleAvatar(
        radius: 14,
        backgroundColor: ready ? iconBackground : colors.surfaceContainer,
        foregroundColor: ready
            ? (dark ? accent : const Color(0xff43783a))
            : colors.onSurfaceVariant,
        child: Icon(
          ready ? Icons.check_rounded : Icons.remove_rounded,
          size: 18,
        ),
      ),
    );

    return [
      _SproutMarks(accent),
      const SizedBox(height: 8),
      const _Heading(
        'You’re all set!',
        'Make your next scroll a choice.',
        prominent: true,
      ),
      Padding(
        padding: EdgeInsets.only(
          top: compact ? 6 : 12,
          bottom: compact ? 12 : 20,
        ),
        child: OnboardingMascot.happy(height: compact ? 142 : 196),
      ),
      Card(
        margin: EdgeInsets.zero,
        color: Color.lerp(colors.surface, colors.surfaceContainer, .52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              _Detail(
                Icons.accessibility_new_rounded,
                'Accessibility',
                availableStatus == null
                    ? 'Status unavailable'
                    : _accessibilityLabel(availableStatus),
                iconBackground: iconBackground,
                compact: true,
                trailing: statusIcon(accessible),
              ),
              if (status?.appTimeSupported == true)
                _Detail(
                  Icons.bar_chart_rounded,
                  'Usage Access',
                  availableStatus == null
                      ? 'Status unavailable'
                      : usageAllowed
                      ? 'Enabled'
                      : 'Off · app time tracking is paused',
                  iconBackground: iconBackground,
                  compact: true,
                  trailing: statusIcon(usageAllowed),
                ),
              _Detail(
                Icons.tune_rounded,
                'Your setup',
                '$feedCount · $savedLabel',
                iconBackground: iconBackground,
                compact: true,
                trailing: statusIcon(savedFeeds != null && !pending),
              ),
            ],
          ),
        ),
      ),
      _setupNote(
        compact: compact,
        title: 'Change your setup later',
        message: 'You can change these anytime from Settings.',
        details:
            'Go to Settings to revisit setup or manage permissions. Open Limits to edit feed budgets.',
      ),
    ];
  }

  Widget _setupNote({
    required bool compact,
    required String title,
    required String message,
    required String details,
  }) => Padding(
    padding: EdgeInsets.only(top: compact ? 4 : 14),
    child: Row(
      children: [
        IconButton(
          tooltip: title,
          icon: const Icon(Icons.info_outline_rounded, size: 21),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (context) => SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    Text(details),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: Caption(compact ? title : message)),
      ],
    ),
  );
}

class _SproutMarks extends StatelessWidget {
  const _SproutMarks(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 8,
    children: [
      for (final angle in [-.6, 0.0, .6])
        Transform.rotate(
          angle: angle,
          child: Container(
            width: 4,
            height: angle == 0 ? 16 : 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
    ],
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle, {this.prominent = false});
  final String title, subtitle;
  final bool prominent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: prominent ? 6 : 20),
    child: Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: prominent ? 34 : null,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ],
    ),
  );
}

class _Detail extends StatelessWidget {
  const _Detail(
    this.icon,
    this.title,
    this.description, {
    this.iconBackground,
    this.compact = false,
    this.badge,
    this.trailing,
  });
  final IconData icon;
  final String title, description;
  final Color? iconBackground;
  final bool compact;
  final Widget? badge, trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final heading = Text(
      title,
      style: iconBackground == null
          ? textTheme.titleSmall
          : textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: compact || iconBackground == null ? 6 : 10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (iconBackground case final background?)
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 24),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 21),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge case final status?)
                  LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * .45,
                          ),
                          child: status,
                        ),
                      ],
                    ),
                  )
                else
                  heading,
                if (compact) const SizedBox(height: 3),
                Caption(description),
              ],
            ),
          ),
          if (trailing case final indicator?)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, top: 9),
              child: indicator,
            ),
        ],
      ),
    );
  }
}
