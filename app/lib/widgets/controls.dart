import 'package:flutter/material.dart';

import '../theme.dart';

/// A raised edge, as browsers draw the website's buttons.
enum Bevel {
  plain(Color(0xFF3A3A3A), Color(0xFF909090), Colors.black),
  selected(Color(0xFF555555), Colors.black, Color(0xFFAEAEAE)),
  accented(accent, Color(0xFF54A3FF), Color(0xFF2E5A8C)),
  disabled(panelColor, Color(0xFF909090), Colors.black);

  const Bevel(this.fill, this.topLeft, this.bottomRight);
  final Color fill;
  final Color topLeft;
  final Color bottomRight;

  BoxDecoration decoration({bool pressed = false}) {
    final near = BorderSide(color: pressed ? bottomRight : topLeft, width: 2);
    final far = BorderSide(color: pressed ? topLeft : bottomRight, width: 2);
    return BoxDecoration(
      color: fill,
      border: Border(top: near, left: near, bottom: far, right: far),
    );
  }
}

class BevelButton extends StatefulWidget {
  const BevelButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.bevel = Bevel.plain,
    this.fontSize = 16,
    this.padding = const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
  }) : icon = null;

  /// [label] is read aloud but not shown.
  const BevelButton.icon(
    this.label, {
    super.key,
    required IconData this.icon,
    required this.onPressed,
  }) : bevel = Bevel.plain,
       fontSize = 16,
       padding = const EdgeInsets.all(8);

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Bevel bevel;
  final double fontSize;
  final EdgeInsets padding;

  @override
  State<BevelButton> createState() => _BevelButtonState();
}

class _BevelButtonState extends State<BevelButton> {
  bool _pressed = false;

  void _setPressed(bool pressed) => setState(() => _pressed = pressed);

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.bevel == Bevel.selected,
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
          decoration: (enabled ? widget.bevel : Bevel.disabled).decoration(
            pressed: _pressed,
          ),
          child: widget.icon != null
              ? Icon(widget.icon, size: 20, color: foreground)
              : Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: buttonFont,
                    fontSize: widget.fontSize,
                    height: 1.2,
                    color: enabled ? foreground : const Color(0xFF666666),
                  ),
                ),
        ),
      ),
    );
  }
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            '$label:',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: labelColor,
            ),
          ),
        ),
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
    icon: const SizedBox.shrink(),
    iconSize: 0,
    decoration: const InputDecoration(
      contentPadding: EdgeInsets.symmetric(vertical: 12, horizontal: 9),
    ),
    borderRadius: BorderRadius.circular(12),
    dropdownColor: cardColor,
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
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: inputColor,
            border: Border.all(color: inputBorder),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(value ?? '', style: const TextStyle(fontSize: 16)),
              if (value != null && onClear != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear, size: 18, color: faintText),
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
                side: const BorderSide(color: faintText, width: 1.5),
                activeColor: const Color(0xFF0A84FF),
                fillColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? const Color(0xFF0A84FF)
                      : Colors.black,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: labelColor),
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
  const StatusBox.success(this.message, {super.key})
    : _text = const Color(0xFF6CC070),
      _fill = const Color(0xFF1A3320),
      _border = const Color(0xFF2E7D32);
  const StatusBox.error(this.message, {super.key})
    : _text = errorText,
      _fill = const Color(0xFF4A1F1F),
      _border = const Color(0xFFC0392B);

  final String message;
  final Color _text;
  final Color _fill;
  final Color _border;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _fill,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(message, style: TextStyle(fontSize: 16, color: _text)),
    ),
  );
}

final panelDecoration = BoxDecoration(
  color: panelColor,
  border: Border.all(color: borderColor, width: 2),
);

BoxDecoration cardDecoration({Color color = cardColor, double radius = 4}) =>
    BoxDecoration(
      color: color,
      border: Border.all(color: borderColor),
      borderRadius: BorderRadius.circular(radius),
    );
