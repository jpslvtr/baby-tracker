import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

enum ButtonTone {
  plain,
  selected,

  outlined,

  /// The one main action on a screen.
  primary,
  disabled;

  ({Color fill, Color border, Color text}) _colorsIn(Palette colors) =>
      switch (this) {
        plain => (
          fill: colors.field,
          border: colors.field,
          text: colors.foreground,
        ),
        selected => (
          fill: colors.field,
          border: colors.foreground,
          text: colors.foreground,
        ),
        outlined => (
          fill: colors.card,
          border: colors.border,
          text: colors.foreground,
        ),
        primary => (
          fill: colors.foreground,
          border: colors.foreground,
          text: colors.card,
        ),
        disabled => (
          fill: colors.field,
          border: colors.field,
          text: colors.disabledText,
        ),
      };
}

class AppButton extends StatefulWidget {
  const AppButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.tone = ButtonTone.plain,
    this.leading,
    this.fontSize = 15,
    this.height = controlHeight,
  }) : icon = null;

  /// [label] is read aloud but not shown.
  const AppButton.icon(
    this.label, {
    super.key,
    required IconData this.icon,
    required this.onPressed,
  }) : tone = ButtonTone.plain,
       leading = null,
       fontSize = 15,
       height = controlHeight;

  final String label;
  final IconData? icon;

  /// Shown before the label, in its own colors.
  final Widget? leading;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final double fontSize;

  /// Grows if large text needs more.
  final double height;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  void _setPressed(bool pressed) => setState(() => _pressed = pressed);

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final colors = context.colors;
    final tone = (enabled ? widget.tone : ButtonTone.disabled)._colorsIn(
      colors,
    );
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.tone == ButtonTone.selected,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        child: Container(
          alignment: Alignment.center,
          constraints: BoxConstraints(minHeight: widget.height),
          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
          decoration: BoxDecoration(
            color: _pressed
                ? Color.lerp(tone.fill, tone.text, 0.25)
                : tone.fill,
            border: Border.all(color: tone.border),
            borderRadius: corners,
          ),
          child: widget.icon != null
              ? Icon(widget.icon, size: 18, color: tone.text)
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 10,
                  children: [
                    ?widget.leading,
                    Flexible(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: widget.fontSize,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: tone.text,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// A small uppercase heading. Screen readers get the text as written.
class MicroLabel extends StatelessWidget {
  const MicroLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    semanticsLabel: text,
    style: TextStyle(
      fontSize: 11,
      height: 1.5,
      letterSpacing: 0.5,
      color: color ?? context.colors.faintText,
    ),
  );
}

/// A name on the left and its value on the right.
class StatRow extends StatelessWidget {
  const StatRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: 16,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            height: 1.55,
            color: context.colors.mutedText,
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12,
              height: 1.55,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

/// A control with its label above it.
class LabeledField extends StatelessWidget {
  const LabeledField(this.label, {super.key, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: MicroLabel(label)),
        const SizedBox(height: 5),
        Semantics(label: label, child: child),
      ],
    ),
  );
}

/// A field that offers a short list of choices.
class Select<T> extends StatelessWidget {
  const Select({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final void Function(T value) onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: () => pickOption(context, value, options, onChanged),
      borderRadius: corners,
      child: Container(
        constraints: const BoxConstraints(minHeight: controlHeight),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: context.colors.fieldBox,
        child: Row(
          children: [
            Expanded(
              child: Text(
                options[value] ?? '',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15),
              ),
            ),
            const _PickerIcon(),
          ],
        ),
      ),
    ),
  );
}

class _PickerIcon extends StatelessWidget {
  const _PickerIcon();

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.unfold_more, size: 18, color: context.colors.faintText);
}

const quickSheet = AnimationStyle(
  duration: Duration(milliseconds: 220),
  reverseDuration: Duration(milliseconds: 160),
);

const optionHeight = 46.0;

/// One line of a list to pick from.
class OptionRow extends StatelessWidget {
  const OptionRow(
    this.label, {
    super.key,
    required this.isPicked,
    required this.onTap,
    this.onDelete,
  });

  final String label;
  final bool isPicked;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isPicked,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isPicked ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (isPicked) const Icon(Icons.check, size: 20),
            if (onDelete != null)
              IconButton(
                tooltip: 'Delete $label',
                icon: Icon(
                  Icons.clear,
                  size: 18,
                  color: context.colors.faintText,
                ),
                onPressed: onDelete,
              ),
          ],
        ),
      ),
    ),
  );
}

