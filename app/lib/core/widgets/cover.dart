import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_providers.dart';
import '../backend/models.dart';
import '../theme/app_theme.dart';

/// Square cover. Real covers are decoded at display size ([cacheWidth]) so a
/// large source file can't blow up memory; the service should still send
/// pre-sized images.
class Cover extends ConsumerWidget {
  const Cover({
    super.key,
    required this.coverUrl,
    required this.color,
    required this.kind,
    required this.size,
    this.source = ItemSource.local,
    this.dim = 0,
  });

  Cover.item(LibraryItem item, {super.key, required this.size, this.dim = 0})
    : coverUrl = item.coverUrl,
      color = item.color,
      kind = item.kind,
      source = item.source;

  /// Null, or an image that fails to load, shows the look's placeholder in
  /// [color] with the [kind]'s icon.
  final String? coverUrl;
  final int color;
  final ItemKind kind;
  final double size;

  /// A Spotify item carries Spotify's mark in its bottom right corner
  /// ([HelmaStyle.sourceMark]) and is dimmed while the device has no
  /// Wi-Fi, when it can't start.
  final ItemSource source;

  /// 0–1: blends the cover towards the background without an offscreen
  /// layer (unlike [Opacity]).
  final double dim;

  /// How much a Spotify cover is dimmed without Wi-Fi.
  static const offlineDim = 0.6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = HelmaStyle.of(context);
    final offline =
        source == ItemSource.spotify &&
        ref.watch(
          deviceStatusProvider.select((s) => s.wifi != WifiState.connected),
        );
    final dim = offline ? math.max(this.dim, offlineDim) : this.dim;
    final radius = BorderRadius.circular(size * style.coverRadius);
    final url = coverUrl;
    final placeholder = style.coverPlaceholder(Color(color), kind, size);
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final picture = url == null
        ? placeholder
        : Image.network(
            url,
            cacheWidth: px,
            cacheHeight: px,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => placeholder,
          );
    // A fifth of the cover; more of a small one, so the arcs still read.
    final mark = math.max(size * 0.19, math.min(22.0, size * 0.34));
    final box = Container(
      width: size,
      height: size,
      foregroundDecoration: dim <= 0
          ? null
          : BoxDecoration(
              color: style.background.withValues(alpha: dim.clamp(0, 1)),
            ),
      // Under the dimming, so the mark fades with its cover.
      child: source == ItemSource.spotify
          ? Stack(
              fit: StackFit.expand,
              children: [
                picture,
                Positioned(
                  right: size * 0.045,
                  bottom: size * 0.045,
                  child: style.sourceMark(mark),
                ),
              ],
            )
          : picture,
    );
    // Square looks need no clip.
    return style.coverRadius == 0
        ? box
        : ClipRRect(borderRadius: radius, child: box);
  }
}
