import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'drag_select.dart';
import 'glass.dart';
import 'optical_glass.dart';

/// The lens is painted behind its controls. A long hold can preview a
/// destination without changing the selected page until the finger lifts.
class GlassRail extends StatefulWidget {
  const GlassRail({
    super.key,
    required this.index,
    required this.count,
    required this.height,
    required this.onSelect,
    required this.labels,
  });
  final int index, count;
  final double height;
  final ValueChanged<int> onSelect;
  final Widget Function(int selected) labels;
  @override
  State<GlassRail> createState() => _GlassRailState();
}

class _GlassRailState extends State<GlassRail> {
  double? finger;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final radius = widget.height / 2;
    return SizedBox(
      height: widget.height,
      child: DragSelect(
        count: widget.count,
        onSelect: widget.onSelect,
        onDragFraction: (x) {
          if (finger != x) setState(() => finger = x);
        },
        builder: (preview, _) {
          final selected = preview ?? widget.index;
          final held = preview != null && !reduced;
          final unit = 1 / widget.count;
          final target = held && finger != null
              ? finger!.clamp(unit * .5, 1 - unit * .5)
              : (selected + .5) * unit;
          return Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: ExcludeSemantics(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: held ? 1.0 : 0.0),
                    duration: reduced
                        ? Duration.zero
                        : Duration(milliseconds: held ? 115 : 295),
                    curve: held ? Curves.easeOutCubic : Curves.easeOutBack,
                    builder: (context, pressure, _) {
                      return TweenAnimationBuilder<double>(
                        tween: Tween(end: target),
                        duration: reduced || held
                            ? Duration.zero
                            : const Duration(milliseconds: 285),
                        curve: const Cubic(.21, .93, .30, 1.075),
                        builder: (context, x, _) => LayoutBuilder(
                          builder: (context, box) {
                            final w = box.maxWidth;
                            final travel = (x - target).abs().clamp(0.0, unit);
                            final width =
                                (unit - 10 / w + pressure * .026 + travel * .21)
                                    .clamp(.08, .90);
                            final center = x.clamp(
                              width * .5 + 2 / w,
                              1 - width * .5 - 2 / w,
                            );
                            final inset = 5 - pressure * 2;
                            final fallback = GlassPanel(
                              radius: radius,
                              strong: true,
                              shadow: false,
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: w * (center - width / 2),
                                    width: w * width,
                                    top: inset,
                                    bottom: inset,
                                    child: GlassLens(held: held),
                                  ),
                                ],
                              ),
                            );
                            return DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(radius),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: context.isDark ? .21 : .082,
                                    ),
                                    offset: const Offset(0, 5),
                                    blurRadius: 14,
                                    spreadRadius: -2,
                                  ),
                                ],
                              ),
                              child: OpticalGlass(
                                dark: context.isDark,
                                radius: radius,
                                lensCenter: center,
                                lensWidth: width,
                                pressure: pressure.clamp(0, 1),
                                fallback: fallback,
                                child: const SizedBox.expand(),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
              ),
              widget.labels(selected),
            ],
          );
        },
      ),
    );
  }
}
