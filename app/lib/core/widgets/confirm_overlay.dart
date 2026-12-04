import 'package:flutter/material.dart';

import '../l10n/language.dart';
import '../theme/app_theme.dart';
import 'button_hint.dart';

/// A question over the screen, e.g. "Forget Home?" with a [note] under it:
/// A does [confirm], B cancels. The screen handles the buttons.
class ConfirmOverlay extends StatelessWidget {
  const ConfirmOverlay({
    super.key,
    required this.question,
    required this.note,
    required this.confirm,
  });

  final String question, note;

  /// What A does, e.g. Forget.
  final String confirm;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    return Positioned.fill(
      child: ColoredBox(
        color: style.background.withValues(alpha: 0.85),
        child: Center(
          child: Container(
            width: 500,
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: style.accent, width: 3),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question,
                  style: style.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                Text(note, style: style.body),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ButtonHint(button: 'A', label: confirm),
                    const SizedBox(width: 20),
                    ButtonHint(button: 'B', label: context.l10n.cancel),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
