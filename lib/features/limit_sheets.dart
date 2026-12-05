import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/usage.dart';
import 'app_time/app_time_widgets.dart' show appTimeMinutes;

Future<int?> showDailyLimitSheet(BuildContext context, int minutes) =>
    _showLimitSheet(
      context,
      _DurationSheet(
        initial: minutes,
        title: 'Daily limit duration',
        subtitle: 'Set how much time you can use per day.',
      ),
    );

/// A returned zero turns session pauses off. Null means the sheet was dismissed.
Future<int?> showSessionIntervalSheet(BuildContext context, int? minutes) =>
    _showLimitSheet(context, _SessionIntervalSheet(initial: minutes ?? 0));

/// Zero turns scroll pauses off. Null means the sheet was dismissed.
Future<int?> showScrollPauseIntervalSheet(
  BuildContext context,
  Feed feed,
  int? every,
) {
  const presets = [0, 10, 20, 30, 50, 100];
  int? selected = every ?? 0;
  var editingCustom = !presets.contains(selected);
  bool isValid(int? count) =>
      count != null &&
      (editingCustom ? count >= 1 && count <= 1000 : presets.contains(count));
  return _showLimitSheet(
    context,
    StatefulBuilder(
      builder: (context, setState) {
        final count = selected;
        final valid = isValid(count);

        void confirm() {
          final value = selected;
          if (isValid(value)) Navigator.pop(context, value);
        }

        return _LimitSheet(
          title: 'Pause every',
          subtitle: 'Choose how many ${feed.unit} to watch between pauses.',
          action: 'Done',
          onPressed: valid ? confirm : null,
          children: [
            _Choices(
              columns: 3,
              choices: {
                for (final count in presets)
                  count: count == 0 ? 'Off' : '$count ${feed.unit}',
              },
              selected: editingCustom ? null : selected,
              onSelected: (count) {
                FocusScope.of(context).unfocus();
                setState(() {
                  selected = count;
                  editingCustom = false;
                });
              },
            ),
            const SizedBox(height: 12),
            if (editingCustom)
              TextFormField(
                initialValue: count?.toString(),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: InputDecoration(
                  labelText: 'Custom ${feed.unit} count',
                  helperText: valid ? '1 to 1,000' : null,
                  errorText: valid ? null : 'Enter a count from 1 to 1,000.',
                ),
                onChanged: (value) =>
                    setState(() => selected = int.tryParse(value)),
                onFieldSubmitted: (_) => confirm(),
              )
            else
              FilledButton.tonalIcon(
                onPressed: () => setState(() {
                  if (selected == 0) selected = 10;
                  editingCustom = true;
                }),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Custom'),
              ),
          ],
        );
      },
    ),
  );
}

Future<int?> showScrollBudgetSheet(
  BuildContext context,
  Feed feed,
  int budget,
) => _showLimitSheet(context, _ScrollBudgetSheet(feed, budget));

Future<int?> _showLimitSheet(BuildContext context, Widget sheet) =>
    showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => sheet,
    );

class _LimitSheet extends StatelessWidget {
  const _LimitSheet({
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onPressed,
    required this.children,
  });

  final String title, subtitle, action;
  final VoidCallback? onPressed;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              ...children,
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DurationSheet extends StatefulWidget {
  const _DurationSheet({
    required this.initial,
    required this.title,
    required this.subtitle,
  });

  final int initial;
  final String title, subtitle;

  @override
  State<_DurationSheet> createState() => _DurationSheetState();
}

class _DurationSheetState extends State<_DurationSheet> {
  late int hours = widget.initial ~/ 60;
  late int minutes = widget.initial % 60;
  late final hoursWheel = FixedExtentScrollController(initialItem: hours);
  late final minutesWheel = FixedExtentScrollController(initialItem: minutes);

  int get duration => hours * 60 + minutes;

  void select(int value) {
    hoursWheel.jumpToItem(value ~/ 60);
    minutesWheel.jumpToItem(value % 60);
    setState(() {
      hours = value ~/ 60;
      minutes = value % 60;
    });
  }

