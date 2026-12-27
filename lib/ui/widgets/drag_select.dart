import 'package:flutter/material.dart';

/// Leaves taps and ordinary scrolling to the children. A held pointer previews
/// a destination; releasing outside the bar leaves the selection untouched.
class DragSelect extends StatefulWidget {
  const DragSelect({
    super.key,
    required this.count,
    required this.onSelect,
    required this.builder,
    this.variableWidths = false,
    this.onDragFraction,
  });
  final int count;
  final ValueChanged<int> onSelect;
  final bool variableWidths;
  final ValueChanged<double?>? onDragFraction;
  final Widget Function(int? preview, Key Function(int) itemKey) builder;
  @override
  State<DragSelect> createState() => _DragSelectState();
}

class _DragSelectState extends State<DragSelect> {
  int? preview;
  final keys = <int, GlobalKey>{};
  Key keyFor(int i) => keys.putIfAbsent(i, () => GlobalKey());
  int? hit(Offset global) {
    final bar = context.findRenderObject() as RenderBox;
    final local = bar.globalToLocal(global);
    if (!(Offset.zero & bar.size).contains(local)) return null;
    widget.onDragFraction?.call(local.dx / bar.size.width);
    if (!widget.variableWidths)
      return (local.dx / bar.size.width * widget.count).floor().clamp(
        0,
        widget.count - 1,
      );
    int? closest;
    var distance = double.infinity;
    for (final entry in keys.entries) {
      final box = entry.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final x = box.globalToLocal(global).dx;
      final gap = x < 0
          ? -x
          : x > box.size.width
          ? x - box.size.width
          : 0.0;
      if (gap < distance) {
        distance = gap;
        closest = entry.key;
      }
    }
    return closest;
  }

  void update(int? next) {
    if (next == null) widget.onDragFraction?.call(null);
    if (next != preview) setState(() => preview = next);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onLongPressStart: (d) => update(hit(d.globalPosition)),
    onLongPressMoveUpdate: (d) => update(hit(d.globalPosition)),
    onLongPressCancel: () => update(null),
    onLongPressEnd: (d) {
      final target = hit(d.globalPosition);
      update(null);
      if (target != null) widget.onSelect(target);
    },
    child: widget.builder(preview, keyFor),
  );
}
