import 'dart:async';

import 'package:flutter/widgets.dart';

import 'cut_text.dart';

/// [text] on one line, cut with an ellipsis ([CutText]). Too long to fit,
/// it scrolls once to show the rest each time it lands: shown, given new
/// text, or made [active]. It waits for the selection to rest, fades into
/// the full line, holds, slides left to the end, holds, and fades back.
class ScrollingText extends StatefulWidget {
  const ScrollingText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.active = true,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// Scrolls only while true: a list row, when selected.
  final bool active;

  /// Until scrolling starts, so stepping through names doesn't move them.
  static const settle = Duration(milliseconds: 800);
  static const fade = Duration(milliseconds: 300);
  static const holdStart = Duration(seconds: 1);
  static const holdEnd = Duration(milliseconds: 1500);

  /// Logical pixels per second.
  static const speed = 40.0;

  @override
  State<ScrollingText> createState() => _ScrollingTextState();
}

class _ScrollingTextState extends State<ScrollingText>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _running = false);
    });
  Timer? _wait;
  bool _running = false;

  /// How far the line runs past the box, from the last layout.
  double _overflow = 0;
  double _distance = 0;
  Duration _scroll = Duration.zero;

  @override
  void initState() {
    super.initState();
    _land();
  }

  @override
  void didUpdateWidget(ScrollingText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text ||
        old.active != widget.active ||
        old.style != widget.style) {
      _land();
    }
  }

  void _land() {
    _wait?.cancel();
    _run.stop();
    _running = false;
    if (widget.active) _wait = Timer(ScrollingText.settle, _start);
  }

  void _start() {
    if (!mounted || _overflow <= 0) return;
    // A little past the end, for slanted letters.
    _distance = _overflow + 4;
    _scroll = Duration(
      milliseconds: (_distance / ScrollingText.speed * 1000).round(),
    );
    _run.duration =
        ScrollingText.fade * 2 +
        ScrollingText.holdStart +
        _scroll +
        ScrollingText.holdEnd;
    setState(() => _running = true);
    _run.forward(from: 0);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cut = CutText(
      widget.text,
      style: widget.style,
      textAlign: widget.textAlign,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        _overflow = _width(context) - constraints.maxWidth;
        if (!_running) return cut;
        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _run,
            child: cut,
            builder: (context, cut) {
              final (shown, x) = _at(
                _run.value * _run.duration!.inMicroseconds,
              );
              return Stack(
                children: [
                  Opacity(opacity: 1 - shown, child: cut),
                  Positioned.fill(
                    child: Opacity(opacity: shown, child: _line(context, x)),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// How much the full line shows, and how far it has slid, [t] µs in.
  (double, double) _at(double t) {
    final fade = ScrollingText.fade.inMicroseconds;
    final total = _run.duration!.inMicroseconds;
    final shown = t < fade
        ? t / fade
        : t > total - fade
        ? (total - t) / fade
        : 1.0;
    final slid =
        (t - fade - ScrollingText.holdStart.inMicroseconds) /
        _scroll.inMicroseconds.clamp(1, double.maxFinite);
    return (shown.clamp(0, 1), slid.clamp(0, 1) * _distance);
  }

  TextStyle _style(BuildContext context) =>
      DefaultTextStyle.of(context).style.merge(widget.style);

  double _width(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: _style(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// The whole line, slid left by [x], clipped at the sides only so marks
  /// above and below stay.
  Widget _line(BuildContext context, double x) => ClipRect(
    clipper: const _Sides(),
    child: OverflowBox(
      alignment: AlignmentDirectional.topStart,
      minWidth: 0,
      maxWidth: double.infinity,
      minHeight: 0,
      maxHeight: double.infinity,
      child: Transform.translate(
        offset: Offset(-x, 0),
        // A RichText, not a Text: finders and semantics see the cut one.
        child: ExcludeSemantics(
          child: RichText(
            maxLines: 1,
            softWrap: false,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            textHeightBehavior:
                DefaultTextStyle.of(context).textHeightBehavior ??
                DefaultTextHeightBehavior.maybeOf(context),
            text: TextSpan(text: widget.text, style: _style(context)),
          ),
        ),
      ),
    ),
  );
}

class _Sides extends CustomClipper<Rect> {
  const _Sides();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height, size.width, size.height * 2);

  @override
  bool shouldReclip(_Sides old) => false;
}
