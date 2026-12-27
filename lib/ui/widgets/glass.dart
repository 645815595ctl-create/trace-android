import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// A stationary wash and dial. Readable surfaces can scroll over the color
/// without needing a separate blur layer for each card.
class PaperLight extends StatelessWidget {
  const PaperLight({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: _PaperLight(context.isDark),
          isComplex: true,
        ),
      ),
      child,
    ],
  );
}

class _PaperLight extends CustomPainter {
  const _PaperLight(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    // Keep the paper opaque. Limit light calculations to the page edges.
    final base = dark ? AppColors.dark.canvas : AppColors.light.canvas;
    final top = Rect.fromLTWH(0, 0, size.width, 335);
    final bottom = Rect.fromLTWH(0, size.height - 175, size.width, 175);
    canvas.drawRect(
      top,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.78, -.82),
          radius: 1.04,
          colors: [
            dark ? const Color(0xff291b17) : const Color(0xfff5d0b9),
            base,
          ],
        ).createShader(top),
    );
    canvas.drawRect(
      bottom,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00cc7c49), Color(0x1acc7c49)],
        ).createShader(bottom),
    );
    // Two stationary arcs of the clock face pass under the floating dock.
    // They are painted on the paper, not attached to the moving lens.
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(-10, h - 35)
      ..cubicTo(w * .24, h - 130, w * .55, h + 50, w + 14, h - 95);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 23
      ..shader = LinearGradient(
        colors: dark
            ? const [Color(0x9048747d), Color(0x80595d73), Color(0x99b97147)]
            : const [Color(0x9081b6b8), Color(0x758f9db0), Color(0xa0efaa73)],
      ).createShader(bottom);
    canvas.drawPath(path, stroke);
    stroke
      ..shader = null
      ..strokeWidth = 1.1
      ..color = dark ? const Color(0x7396b9bd) : const Color(0x66707879);
    canvas.drawPath(path.shift(const Offset(0, -17)), stroke);
    stroke
      ..strokeWidth = .8
      ..color = dark ? const Color(0x88f1b789) : const Color(0x88b76138);
    canvas.drawPath(path.shift(const Offset(0, 17)), stroke);
    final light = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = Colors.white.withValues(alpha: dark ? .06 : .42);
    final origin = Offset(size.width - 18, -22);
    for (final radius in [108.0, 114.0, 167.0]) {
      canvas.drawCircle(origin, radius, light);
    }
  }

  @override
  bool shouldRepaint(_PaperLight old) => old.dark != dark;
}

/// Thin rim, internal highlight and ambient occlusion are painted together.
/// Used for still reading panels and the low-cost fallback surface.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = Radii.card,
    this.padding,
    this.tint,
    this.circle = false,
    this.shadow = true,
    this.strong = false,
  });
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final bool circle, shadow, strong;
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final quiet =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context);

    final base = tint ?? context.colors.surfaceElevated;
    final radiusValue = circle ? 1000.0 : radius;
    final corners = BorderRadius.circular(radiusValue);
    final opacity = strong || quiet ? 1.0 : .73;
    final white = Colors.white.withValues(alpha: dark ? .115 : .83);
    final shade = dark ? const Color(0x55000000) : const Color(0x1a633922);
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              white.withValues(alpha: dark ? .09 : .34),
              base.withValues(alpha: opacity),
            ),
            base.withValues(alpha: opacity),
            Color.alphaBlend(
              context.colors.accent.withValues(alpha: .045),
              base.withValues(alpha: opacity),
            ),
          ],
          stops: const [0, .46, 1],
        ),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: white, width: 1),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(color: shade, blurRadius: 2, offset: const Offset(0, 1)),
          if (shadow)
            BoxShadow(color: shade, blurRadius: 18, offset: const Offset(0, 7)),
        ],
      ),
      child: body,
    );
  }
}

/// Directional light gives the moving thumb a soft meniscus at its rim.
class GlassLens extends StatelessWidget {
  const GlassLens({super.key, this.held = false});
  final bool held;
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(40),
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? .26 : .95),
          width: 1.15,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xff71432e), Color(0xff452c23), Color(0xff593c31)]
              : const [Color(0xfffffaf0), Color(0xfff4d6bf), Color(0xffffebd8)],
          stops: const [0, .58, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: c.accent.withValues(alpha: held ? .26 : .15),
            offset: const Offset(0, 3),
            blurRadius: held ? 10 : 5,
          ),
          BoxShadow(
            color: c.ink.withValues(alpha: .09),
            blurRadius: 1.5,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
