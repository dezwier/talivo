import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A full-width column whose child at [flexIndex] takes the height the others
/// leave of the column's minimum height, between [flexMinHeight] and
/// [flexMaxHeight].
///
/// In a scroll view given the screen as its minimum height, the Learn hub then
/// fits one screen: the chart grows or shrinks to fill it. On a screen too short
/// for the chart's minimum the column grows past it, and the view scrolls.
class LearnHubFillColumn extends MultiChildRenderObjectWidget {
  const LearnHubFillColumn({
    super.key,
    required this.flexIndex,
    required this.flexMinHeight,
    this.flexMaxHeight = double.infinity,
    required super.children,
  }) : assert(flexMinHeight <= flexMaxHeight);

  final int flexIndex;
  final double flexMinHeight;
  final double flexMaxHeight;

  @override
  RenderLearnHubFillColumn createRenderObject(BuildContext context) =>
      RenderLearnHubFillColumn(
        flexIndex: flexIndex,
        flexMinHeight: flexMinHeight,
        flexMaxHeight: flexMaxHeight,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLearnHubFillColumn renderObject,
  ) {
    renderObject
      ..flexIndex = flexIndex
      ..flexMinHeight = flexMinHeight
      ..flexMaxHeight = flexMaxHeight;
  }
}

class _FillColumnParentData extends ContainerBoxParentData<RenderBox> {}

class RenderLearnHubFillColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FillColumnParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FillColumnParentData> {
  RenderLearnHubFillColumn({
    required int flexIndex,
    required double flexMinHeight,
    required double flexMaxHeight,
  })  : _flexIndex = flexIndex,
        _flexMinHeight = flexMinHeight,
        _flexMaxHeight = flexMaxHeight;

  int _flexIndex;
  set flexIndex(int value) {
    if (value == _flexIndex) return;
    _flexIndex = value;
    markNeedsLayout();
  }

  double _flexMinHeight;
  set flexMinHeight(double value) {
    if (value == _flexMinHeight) return;
    _flexMinHeight = value;
    markNeedsLayout();
  }

  double _flexMaxHeight;
  set flexMaxHeight(double value) {
    if (value == _flexMaxHeight) return;
    _flexMaxHeight = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FillColumnParentData) {
      child.parentData = _FillColumnParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final rowConstraints = BoxConstraints.tightFor(width: width);
    var fixedHeight = 0.0;
    var index = 0;
    RenderBox? flexChild;
    var child = firstChild;
    while (child != null) {
      if (index == _flexIndex) {
        flexChild = child;
      } else {
        child.layout(rowConstraints, parentUsesSize: true);
        fixedHeight += child.size.height;
      }
      child = childAfter(child);
      index++;
    }
    final flexHeight = flexChild == null
        ? 0.0
        : (constraints.minHeight - fixedHeight)
            .clamp(_flexMinHeight, _flexMaxHeight)
            .toDouble();
    flexChild?.layout(
      BoxConstraints.tightFor(width: width, height: flexHeight),
      parentUsesSize: true,
    );

    var y = 0.0;
    child = firstChild;
    while (child != null) {
      (child.parentData! as _FillColumnParentData).offset = Offset(0, y);
      y += child.size.height;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(width, math.max(y, 0)));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
