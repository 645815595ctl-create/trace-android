import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 把一张卡片「吹散」成细小的粒子：先从画面里抓一张卡片快照，
/// 再把快照切成网格碎片向外飘散、旋转、淡出。
///
/// 删除一条想法时用它，避免直接消失的生硬感。
class DissolveBurst extends StatefulWidget {
  const DissolveBurst({
    super.key,
    required this.image,
    required this.rect,
    this.onDone,
  });

  final ui.Image image;
  final Rect rect;
  final VoidCallback? onDone;

  @override
  State<DissolveBurst> createState() => _DissolveBurstState();
}

class _DissolveBurstState extends State<DissolveBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    final random = math.Random(7);
    const columns = 9;
    final rows = (columns * widget.rect.height / widget.rect.width)
        .round()
        .clamp(3, 28);
    final cellW = widget.image.width / columns;
    final cellH = widget.image.height / rows;
    _particles = <_Particle>[
      for (var row = 0; row < rows; row++)
        for (var column = 0; column < columns; column++)
          _Particle(
            source: Rect.fromLTWH(column * cellW, row * cellH, cellW, cellH),
            origin: Offset(column * cellW, row * cellH),
            drift: Offset(
              (random.nextDouble() - 0.5) * 90 + column * 1.2,
              -40 - random.nextDouble() * 70 + row * 1.6,
            ),
            spin: (random.nextDouble() - 0.5) * 3.2,
            delay: random.nextDouble() * 0.22,
          ),
    ];
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    )..forward().whenComplete(() => widget.onDone?.call());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _DissolvePainter(
            image: widget.image,
            rect: widget.rect,
            particles: _particles,
            progress: Curves.easeOutCubic.transform(_controller.value),
          ),
        ),
      ),
    );
  }
}

class _Particle {
  _Particle({
    required this.source,
    required this.origin,
    required this.drift,
    required this.spin,
    required this.delay,
  });

  final Rect source;
  final Offset origin;
  final Offset drift;
  final double spin;
  final double delay;
}

class _DissolvePainter extends CustomPainter {
  _DissolvePainter({
    required this.image,
    required this.rect,
    required this.particles,
    required this.progress,
  });

  final ui.Image image;
  final Rect rect;
  final List<_Particle> particles;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = rect.width / image.width;
    final paint = Paint()..filterQuality = FilterQuality.low;
    for (final particle in particles) {
      final t = ((progress - particle.delay) / (1 - particle.delay)).clamp(
        0.0,
        1.0,
      );
      if (t <= 0) continue;
      final opacity = (1 - t).clamp(0.0, 1.0);
      if (opacity <= 0.01) continue;
      final offset = Offset(
        rect.left + particle.origin.dx * scale + particle.drift.dx * t,
        rect.top + particle.origin.dy * scale + particle.drift.dy * t,
      );
      canvas.save();
      paint.color = Colors.white.withValues(alpha: opacity);
      canvas.translate(offset.dx, offset.dy);
      canvas.rotate(particle.spin * t);
      canvas.drawImageRect(
        image,
        particle.source,
        Rect.fromLTWH(
          0,
          0,
          particle.source.width * scale,
          particle.source.height * scale,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DissolvePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 抓住 `key` 指向的那块画面，把它吹散，然后立刻执行 [onRemove]。
///
/// 抓不到快照（比如正在滚动、还没布局完）时退化成「直接删除」。
Future<void> dissolveAndRemove(
  BuildContext context,
  GlobalKey key, {
  required VoidCallback onRemove,
}) async {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final boundary = key.currentContext?.findRenderObject();
  if (overlay == null || boundary is! RenderRepaintBoundary) {
    onRemove();
    return;
  }
  ui.Image? snapshot;
  Rect? rect;
  try {
    snapshot = await boundary.toImage(pixelRatio: 2);
    final box = boundary.localToGlobal(Offset.zero) & boundary.size;
    rect = box;
  } catch (_) {
    onRemove();
    return;
  }
  onRemove();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => DissolveBurst(
      image: snapshot!,
      rect: rect!,
      onDone: () {
        if (overlay.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);

  // 兜底：动画控制器万一没回调，1 秒后把 overlay 收掉。
  Future<void>.delayed(const Duration(milliseconds: 1000), () {
    if (overlay.mounted) {
      try {
        entry.remove();
      } catch (_) {}
    }
  });
}
