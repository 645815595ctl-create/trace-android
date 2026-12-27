import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/alarm_bridge.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/store.dart';
import '../../services/alarm_bus.dart';
import '../../services/alarm_ring.dart';
import '../widgets/common.dart';

/// 全屏闹钟：从屏幕中心晕开的暖色光，中间一只会轻轻抖的手绘闹钟，
/// 下面写清「现在要做什么」，两个按钮收尾。
class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, required this.request});

  final AlarmRequest request;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> with TickerProviderStateMixin {
  late final AnimationController _bloom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final AnimationController _wobble = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    _bloom.forward();
    _wobble.repeat();
    _breathe.repeat(reverse: true);
    AlarmRing.start(sound: widget.request.sound);
  }

  @override
  void dispose() {
    if (!_closing) AlarmBridge.dismiss(widget.request);
    AlarmRing.stop();
    _bloom.dispose();
    _wobble.dispose();
    _breathe.dispose();
    super.dispose();
  }

  bool _closing = false;

  Future<void> _stop() async {
    if (_closing) return;
    _closing = true;
    await AlarmBridge.dismiss(widget.request);
    if (!mounted) return;

    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _snooze() async {
    // 5 分钟后再响一次——还是同一个闹钟，不是「测试通知」。
    final at = DateTime.now().add(const Duration(minutes: 5));
    final id = 990001 + at.millisecondsSinceEpoch.remainder(1000);
    await AlarmBridge.schedule(
      id: id,
      at: at,
      title: widget.request.title,
      body: widget.request.body,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('好的，${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')} 再叫你一次')),
      );
    }
    await _stop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = context.isDark;
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: dark ? c.canvas : const Color(0xFFF6F1E8),
      body: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_bloom, _wobble, _breathe]),
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_bloom.value.clamp(0.0, 1.0));
          final wobble = math.sin(_wobble.value * math.pi * 2) * 0.035 * t;
          final scale = 0.86 + 0.14 * t + 0.012 * _breathe.value;

          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // 中心向外晕开的光
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 0.2 + 0.9 * t,
                    colors: <Color>[
                      c.accent.withValues(alpha: 0.20 * t),
                      c.accent.withValues(alpha: 0.06 * t),
                      Colors.transparent,
                    ],
                    stops: const <double>[0, 0.45, 1],
                  ),
                ),
              ),
              SafeArea(
                child: Opacity(
                  opacity: Curves.easeOut.transform(_bloom.value.clamp(0.0, 1.0)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.x6),
                    child: Column(
                      children: <Widget>[
                        const Spacer(flex: 3),
                        Transform.rotate(
                          angle: wobble,
                          child: Transform.scale(
                            scale: scale,
                            child: SizedBox(
                              width: 220,
                              height: 220,
                              child: CustomPaint(
                                painter: _SketchClockPainter(
                                  ink: c.ink,
                                  accent: c.accent,
                                  paper: dark ? c.surface : const Color(0xFFFFFBF3),
                                  time: now,
                                  pulse: _breathe.value,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Gap.x8),
                        Text(
                          '${hm(now)}  ·  ${weekdayLabel(now)}',
                          style: context.text.labelMedium?.copyWith(
                            color: c.inkTertiary,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: Gap.x3),
                        Text(
                          widget.request.title,
                          textAlign: TextAlign.center,
                          style: context.text.displaySmall?.copyWith(
                            fontSize: context.isCompact ? 26 : 32,
                            height: 1.25,
                          ),
                        ),
                        if (widget.request.body.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: Gap.x3),
                          Text(
                            widget.request.body,
                            textAlign: TextAlign.center,
                            style: context.text.bodyMedium?.copyWith(
                              color: c.inkSecondary,
                              height: 1.6,
                            ),
                          ),
                        ],
                        const Spacer(flex: 4),
                        PrimaryButton(
                          label: '我起来了',
                          icon: Icons.check_rounded,
                          onTap: _stop,
                        ),
                        const SizedBox(height: Gap.x3),
                        PillButton(
                          '再提醒我 5 分钟',
                          icon: Icons.snooze_rounded,
                          variant: PillVariant.ghost,
                          onTap: _snooze,
                        ),
                        const SizedBox(height: Gap.x6),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 手绘闹钟：所有线条都用「抖动的两遍描边」模拟铅笔手感。
class _SketchClockPainter extends CustomPainter {
  _SketchClockPainter({
    required this.ink,
    required this.accent,
    required this.paper,
    required this.time,
    required this.pulse,
  });

  final Color ink;
  final Color accent;
  final Color paper;
  final DateTime time;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 6);
    final radius = size.width * 0.40;
    final fill = Paint()..color = paper.withValues(alpha: 0.92);
    canvas.drawCircle(center, radius, fill);

    // 表盘：三遍微偏移的描边，像用铅笔画了两次
    final body = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.88);
    final ghost = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.24);

    for (var i = 0; i < 3; i++) {
      final jitter = 1.1 - i * 0.9;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius + jitter),
        -math.pi * 0.62 + i * 0.012,
        math.pi * 1.94,
        false,
        i == 0 ? body : ghost,
      );
    }

    // 两只铃铛
    final bell = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.86);
    final leftBell = Path()
      ..moveTo(center.dx - radius * 0.66, center.dy - radius * 0.72)
      ..quadraticBezierTo(
        center.dx - radius * 0.86,
        center.dy - radius * 1.12,
        center.dx - radius * 0.42,
        center.dy - radius * 1.04,
      );
    final rightBell = Path()
      ..moveTo(center.dx + radius * 0.66, center.dy - radius * 0.72)
      ..quadraticBezierTo(
        center.dx + radius * 0.86,
        center.dy - radius * 1.12,
        center.dx + radius * 0.42,
        center.dy - radius * 1.04,
      );
    canvas.drawPath(leftBell, bell);
    canvas.drawPath(rightBell, bell);

    // 支脚
    canvas.drawLine(
      Offset(center.dx - radius * 0.52, center.dy + radius * 0.84),
      Offset(center.dx - radius * 0.74, center.dy + radius * 1.06),
      bell,
    );
    canvas.drawLine(
      Offset(center.dx + radius * 0.52, center.dy + radius * 0.84),
      Offset(center.dx + radius * 0.74, center.dy + radius * 1.06),
      bell,
    );

    // 刻度
    final tick = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.55);
    for (var i = 0; i < 12; i++) {
      final angle = -math.pi / 2 + i * math.pi / 6;
      final outer = radius * 0.86;
      final inner = radius * (i % 3 == 0 ? 0.72 : 0.78);
      canvas.drawLine(
        center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
        center + Offset(math.cos(angle) * outer, math.sin(angle) * outer),
        tick,
      );
    }

    // 指针（按真实时间）
    final hourAngle = -math.pi / 2 + (time.hour % 12 + time.minute / 60) * math.pi / 6;
    final minuteAngle = -math.pi / 2 + time.minute * math.pi / 30;
    final hand = Paint()
      ..strokeWidth = 4.4
      ..strokeCap = StrokeCap.round
      ..color = ink;
    canvas.drawLine(
      center,
      center + Offset(math.cos(hourAngle) * radius * 0.44, math.sin(hourAngle) * radius * 0.44),
      hand,
    );
    final minuteHand = Paint()
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..color = ink.withValues(alpha: 0.9);
    canvas.drawLine(
      center,
      center + Offset(math.cos(minuteAngle) * radius * 0.68, math.sin(minuteAngle) * radius * 0.68),
      minuteHand,
    );
    canvas.drawCircle(center, 4.5, Paint()..color = accent);

    // 呼吸光晕：闹钟在「响」
    canvas.drawCircle(
      center,
      radius * (1.06 + 0.06 * pulse),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent.withValues(alpha: 0.22 + 0.16 * pulse),
    );
  }

  @override
  bool shouldRepaint(covariant _SketchClockPainter old) =>
      old.pulse != pulse || old.time != time || old.ink != ink;
}
