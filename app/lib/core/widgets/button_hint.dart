import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A pad button's letter in a circle and what it does here, e.g. Ⓨ New code.
class ButtonHint extends StatelessWidget {
  const ButtonHint({super.key, required this.button, required this.label});

  final String button;
  final String label;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        style.buttonBadge(button),
        const SizedBox(width: 8),
        Text(label, style: style.body),
      ],
    );
  }
}
