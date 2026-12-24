import 'package:flutter/material.dart';

import '../theme.dart';

enum ButtonTone {
  plain,
  selected,

  /// The one main action on a screen.
  primary,
  disabled;

  ({Color? fill, Color border, Color text}) _colorsIn(Palette colors) =>
      switch (this) {
        plain => (fill: null, border: colors.border, text: colors.mutedText),
        selected => (
          fill: null,
          border: colors.foreground,
          text: colors.foreground,
        ),
        primary => (
          fill: colors.foreground,
          border: colors.foreground,
          text: colors.background,
        ),
        disabled => (
          fill: null,
          border: colors.border,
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
    this.fontSize = 16,
    this.padding = const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
  }) : icon = null;

  /// [label] is read aloud but not shown.
  const AppButton.icon(
    this.label, {
    super.key,
    required IconData this.icon,
    required this.onPressed,
  }) : tone = ButtonTone.plain,
       leading = null,
       fontSize = 16,
       padding = const EdgeInsets.all(8);

  final String label;
  final IconData? icon;

  /// Shown before the label, in its own colors.
  final Widget? leading;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final double fontSize;
  final EdgeInsets padding;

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
    final text = _pressed && tone.fill == null ? colors.foreground : tone.text;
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
          padding: widget.padding,
          decoration: BoxDecoration(
            color: _pressed && tone.fill != null ? colors.mutedText : tone.fill,
            border: Border.all(
              color: _pressed && tone.fill == null
                  ? colors.faintText
                  : tone.border,
            ),
            borderRadius: corners,
          ),
          child: widget.icon != null
              ? Icon(widget.icon, size: 18, color: text)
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
                          fontWeight: tone.fill == null
                              ? null
                              : FontWeight.w600,
                          height: 1.2,
                          color: text,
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
            fontSize: 13,
            height: 1.55,
            color: context.colors.mutedText,
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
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
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    // The field keeps its own copy of the value, so start over when it changes.
    key: ValueKey(value),
    initialValue: value,
    isExpanded: true,
    icon: Icon(Icons.expand_more, color: context.colors.faintText),
    iconSize: 18,
    decoration: const InputDecoration(
      contentPadding: EdgeInsets.symmetric(vertical: 12, horizontal: 9),
    ),
    borderRadius: corners,
    dropdownColor: context.colors.surface,
    items: [
      for (final option in options.entries)
        DropdownMenuItem(
          value: option.key,
          child: Text(option.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (picked) => onChanged(picked as T),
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
          height: 46,
          decoration: context.colors.box,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(value ?? '', style: const TextStyle(fontSize: 16)),
              if (value != null && onClear != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Clear',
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
              dimension: 18,
              child: Checkbox(
                value: value,
                onChanged: onChanged == null ? null : (on) => onChanged!(on!),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: context.colors.faintText),
                activeColor: context.colors.foreground,
                checkColor: context.colors.background,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 14, color: context.colors.mutedText),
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
        child: Text(message, style: TextStyle(fontSize: 14, color: color)),
      ),
    );
  }
}
