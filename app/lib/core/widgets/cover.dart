import 'package:flutter/material.dart';

import '../backend/models.dart';
import '../theme/app_theme.dart';

/// Square cover. Real covers are decoded at display size ([cacheWidth]) so a
/// large source file can't blow up memory; the service should still send
/// pre-sized images.
class Cover extends StatelessWidget {
  const Cover({
    super.key,
    required this.item,
    required this.size,
    this.dim = 0,
  });

  final LibraryItem item;
  final double size;

  /// 0–1: blends the cover towards the background without an offscreen
  /// layer (unlike [Opacity]).
  final double dim;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.08);
    final url = item.coverUrl;
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: size,
        height: size,
        foregroundDecoration: dim <= 0
            ? null
            : BoxDecoration(
                color: Palette.background.withValues(alpha: dim.clamp(0, 1)),
              ),
        child: url == null
            ? _Placeholder(item: item, size: size)
            : Image.network(
                url,
                cacheWidth: px,
                cacheHeight: px,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _Placeholder(item: item, size: size),
              ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.item, required this.size});
  final LibraryItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final base = Color(item.color);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(base, Colors.white, 0.25)!, base],
        ),
      ),
      child: Center(
        child: Icon(
          item.kind == ItemKind.audiobook
              ? Icons.menu_book_rounded
              : Icons.music_note_rounded,
          size: size * 0.45,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      ),
    );
  }
}