/// Slides up a list that takes one tap, never more than half the screen.
Future<void> pickOption<T>(
  BuildContext context,
  T current,
  Map<T, String> options,
  void Function(T value) onPicked,
) async {
  final keys = options.keys.toList();
  final fullHeight = keys.length * optionHeight;
  final height = min(fullHeight, MediaQuery.sizeOf(context).height * 0.4);
  final currentTop = keys.indexOf(current) * optionHeight;
  final scroll = ScrollController(
    initialScrollOffset: (currentTop - (height - optionHeight) / 2).clamp(
      0,
      fullHeight - height,
    ),
  );
  FocusManager.instance.primaryFocus?.unfocus();
  // Wrapped, because null can be one of the choices.
  final picked = await showModalBottomSheet<(T,)>(
    context: context,
    sheetAnimationStyle: quickSheet,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: height,
        child: ListView.builder(
          controller: scroll,
          itemExtent: optionHeight,
          itemCount: keys.length,
          itemBuilder: (_, index) {
            return OptionRow(
              options[keys[index]]!,
              isPicked: keys[index] == current,
              onTap: () => Navigator.pop(sheet, (keys[index],)),
            );
          },
        ),
      ),
    ),
  );
  scroll.dispose();
  if (picked != null && context.mounted) onPicked(picked.$1);
}

/// A few choices side by side.
class Segmented<T extends Object> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final void Function(T value) onChanged;

  @override
  Widget build(BuildContext context) => CupertinoSlidingSegmentedControl<T>(
    groupValue: value,
    backgroundColor: context.colors.field,
    thumbColor: Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF636366)
        : context.colors.card,
    children: {
      for (final MapEntry(:key, value: label) in options.entries)
        key: Container(
          alignment: Alignment.center,
          // The control adds 2 above and below.
          constraints: const BoxConstraints(minHeight: controlHeight - 4),
          child: Text(
            label,
            style: TextStyle(fontSize: 14, color: context.colors.foreground),
          ),
        ),
    },
    onValueChanged: (picked) => onChanged(picked!),
  );
}

/// A rounded card, with an optional heading above it and a note below.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.title,
    this.note,
    this.padding = const EdgeInsets.all(16),
    required this.child,
  });

  /// One [SettingRow] or similar per line, with lines between them.
  Section.rows({super.key, this.title, this.note, required List<Widget> rows})
    : padding = EdgeInsets.zero,
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 16),
            row,
          ],
        ],
      );

  final String? title;
  final String? note;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.colors.mutedText,
              ),
            ),
          ),
        Material(
          color: context.colors.card,
          borderRadius: cardCorners,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              note!,
              style: TextStyle(fontSize: 12, color: context.colors.faintText),
            ),
          ),
      ],
    ),
  );
}

/// One line of a [Section.rows]: a name on the left, its control on the right.
class SettingRow extends StatelessWidget {
  const SettingRow(
    this.label, {
    super.key,
    this.trailing,
    this.onTap,
    this.color,
    this.labelAlign = TextAlign.start,
  });

  /// Shows [value], and opens a picker when tapped.
  SettingRow.picker(
    this.label, {
    super.key,
    required String value,
    required VoidCallback this.onTap,
  }) : color = null,
       labelAlign = TextAlign.start,
       trailing = _PickedValue(value);

  static SettingRow choice<T>(
    BuildContext context,
    String label, {
    required T value,
    required Map<T, String> options,
    required void Function(T value) onChanged,
  }) => SettingRow.picker(
    label,
    value: options[value] ?? '',
    onTap: () => pickOption(context, value, options, onChanged),
  );

  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  /// Only matters without a [trailing] control.
  final TextAlign labelAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: onTap != null,
    child: MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            spacing: 12,
            children: [
              if (trailing case final trailing?) ...[
                Text(label, style: TextStyle(fontSize: 15, color: color)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: trailing,
                  ),
                ),
              ] else
                Expanded(
                  child: Text(
                    label,
                    textAlign: labelAlign,
                    style: TextStyle(fontSize: 15, color: color),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PickedValue extends StatelessWidget {
  const _PickedValue(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    spacing: 4,
    children: [
      Flexible(
        child: Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, color: context.colors.mutedText),
        ),
      ),
      const _PickerIcon(),
    ],
  );
}

/// Shows a value that a picker changes.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => LabeledField(
    label,
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: corners,
        child: Container(
          constraints: const BoxConstraints(minHeight: controlHeight),
          decoration: context.colors.fieldBox,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(value ?? '', style: const TextStyle(fontSize: 15)),
              if (value != null && onClear != null)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: IconButton(
                    tooltip: 'Clear',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.clear,
                      size: 18,
                      color: context.colors.faintText,
                    ),
                    onPressed: onClear,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CheckRow extends StatelessWidget {
  const CheckRow(
    this.label, {
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final void Function(bool value)? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 17,
              child: Checkbox(
                value: value,
                onChanged: onChanged == null ? null : (on) => onChanged!(on!),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: context.colors.faintText),
                activeColor: context.colors.foreground,
                checkColor: context.colors.card,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 13, color: context.colors.mutedText),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The result of an action, shown where it happened.
class StatusBox extends StatelessWidget {
  const StatusBox.success(this.message, {super.key}) : _worked = true;
  const StatusBox.error(this.message, {super.key}) : _worked = false;

  final String message;
  final bool _worked;

  @override
  Widget build(BuildContext context) {
    final color = _worked ? context.colors.success : context.colors.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(10),
        decoration: context.colors.outline(color),
        child: Text(message, style: TextStyle(fontSize: 13, color: color)),
      ),
    );
  }
}