  @override
  void dispose() {
    hoursWheel.dispose();
    minutesWheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = duration >= 1 && duration <= 1440;
    return _LimitSheet(
      title: widget.title,
      subtitle: widget.subtitle,
      action: 'Apply',
      onPressed: valid ? () => Navigator.pop(context, duration) : null,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _DurationWheel(
                label: 'Hours',
                controller: hoursWheel,
                count: 25,
                onChanged: (value) => setState(() => hours = value),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DurationWheel(
                label: 'Minutes',
                controller: minutesWheel,
                count: 60,
                onChanged: (value) => setState(() => minutes = value),
              ),
            ),
          ],
        ),
        if (!valid)
          const Text(
            'Choose a duration from 1 minute to 24 hours.',
            textAlign: TextAlign.center,
          ),
        const Divider(),
        _Choices(
          columns: 3,
          choices: {
            for (final value in [15, 30, 60]) value: appTimeMinutes(value),
          },
          selected: duration,
          onSelected: select,
          label: 'Quick presets',
        ),
      ],
    );
  }
}

class _DurationWheel extends StatelessWidget {
  const _DurationWheel({
    required this.label,
    required this.controller,
    required this.count,
    required this.onChanged,
  });

  final String label;
  final FixedExtentScrollController controller;
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rowHeight = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(20) + 14,
    );
    return Column(
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            color: theme.colorScheme.surfaceContainer,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: rowHeight * 3,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: rowHeight - 4,
                decoration: ShapeDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  shape: const StadiumBorder(),
                ),
              ),
              ListWheelScrollView.useDelegate(
                controller: controller,
                physics: const FixedExtentScrollPhysics(),
                itemExtent: rowHeight,
                diameterRatio: 2.4,
                onSelectedItemChanged: onChanged,
                childDelegate: ListWheelChildBuilderDelegate(
                  childCount: count,
                  builder: (context, value) => Semantics(
                    label: '$value ${label.toLowerCase()}',
                    button: true,
                    onTap: () => controller.jumpToItem(value),
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => controller.jumpToItem(value),
                      child: Center(
                        child: Text(
                          '$value',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SessionIntervalSheet extends StatefulWidget {
  const _SessionIntervalSheet({required this.initial});

  final int initial;

  @override
  State<_SessionIntervalSheet> createState() => _SessionIntervalSheetState();
}

class _SessionIntervalSheetState extends State<_SessionIntervalSheet> {
  static const presets = [0, 5, 10, 15, 30, 60];
  late int minutes = widget.initial;

  Future<void> editCustom() async {
    final value = await _showLimitSheet(
      context,
      _DurationSheet(
        initial: minutes == 0 ? 10 : minutes,
        title: 'Custom session interval',
        subtitle: 'Choose how long to wait between pauses.',
      ),
    );
    if (mounted && value != null) setState(() => minutes = value);
  }

  @override
  Widget build(BuildContext context) {
    final custom = !presets.contains(minutes);
    final style = FilledButton.styleFrom(minimumSize: const Size(0, 48));
    final label = Text(
      custom ? 'Custom · ${appTimeMinutes(minutes)}' : 'Custom',
    );
    const icon = Icon(Icons.edit_outlined, size: 18);
    return _LimitSheet(
      title: 'Session pause interval',
      subtitle: 'Show a pause after continuous usage.',
      action: 'Done',
      onPressed: () => Navigator.pop(context, minutes),
      children: [
        _Choices(
          columns: 2,
          choices: {
            for (final value in presets)
              value: value == 0 ? 'Off' : appTimeMinutes(value),
          },
          selected: minutes,
          onSelected: (value) => setState(() => minutes = value),
        ),
        const SizedBox(height: 8),
        if (custom)
          FilledButton.icon(
            onPressed: editCustom,
            style: style,
            icon: icon,
            label: label,
          )
        else
          FilledButton.tonalIcon(
            onPressed: editCustom,
            style: style,
            icon: icon,
            label: label,
          ),
      ],
    );
  }
}

class _ScrollBudgetSheet extends StatefulWidget {
  const _ScrollBudgetSheet(this.feed, this.initial);

  final Feed feed;
  final int initial;

  @override
  State<_ScrollBudgetSheet> createState() => _ScrollBudgetSheetState();
}

class _ScrollBudgetSheetState extends State<_ScrollBudgetSheet> {
  static const maxBudget = 2147483647;
  late final input = TextEditingController(text: '${widget.initial}');
  late int sliderMax = math.max(250, widget.initial);

  int? get budget {
    final value = int.tryParse(input.text);
    return value != null && value >= 1 && value <= maxBudget ? value : null;
  }

  void updateSlider() {
    setState(() => sliderMax = math.max(sliderMax, budget ?? 1));
  }

  void select(int value) {
    final text = '$value';
    input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    updateSlider();
  }

  void save() {
    if (budget case final value?) Navigator.pop(context, value);
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = budget;
    final unit = widget.feed.unit;
    return _LimitSheet(
      title: '${widget.feed.app} daily budget',
      subtitle: 'Set your daily $unit limit.',
      action: 'Save',
      onPressed: value == null ? null : save,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Decrease budget by one',
              onPressed: value != null && value > 1
                  ? () => select(value - 1)
                  : null,
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Semantics(
                label: 'Exact daily $unit budget',
                child: TextField(
                  controller: input,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: const InputDecoration(
                    hintText: '0',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                    prefixIcon: SizedBox(width: 22),
                    prefixIconConstraints: BoxConstraints(),
                    suffixIcon: Tooltip(
                      message: 'Edit exact budget',
                      child: Icon(Icons.edit_outlined, size: 16),
                    ),
                    suffixIconConstraints: BoxConstraints(minWidth: 22),
                  ),
                  onChanged: (_) => updateSlider(),
                  onSubmitted: (_) => save(),
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Increase budget by one',
              onPressed: value != null && value < maxBudget
                  ? () => select(value + 1)
                  : null,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        Text(
          '${unit[0].toUpperCase()}${unit.substring(1)} per day',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelLarge,
        ),
        if (value == null)
          const Text(
            'Enter a whole number from 1 to 2,147,483,647.',
            textAlign: TextAlign.center,
          ),
        Slider(
          min: 1,
          max: sliderMax.toDouble(),
          divisions: math.min(sliderMax - 1, 249),
          value: (value ?? 1).toDouble(),
          label: '${value ?? 1}',
          semanticFormatterCallback: (value) =>
              '${value.round()} $unit per day',
          onChanged: (value) => select(value.round()),
        ),
        const SizedBox(height: 8),
        _Choices(
          columns: 4,
          choices: {
            for (final preset in [25, 50, 100, 200]) preset: '$preset',
          },
          selected: value,
          onSelected: select,
          label: 'Quick presets',
        ),
      ],
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.columns,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.label,
  });

  final int columns;
  final Map<int, String> choices;
  final int? selected;
  final ValueChanged<int> onSelected;
  final String? label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (label case final label?) ...[
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
      ],
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = 8.0;
          final target = MediaQuery.textScalerOf(context).scale(52);
          final count = ((constraints.maxWidth + gap) / (target + gap))
              .floor()
              .clamp(1, columns);
          final width = (constraints.maxWidth - (count - 1) * gap) / count;
          final style = FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            minimumSize: const Size(0, 48),
          );
          final colors = Theme.of(context).colorScheme;
          final selectedStyle = style.copyWith(
            backgroundColor: WidgetStatePropertyAll(colors.secondary),
            foregroundColor: WidgetStatePropertyAll(colors.onSecondary),
          );
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final choice in choices.entries)
                SizedBox(
                  width: width,
                  child: Semantics(
                    selected: selected == choice.key,
                    child: selected == choice.key
                        ? FilledButton(
                            style: selectedStyle,
                            onPressed: () => onSelected(choice.key),
                            child: Text(
                              choice.value,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : FilledButton.tonal(
                            style: style,
                            onPressed: () => onSelected(choice.key),
                            child: Text(
                              choice.value,
                              textAlign: TextAlign.center,
                            ),
                          ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}
