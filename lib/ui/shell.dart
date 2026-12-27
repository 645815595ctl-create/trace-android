import 'dart:ui' show FrameTiming;

import 'package:flutter/scheduler.dart';

import 'widgets/glass_rail.dart';
import 'widgets/optical_glass.dart';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'screens/agenda_screen.dart';
import 'screens/moments_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/timetable_screen.dart';
import 'widgets/common.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    value: 1,
  );
  int _direction = 1;
  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
  }

  Widget _pages(List<Widget> screens) => AnimatedBuilder(
    animation: _arrival,
    child: IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < screens.length; i++)
          TickerMode(
            enabled: i == _index,
            child: RepaintBoundary(child: screens[i]),
          ),
      ],
    ),
    builder: (_, child) {
      final t = Curves.easeOutCubic.transform(_arrival.value);
      return Transform.translate(
        offset: Offset((1 - t) * 12 * _direction, 0),
        child: child,
      );
    },
  );

  int _index = 0;
  void _select(int index) => setState(() {
    if (index == _index) return;
    _direction = index > _index ? 1 : -1;
    if (MediaQuery.disableAnimationsOf(context)) {
      _arrival.value = 1;
    } else {
      _arrival.forward(from: 0);
    }
    _index = index;
  });

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      const AgendaScreen(),
      const MomentsScreen(),
      const TimetableScreen(),
      CalendarScreen(active: _index == 3),
    ];

    return Scaffold(
      extendBody: true,
      body: PaperLight(child: _pages(screens)),
      bottomNavigationBar: _BottomNav(index: _index, onSelect: _select),
    );
  }
}

class _BottomNav extends StatefulWidget {
  const _BottomNav({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;
  @override
  State<_BottomNav> createState() => _BottomNavState();
}

class _BottomNavState extends State<_BottomNav> {
  static const labels = ['日程', '想法', '课表', '日历'];

  // Retain all hit targets when the device struggles with compositing.
  bool _watchFrames = OpticalGlass.ready && OpticalGlass.budget.value;
  int _slowFrames = 0;

  @override
  void initState() {
    super.initState();
    if (_watchFrames) SchedulerBinding.instance.addTimingsCallback(_measure);
  }

  void _measure(List<FrameTiming> frames) {
    if (!mounted || !_watchFrames) return;
    for (final frame in frames) {
      if (frame.rasterDuration.inMilliseconds > 32) {
        if (++_slowFrames >= 4) {
          SchedulerBinding.instance.removeTimingsCallback(_measure);
          _watchFrames = false;
          OpticalGlass.budget.value = false;
          debugPrint('TraceOptics: fallback after sustained slow raster');

          return;
        }
      } else {
        _slowFrames = 0;
      }
    }
  }

  @override
  void dispose() {
    if (_watchFrames) SchedulerBinding.instance.removeTimingsCallback(_measure);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 450),
          child: GlassRail(
            height: 68,
            index: widget.index,
            count: labels.length,
            onSelect: widget.onSelect,
            labels: (selected) => Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: selected == i,
                      label: labels[i],
                      excludeSemantics: true,
                      onTap: () => widget.onSelect(i),
                      child: GestureDetector(
                        key: ValueKey('nav-${labels[i]}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onSelect(i),
                        child: TweenAnimationBuilder<double>(
                          duration: reduced ? Duration.zero : Motion.fast,
                          curve: Curves.easeOutCubic,
                          tween: Tween(end: i == selected ? 1.0 : 0.0),
                          builder: (_, t, child) {
                            final ink = Color.lerp(
                              Color.lerp(c.inkSecondary, c.ink, .60)!,
                              context.isDark
                                  ? const Color(0xffffd7ae)
                                  : const Color(0xff803010),
                              t,
                            )!;
                            return Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Transform.scale(
                                  scale: reduced ? 1 : 1 + t * .085,
                                  child: CustomPaint(
                                    size: const Size.square(23),
                                    painter: _TabMark(i, ink, t),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  labels[i],
                                  style: context.text.labelSmall?.copyWith(
                                    color: ink,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: .3,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabMark extends CustomPainter {
  const _TabMark(this.index, this.ink, this.phase);
  final int index;
  final Color ink;
  final double phase;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = ink.withValues(alpha: phase * .14);
    void slab(double x, double y, double w, double h, double r) {
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(r),
      );
      canvas.drawRRect(box, fill);
      canvas.drawRRect(box, pen);
    }

    switch (index) {
      case 0:
        canvas.drawArc(
          const Rect.fromLTWH(2.5, 2.5, 19, 19),
          .93,
          5.24,
          false,
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 6)
            ..lineTo(12, 12)
            ..lineTo(15.5, 14),
          pen,
        );
        canvas.drawPath(
          Path()
            ..moveTo(15, 19)
            ..lineTo(17.4, 21.3)
            ..lineTo(22, 16),
          pen,
        );
      case 1:
        final leaf = Path()
          ..moveTo(4, 20)
          ..quadraticBezierTo(2, 4, 20.5, 2.7)
          ..quadraticBezierTo(21.8, 20, 4, 20)
          ..close();
        canvas.drawPath(leaf, fill);
        canvas.drawPath(leaf, pen);
        canvas.drawPath(
          Path()
            ..moveTo(2, 22)
            ..lineTo(14.5, 9.5)
            ..moveTo(9, 15)
            ..lineTo(14, 15),
          pen,
        );
      case 2:
        slab(2.5, 3.5, 8, 10, 2.2);
        slab(13.5, 3.5, 8, 5.5, 2.2);
        slab(2.5, 16.5, 8, 4.5, 2.2);
        slab(13.5, 12, 8, 9, 2.2);
      case 3:
        slab(2.8, 4.6, 18.4, 16.6, 4);
        canvas.drawPath(
          Path()
            ..moveTo(7.4, 2)
            ..lineTo(7.4, 7)
            ..moveTo(16.6, 2)
            ..lineTo(16.6, 7)
            ..moveTo(3.3, 10)
            ..lineTo(20.7, 10),
          pen,
        );
        canvas.drawCircle(const Offset(12, 15.5), 2.2, Paint()..color = ink);
    }
  }

  @override
  bool shouldRepaint(_TabMark old) =>
      index != old.index || ink != old.ink || phase != old.phase;
}

class ContentFrame extends StatelessWidget {
  const ContentFrame({super.key, required this.child, this.maxWidth = 860});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    // A wide window deserves a wider reading measure, but never a stretched one.
    final width = context.isDesktop ? maxWidth + 140 : maxWidth;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    );
  }
}
