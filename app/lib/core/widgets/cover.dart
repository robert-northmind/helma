import 'package:flutter/material.dart';

import '../backend/models.dart';
import '../theme/app_theme.dart';

/// Square cover. Real covers are decoded at display size ([cacheWidth]) so a
/// large source file can't blow up memory; the service should still send
/// pre-sized images.
class Cover extends StatelessWidget {
  const Cover({
    super.key,
    required this.coverUrl,
    required this.color,
    required this.kind,
    required this.size,
    this.dim = 0,
  });

  Cover.item(LibraryItem item, {super.key, required this.size, this.dim = 0})
    : coverUrl = item.coverUrl,
      color = item.color,
      kind = item.kind;

  /// Null, or an image that fails to load, shows the look's placeholder in
  /// [color] with the [kind]'s icon.
  final String? coverUrl;
  final int color;
  final ItemKind kind;
  final double size;

  /// 0–1: blends the cover towards the background without an offscreen
  /// layer (unlike [Opacity]).
  final double dim;

  @override
  Widget build(BuildContext context) {
    final style = HelmaStyle.of(context);
    final radius = BorderRadius.circular(size * style.coverRadius);
    final url = coverUrl;
    final placeholder = style.coverPlaceholder(Color(color), kind, size);
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final box = Container(
      width: size,
      height: size,
      foregroundDecoration: dim <= 0
          ? null
          : BoxDecoration(
              color: style.background.withValues(alpha: dim.clamp(0, 1)),
            ),
      child: url == null
          ? placeholder
          : Image.network(
              url,
              cacheWidth: px,
              cacheHeight: px,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
    // Square looks need no clip.
    return style.coverRadius == 0
        ? box
        : ClipRRect(borderRadius: radius, child: box);
  }
}
