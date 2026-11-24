import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [text] in at most [maxLines] lines, cut with an ellipsis.
///
/// Flutter clips cut text to its line box, which takes off marks drawn
/// above it, like the ring of Å, in fonts with a tight line height or
/// small ascent. This is a plain [Text]; when cut, a copy with room above
/// its first line fills in what the clip took off above the box.
class CutText extends StatelessWidget {
  const CutText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines = 1,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final defaults = DefaultTextStyle.of(context);
    final resolved = defaults.style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    return _Raised(
      children: [
        Text(
          text,
          style: style,
          textAlign: textAlign,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        ),
        // A RichText, not a Text: finders and semantics see the plain one.
        ExcludeSemantics(
          child: RichText(
            textAlign: textAlign ?? defaults.textAlign ?? TextAlign.start,
            textDirection: Directionality.of(context),
            textScaler: scaler,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textHeightBehavior:
                defaults.textHeightBehavior ??
                DefaultTextHeightBehavior.maybeOf(context),
            text: TextSpan(
              style: resolved,
              children: [
                // Raises the first line's top. No width, so lines break
                // and cut as in the plain text.
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: SizedBox(
                    width: 0,
                    height: scaler.scale(resolved.fontSize ?? 14) * 2,
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Sized and painted as its first child, a plain paragraph. When that is
/// cut (and so clipped to its box), also paints the strip above the box
/// from the second child, set with its first baseline on the first's.
class _Raised extends MultiChildRenderObjectWidget {
  const _Raised({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRaised();
}

class _RenderRaised extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MultiChildLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MultiChildLayoutParentData> {
  RenderBox get _plain => firstChild!;
  RenderBox get _copy => lastChild!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MultiChildLayoutParentData) {
      child.parentData = MultiChildLayoutParentData();
    }
  }

  @override
  void performLayout() {
    _plain.layout(constraints, parentUsesSize: true);
    size = _plain.size;
    // The plain text's widths, any height: it breaks and cuts the same.
    _copy.layout(
      BoxConstraints(
        minWidth: constraints.minWidth,
        maxWidth: constraints.maxWidth,
      ),
      parentUsesSize: true,
    );
    const alphabetic = TextBaseline.alphabetic;
    final top =
        (_plain.getDistanceToBaseline(alphabetic) ?? 0) -
        (_copy.getDistanceToBaseline(alphabetic) ?? 0);
    (_copy.parentData! as MultiChildLayoutParentData).offset = Offset(0, top);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _plain.getDryLayout(constraints);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _plain.getDistanceToActualBaseline(baseline);

  @override
  double computeMinIntrinsicWidth(double height) =>
      _plain.getMinIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _plain.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _plain.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _plain.getMaxIntrinsicHeight(width);

  final _clip = LayerHandle<ClipRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(_plain, offset);
    final plain = _plain;
    if (plain is! RenderParagraph || !plain.didExceedMaxLines) {
      _clip.layer = null; // Not clipped: it draws above its box itself.
      return;
    }
    final copyOffset = (_copy.parentData! as MultiChildLayoutParentData).offset;
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(0, copyOffset.dy, size.width, 0),
      (context, offset) => context.paintChild(_copy, offset + copyOffset),
      oldLayer: _clip.layer,
    );
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  // Text takes no taps.
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;
}
