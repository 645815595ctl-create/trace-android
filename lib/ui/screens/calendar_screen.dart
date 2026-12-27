import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show DragStartBehavior;

import '../widgets/drag_select.dart';
import '../widgets/glass_rail.dart';

import 'package:flutter/foundation.dart' show listEquals;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../core/calendar_engine.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/calendar_models.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../../services/calendar_bridge.dart';
import '../shell.dart';
import '../widgets/common.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.active = true});
  final bool active;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with TickerProviderStateMixin {
  DateTime _selected = dateOnly(DateTime.now());
  String _view = '日';
  static const _levels = ['日', '周', '月', '年'];
  final _touches = <int, Offset>{};
  double? _span;
  double _grab = 1;
  double _pull = 0;
  late final _tear = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  late final _blend = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 230),
  );
  String? _target;
  Alignment _anchor = Alignment.center;
  final _gridKey = GlobalKey();
  bool _settling = false;
  void _transition(String target) {
    if (target == _view || _settling) return;
    _anchor = Alignment.center;
    setState(() => _target = target);
    _finish(true);
  }

  Future<void> _finish(bool commit) async {
    if (_settling || _target == null) return;
    _settling = true;
    try {
      await _blend
          .animateTo(
            commit ? 1 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : Duration(
                    milliseconds:
                        (80 + 145 * (commit ? 1 - _blend.value : _blend.value))
                            .round(),
                  ),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
      if (!mounted) return;
      setState(() {
        if (commit) _view = _target!;
        _target = null;
        _settling = false;
      });
      _blend.value = 0;
    } on TickerCanceled {
      return;
    }
  }

  final _labels = <DateTime, String>{};
  String _label(DateTime date) {
    if (_labels.length > 400) _labels.clear();
    return _labels.putIfAbsent(date, () => CalendarAlmanac(date).shortLabel);
  }

  @override
  void dispose() {
    _tear.dispose();
    _blend.dispose();
    super.dispose();
  }

  void _endTouch(PointerEvent event) {
    _touches.remove(event.pointer);
    if (_touches.length < 2 && !_settling && _target != null)
      _finish(event is! PointerCancelEvent && _blend.value >= .42);
  }

  bool _pinched = false;
  void _track(PointerMoveEvent e) {
    if (!_touches.containsKey(e.pointer)) return;
    _touches[e.pointer] = e.localPosition;
    if (_settling || _touches.length != 2 || _span == null || _span! < 1)
      return;
    final ratio =
        (_touches.values.first - _touches.values.last).distance / _span!;
    final delta = ratio < 1 ? (1 - ratio) / .46 : -(ratio - 1) / .62;
    if (delta.abs() < .06 && _target == null) return;
    final i = _levels.indexOf(_view);
    final j = (i + (delta > 0 ? 1 : -1)).clamp(0, 3);
    final target = j == i ? null : _levels[j];
    if (_target != target) setState(() => _target = target);
    _blend.value = target == null ? 0 : delta.abs().clamp(0, 1);
  }

  Widget _level(String view, AppStore store) => RepaintBoundary(
    child: switch (view) {
      '日' => _dayPaper(store),
      '周' => _week(store),
      '月' => _month(store),
      _ => _year(store),
    },
  );
  Widget _layer(String view, AppStore store, bool incoming) {
    final outward =
        _target != null && _levels.indexOf(_target!) < _levels.indexOf(_view);
    return AnimatedBuilder(
      key: ValueKey(view),
      animation: _blend,
      child: _level(view, store),
      builder: (_, child) {
        final t = _target == null ? 0.0 : _blend.value;
        final visible = incoming ? t : 1 - t;
        final shift = outward ? 0.20 : -0.20;
        final scale = MediaQuery.disableAnimationsOf(context)
            ? 1.0
            : (incoming ? 1 - shift * (1 - t) : 1 + shift * t);
        return IgnorePointer(
          ignoring: incoming,
          child: ExcludeSemantics(
            excluding: incoming,
            child: Align(
              alignment: Alignment.topCenter,

              child: Transform.scale(
                scale: scale,
                alignment: _anchor,
                child: Opacity(opacity: visible, child: child),
              ),
            ),
          ),
        );
      },
    );
  }

  bool _importing = false;
  bool _opened = false;

  @override
  void didUpdateWidget(CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _tear.reset();
    if (widget.active && !oldWidget.active) _rememberFirstVisit();
  }

  void _rememberFirstVisit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active) return;
      final store = context.read<AppStore>();
      if (store.settings.lastCalendarDate == null) {
        store.updateSettings(
          store.settings.copy()..lastCalendarDate = dateOnly(DateTime.now()),
        );
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    if (widget.active) _rememberFirstVisit();
    final previous = context.read<AppStore>().settings.lastCalendarDate;
    if (previous != null && previous.isBefore(_selected))
      _selected = DateTime(_selected.year, _selected.month, _selected.day - 1);
  }

  bool _marked(AppStore store, DateTime day) =>
      store.dayRecords.any((r) => r.marks(day)) ||
      (store.settings.birthday != null &&
          CalendarAlmanac.birthdayOn(day, store.settings.birthday!));

  void _move(int direction) => setState(() {
    _selected = switch (_view) {
      '年' => DateTime(_selected.year + direction, _selected.month),
      '月' => DateTime(_selected.year, _selected.month + direction),
      '周' => _selected.add(Duration(days: 7 * direction)),
      _ => _selected.add(Duration(days: direction)),
    };
  });

  void _tearPage() {
    final store = context.read<AppStore>();
    final today = dateOnly(DateTime.now());
    setState(
      () => _selected = DateTime(
        _selected.year,
        _selected.month,
        _selected.day + 1,
      ),
    );
    if (sameDay(_selected, today) && store.settings.lastCalendarDate != today) {
      store.updateSettings(store.settings.copy()..lastCalendarDate = today);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final c = context.colors;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.x4, Gap.x4, Gap.x4, 132),
        child: ContentFrame(
          maxWidth: 800,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('日历', style: context.text.displaySmall)),
                  CircleIconButton(
                    icon: Icons.sync_rounded,
                    tooltip: '导入系统日历',
                    onTap: _importing ? () {} : _importCalendar,
                  ),
                  const SizedBox(width: Gap.x2),
                  CircleIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '记录重要日子',
                    onTap: () => _editRecord(),
                  ),
                ],
              ),
              const SizedBox(height: Gap.x4),
              Row(
                children: [
                  IconButton(
                    tooltip: '上一页',
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => _move(-1),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        '${_selected.year} 年 ${_selected.month} 月',
                        style: context.text.titleMedium,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        setState(() => _selected = dateOnly(DateTime.now())),
                    child: const Text('今天'),
                  ),
                  IconButton(
                    tooltip: '下一页',
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => _move(1),
                  ),
                ],
              ),
              const SizedBox(height: Gap.x2),
              GlassRail(
                height: 44,
                index: _levels.indexOf(_target ?? _view),
                count: _levels.length,
                onSelect: (i) => _transition(_levels[i]),
                labels: (selected) => Row(
                  children: [
                    for (var i = 0; i < _levels.length; i++)
                      Expanded(
                        child: Semantics(
                          selected: i == selected,
                          button: true,
                          child: Pressable(
                            onTap: () => _transition(_levels[i]),
                            child: Center(
                              child: Text(
                                _levels[i],
                                style: context.text.titleSmall?.copyWith(
                                  color: selected == i
                                      ? (context.isDark
                                            ? const Color(0xffffd7ae)
                                            : const Color(0xff803010))
                                      : Color.lerp(c.inkSecondary, c.ink, .55),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.x5),
              Listener(
                key: _gridKey,
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) {
                  if (_touches.isEmpty) _pinched = false;
                  _touches[e.pointer] = e.localPosition;
                  if (_touches.length == 2) {
                    _pinched = true;
                    _tear.reset();
                    final box =
                        _gridKey.currentContext!.findRenderObject()
                            as RenderBox;
                    final point =
                        (_touches.values.first + _touches.values.last) / 2;
                    _anchor = Alignment(
                      (2 * point.dx / box.size.width - 1).clamp(-1, 1),
                      (2 * point.dy / box.size.height - 1).clamp(-1, 1),
                    );
                  }
                  if (_touches.length == 2)
                    _span =
                        (_touches.values.first - _touches.values.last).distance;
                },
                onPointerMove: _track,
                onPointerUp: _endTouch,
                onPointerCancel: _endTouch,
                child: ClipRect(
                  child: _GridBlend(
                    progress: _blend,
                    children: [
                      _layer(_view, store, false),
                      if (_target != null) _layer(_target!, store, true),
                    ],
                  ),
                ),
              ),
              if (_view != '日') _events(store, _selected),
              const SizedBox(height: Gap.x4),
              Row(
                children: [
                  Expanded(
                    child: Text('值得记住的日子', style: context.text.titleMedium),
                  ),
                  TextButton(
                    onPressed: () => _editRecord(),
                    child: const Text('添加'),
                  ),
                ],
              ),
              if (store.dayRecords.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    '纪念日、想坚持的事，都可以从这里开始。',
                    style: context.text.bodyMedium?.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ),
              for (final record in store.dayRecords) _recordTile(store, record),
              if (store.calendarEntries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.x4),
                  child: Text(
                    '已导入 ${store.calendarEntries.length} 条系统日程 · 点击右上角同步可更新',
                    style: context.text.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _paperFeedback() async {
    try {
      await const MethodChannel('com.shiji.trace.experience/diagnostics')
          .invokeMethod<void>('tearPaper');
    } on MissingPluginException {
      // Non-Android previews have no sound service.
    } on PlatformException {
      // Feedback is optional and never delays the gesture.
    }
  }

  Widget _dayPaper(AppStore store) {
    final next = DateTime(_selected.year, _selected.month, _selected.day + 1);
    final current = _selected;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Column(
      children: [
        GestureDetector(
          key: const ValueKey('day-paper'),
          dragStartBehavior: DragStartBehavior.down,
          onVerticalDragStart: (d) {
            if (_tear.isAnimating) return;
            final width = _gridKey.currentContext!.size!.width;
            _grab = (d.localPosition.dx / width).clamp(0.0, 1.0);
            _pull = 0;
          },
          onVerticalDragUpdate: (d) {
            if (_pinched || _tear.isAnimating || _settling) return;
            _pull += d.delta.dy;
            _tear.value = (_pull.abs() / 300).clamp(0, .69);
          },
          onVerticalDragCancel: () {
            if (!_tear.isAnimating) _tear.reverse();
          },
          onVerticalDragEnd: (d) async {
            if (_tear.isAnimating) return;
            final velocity = (d.primaryVelocity ?? 0) * _pull.sign;
            if (_pinched ||
                _settling ||
                _tear.value < .12 ||
                (_tear.value < .28 && velocity < 650)) {
              _tear.animateBack(
                0,
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
              );
              return;
            }
            if (!reduced) _paperFeedback();
            try {
              await _tear
                  .animateTo(
                    1,
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 345),
                    curve: Curves.easeInOutCubic,
                  )
                  .orCancel;
            } on TickerCanceled {
              return;
            }
            if (!mounted) return;
            if (widget.active &&
                _target == null &&
                _view == '日' &&
                _selected == current)
              _tearPage();
            _tear.reset();
          },
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned.fill(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: ExcludeSemantics(
                      child: RepaintBoundary(child: _sheet(store, next)),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _tear,
                child: RepaintBoundary(child: _sheet(store, current)),
                builder: (_, child) {
                  final t = _tear.value;
                  if (reduced || t == 0) return child!;
                  final flight = ((t - .69) / .31).clamp(0.0, 1.0);
                  final hand = 2 * _grab - 1;
                  final fold = _PaperFold(t, _grab, _pull > 0);
                  return ClipRect(
                    child: FractionalTranslation(
                      translation: Offset(
                        hand * flight * .32,
                        _pull.sign * flight * 1.15,
                      ),
                      child: Transform.rotate(
                        angle: hand * _pull.sign * (.06 * t + .24 * flight),
                        child: CustomPaint(
                          foregroundPainter: _PaperBack(fold, context.isDark),
                          child: ClipPath(clipper: fold, child: child),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        _events(store, _selected),
      ],
    );
  }

  Widget _sheet(AppStore store, DateTime date) {
    final c = context.colors;
    final almanac = CalendarAlmanac(date);
    final greeting = CalendarAlmanac.greeting(
      date,
      store.settings.displayName,
      store.settings.birthday,
    );
    return ClipPath(
      key: ValueKey(calendarDayKey(date)),
      clipper: _PaperEdge(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.surface, Color.lerp(c.surface, c.canvas, .42)!],
          ),
        ),
        foregroundDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: c.accent.withValues(alpha: .65), width: 3),
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _BindingHole(),
                const SizedBox(width: 46),
                Text(
                  weekdayLabel(date),
                  style: context.text.titleSmall?.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(width: 46),
                _BindingHole(),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${date.day}',
              style: context.text.displayLarge?.copyWith(
                color: date.weekday >= 6 ? c.accent : c.ink,
                fontSize: 88,
                height: 1.1,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 8),
            Text(almanac.lunarLabel, style: context.text.bodyMedium),
            if (almanac.festivals.isNotEmpty || almanac.solarTerm.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  [
                    ...almanac.festivals,
                    if (almanac.solarTerm.isNotEmpty) almanac.solarTerm,
                  ].join(' · '),
                  style: context.text.titleSmall?.copyWith(color: c.accent),
                ),
              ),

            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(
                greeting ??
                    const [
                      '愿今天，有一刻只属于你。',
                      '慢慢来，也是在往前走。',
                      '愿你遇见一件值得记下的小事。',
                      '给喜欢的事留些时间。',
                      '愿平常的一天也有回甘。',
                      '抬头看看，天光正好。',
                      '愿你今夜安心入眠。',
                    ][date.difference(DateTime(2000)).inDays.abs() % 7],
                textAlign: TextAlign.center,
                style: context.text.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayNumber(
    AppStore store,
    DateTime day, {
    double size = 40,
  }) => CustomPaint(
    painter: _marked(store, day) ? _HandCircle(context.colors.danger) : null,
    child: SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          '${day.day}',
          style: context.text.titleSmall?.copyWith(
            color: sameDay(day, DateTime.now()) ? context.colors.accent : null,
          ),
        ),
      ),
    ),
  );

  Widget _month(AppStore store) {
    final first = DateTime(_selected.year, _selected.month);
    final start = mondayOf(first);
    final last = DateTime(first.year, first.month + 1, 0);
    final count = ((last.day + first.weekday - 1 + 6) ~/ 7) * 7;
    return Column(
      children: [
        Row(
          children: [
            for (final label in kWeekdayLabels)
              Expanded(
                child: Center(
                  child: Text(label, style: context.text.bodySmall),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: .76,
          ),
          itemBuilder: (_, index) {
            final date = start.add(Duration(days: index));
            final currentMonth = date.month == first.month;
            return Opacity(
              opacity: currentMonth ? 1 : .32,
              child: InkWell(
                onTap: () => setState(() => _selected = date),
                child: Column(
                  children: [
                    _dayNumber(store, date, size: 35),
                    Text(
                      _label(date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(fontSize: 10),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _week(AppStore store) {
    final monday = mondayOf(_selected);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
      child: DragSelect(
        count: 7,
        onSelect: (i) => setState(
          () => _selected = DateTime(monday.year, monday.month, monday.day + i),
        ),
        builder: (preview, itemKey) => Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(
                  builder: (_) {
                    final day = DateTime(
                      monday.year,
                      monday.month,
                      monday.day + i,
                    );
                    return InkWell(
                      onTap: () => setState(() => _selected = day),
                      borderRadius: BorderRadius.circular(16),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color:
                              (preview == null
                                  ? sameDay(day, _selected)
                                  : i == preview)
                              ? context.colors.accentSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            Text(kWeekdayLabels[i]),
                            _dayNumber(store, day, size: 32),
                            Text(
                              _label(day),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _year(AppStore store) => LayoutBuilder(
    builder: (context, constraints) => Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (var month = 1; month <= 12; month++)
          SizedBox(
            width: (constraints.maxWidth - 24) / 3,
            child: SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              onTap: () => setState(() {
                _selected = DateTime(_selected.year, month);
                _view = '月';
              }),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$month 月', style: context.text.titleMedium),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final first = DateTime(_selected.year, month);
                      final length = DateTime(first.year, month + 1, 0).day;
                      final marked = [
                        for (var day = 1; day <= length; day++)
                          if (_marked(store, DateTime(first.year, month, day)))
                            day,
                      ];
                      final today = DateTime.now();
                      return Semantics(
                        label: marked.isEmpty ? '' : '重要日 ${marked.join('、')}号',
                        child: SizedBox(
                          width: double.infinity,
                          height: 108,
                          child: CustomPaint(
                            painter: _MiniMonth(
                              offset: first.weekday - 1,
                              count: length,
                              marked: marked,
                              today:
                                  today.year == first.year &&
                                      today.month == month
                                  ? today.day
                                  : 0,
                              ink: context.colors.inkSecondary,
                              accent: context.colors.accent,
                              ring: context.colors.danger,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _events(AppStore store, DateTime day) {
    final events = store.calendarEntries.where((e) => e.occursOn(day));
    final records = store.dayRecords.where((r) => r.marks(day));
    if (events.isEmpty && records.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        for (final record in records)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.circle_outlined, color: context.colors.danger),
            title: Text(record.title),
          ),
        for (final event in events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(event.title),
            subtitle: Text(
              '${event.allDay ? '全天' : '${event.start.hour.toString().padLeft(2, '0')}:${event.start.minute.toString().padLeft(2, '0')}'} · 系统日历${event.source.isEmpty ? '' : ' · ${event.source}'}',
            ),
          ),
      ],
    );
  }

  Widget _recordTile(AppStore store, DayRecord record) {
    final today = dateOnly(DateTime.now());
    final elapsed = record.elapsedDays(today);
    final checked = record.checkedDays.contains(calendarDayKey(today));
    final detail = record.kind == DayRecordKind.habit
        ? '累计 ${record.checkedDayCount} 天 · 连续 ${record.streak(today)} 天'
        : elapsed > 0
        ? '第 $elapsed 天 · 始于 ${ymd(record.date)}'
        : '还有 ${1 - elapsed} 天';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _editRecord(record),
                    child: Text(record.title, style: context.text.titleMedium),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '记录选项',
                  onSelected: (value) =>
                      value == 'edit' ? _editRecord(record) : _delete(record),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('编辑')),
                    const PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
                ),
              ],
            ),
            Text(detail, style: context.text.bodySmall),
            if (record.kind == DayRecordKind.habit)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: PillButton(
                  checked ? '今日已打卡' : '今天打卡',
                  icon: checked ? Icons.check_rounded : Icons.add_rounded,
                  onTap: () => store.checkIn(record.id, today),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _importCalendar() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入系统日历'),
        content: const Text(
          '仅读取设备上已显示日历的近30天及未来一年日程，保存到时迹，不修改系统日历。部分手机的节日装饰不属于系统日程，时迹会另行显示农历节日与节气。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('读取并导入'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _importing = true);
    try {
      final entries = await CalendarBridge.readVisibleCalendars();
      if (!mounted) return;
      final store = context.read<AppStore>();
      store.replaceSystemCalendar(entries);
      await store.flush();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              entries.isEmpty
                  ? '系统日历中没有可读取的日程，节日与节气仍可查看。'
                  : '已导入 ${entries.length} 条系统日程',
            ),
          ),
        );
    } on PlatformException catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? '无法读取系统日历，已有记录不受影响')),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('当前无法导入系统日历，请稍后重试')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _delete(DayRecord record) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这段记录？'),
        content: Text('“${record.title}”及其打卡记录将删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('保留'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (yes == true && mounted)
      context.read<AppStore>().deleteDayRecord(record.id);
  }

  Future<void> _editRecord([DayRecord? record]) => showAppSheet<void>(
    context: context,
    builder: (_) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: _DayEditor(record: record, date: _selected),
    ),
  );
}

class _DayEditor extends StatefulWidget {
  const _DayEditor({this.record, required this.date});
  final DayRecord? record;
  final DateTime date;
  @override
  State<_DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<_DayEditor> {
  late final _title = TextEditingController(text: widget.record?.title ?? '');
  late DateTime _date = widget.record?.date ?? widget.date;
  late DayRecordKind _kind = widget.record?.kind ?? DayRecordKind.important;
  late bool _yearly = widget.record?.yearly ?? false;
  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: widget.record == null ? '记住一个日子' : '编辑记录'),
        TextField(
          controller: _title,
          maxLength: 60,
          decoration: const InputDecoration(labelText: '这一天 / 这件事'),
        ),
        DropdownButtonFormField<DayRecordKind>(
          initialValue: _kind,
          items: [
            for (final kind in DayRecordKind.values)
              DropdownMenuItem(
                value: kind,
                child: Text(switch (kind) {
                  DayRecordKind.important => '重要日',
                  DayRecordKind.anniversary => '纪念日',
                  DayRecordKind.habit => '坚持打卡',
                }),
              ),
          ],
          onChanged: (kind) => setState(() => _kind = kind!),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_kind == DayRecordKind.important ? '日期' : '开始的日子'),
          trailing: Text(ymd(_date)),
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(1900),
              lastDate: DateTime(2100),
            );
            if (date != null && mounted) setState(() => _date = date);
          },
        ),
        if (_kind != DayRecordKind.habit)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('每年标记这一天'),
            value: _yearly,
            onChanged: (value) => setState(() => _yearly = value),
          ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: '保存',
          onTap: () async {
            if (_title.text.trim().isEmpty ||
                (_kind == DayRecordKind.habit &&
                    dateOnly(_date).isAfter(dateOnly(DateTime.now())))) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('请填写名称；打卡开始日期不能在未来')),
              );
              return;
            }
            final store = context.read<AppStore>();
            store.saveDayRecord(
              DayRecord(
                id: widget.record?.id ?? newId('day'),
                title: _title.text.trim(),
                date: dateOnly(_date),
                kind: _kind,
                yearly: _kind != DayRecordKind.habit && _yearly,
                checkedDays: widget.record?.checkedDays,
              ),
            );
            await store.flush();
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    ),
  );
}

class _BindingHole extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: context.colors.line),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [context.colors.lineStrong, context.colors.canvas],
      ),
    ),
  );
}

class _PaperEdge extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - 6);
    for (int i = 160; i >= 0; i--) {
      final x = size.width * i / 160;
      path.lineTo(x, size.height - 4 + .52 * _PaperFold.fray(x));
    }
    return path..close();
  }

  @override
  bool shouldReclip(_PaperEdge oldClipper) => false;
}

class _HandCircle extends CustomPainter {
  const _HandCircle(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i <= 72; i++) {
      final angle = i / 72 * math.pi * 2;
      final x =
          size.width / 2 +
          math.cos(angle) * size.width * (.44 + .015 * math.sin(angle * 3));
      final y =
          size.height / 2 +
          math.sin(angle) * size.height * (.40 + .02 * math.cos(angle * 2));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_HandCircle oldDelegate) => oldDelegate.color != color;
}

// Distances are measured inwards from the edge nearest the pull.
class _PaperFold extends CustomClipper<Path> {
  const _PaperFold(this.progress, this.origin, this.down);
  final double progress;
  final double origin;
  final bool down;

  double lift(Size s, double x) {
    final distance = (x / s.width - origin).abs();
    final sweep = progress.clamp(0.0, .72);
    return s.height * (1.08 * sweep - distance * (.49 - .18 * sweep));
  }

  Offset point(Size s, double x, double d) =>
      Offset(x, down ? d : s.height - d);

  // A fixed pattern stays attached to the sheet as the finger reverses.
  static double fray(double x) =>
      1.2 * math.sin(x * 1.51) +
      1.8 * math.sin(x * .63) +
      3.6 * math.sin(x * .149) * math.sin(x * .052);

  @override
  Path getClip(Size s) {
    final p = Path();
    p.moveTo(0, down ? s.height : 0);
    p.lineTo(s.width, down ? s.height : 0);
    for (int i = 100; i >= 0; i--) {
      final x = s.width * i / 100;
      final edge = point(s, x, math.max(0, lift(s, x)));
      p.lineTo(edge.dx, edge.dy);
    }
    return p..close();
  }

  @override
  bool shouldReclip(_PaperFold old) =>
      progress != old.progress || origin != old.origin || down != old.down;
}

class _PaperBack extends CustomPainter {
  const _PaperBack(this.fold, this.dark);
  final _PaperFold fold;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final curl = <Offset>[];
    final torn = <Offset>[];
    final fibers = Path();
    for (int i = 0; i <= 156; i++) {
      final x = size.width * i / 156;
      final rise = fold.lift(size, x);
      if (rise < 0) continue;
      final binding = (rise / 18).clamp(0.0, 1.0);
      final width = 92 * (1 - math.exp(-rise / 89));
      final grain = _PaperFold.fray(x) * binding;
      final r = fold.point(size, x, rise + width + grain);
      curl.add(fold.point(size, x, rise));
      torn.add(r);
      if (binding > .8 && i % 5 == 1) {
        final tip = fold.point(
          size,
          x + 2 * math.sin(i * 3.1),
          rise + width + grain + 1 + grain.abs(),
        );
        fibers.moveTo(r.dx, r.dy);
        fibers.lineTo(tip.dx, tip.dy);
      }
    }
    if (curl.length < 2) return;
    final band = Path()..addPolygon([...curl, ...torn.reversed], true);
    // Shadows fall on the exposed leaf and the printed face independently.
    canvas.drawShadow(band, const Color(0xAF34271E), 10, true);
    canvas.drawShadow(band, const Color(0x89342921), 3, true);
    final colors = dark
        ? const [
            Color(0xff413b36),
            Color(0xff82796b),
            Color(0xff5d564c),
            Color(0xff494239),
          ]
        : const [
            Color(0xffb7a88e),
            Color(0xfffffcf1),
            Color(0xfff2ead9),
            Color(0xffdfd1b9),
          ];
    canvas.save();
    canvas.clipPath(band);
    // Each side has its own normal when the pull starts near the middle.
    final center = size.width * fold.origin;
    for (final side in [-1, 1]) {
      final x = side == -1 ? 0.0 : size.width;
      if ((x - center).abs() < .01) continue;
      final a = fold.point(size, center, fold.lift(size, center));
      final b = fold.point(size, x, fold.lift(size, x));
      final normal = Offset(-(b.dy - a.dy) / (x - center), 1);
      final end = a + normal * ((fold.down ? 69 : -69) / normal.distance);
      canvas.drawRect(
        Rect.fromLTRB(
          math.min(x, center) - .5,
          -size.height,
          math.max(x, center) + .5,
          2 * size.height,
        ),
        Paint()
          ..shader = ui.Gradient.linear(a, end, colors, const [0, .18, .56, 1]),
      );
    }
    canvas.restore();
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..color = dark ? const Color(0xffaaa18d) : const Color(0xfffffbec)
      ..strokeWidth = 1.45;
    canvas.drawPath(Path()..addPolygon(torn, false), rim);
    canvas.drawPath(fibers, rim..strokeWidth = .65);
  }

  @override
  bool shouldRepaint(_PaperBack old) =>
      fold.shouldReclip(old.fold) || old.dark != dark;
}

class _MiniMonth extends CustomPainter {
  const _MiniMonth({
    required this.offset,
    required this.count,
    required this.marked,
    required this.today,
    required this.ink,
    required this.accent,
    required this.ring,
  });
  final int offset, count, today;
  final List<int> marked;
  final Color ink, accent, ring;
  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 7;
    final text = TextPainter(textDirection: TextDirection.ltr);
    for (var day = 1; day <= count; day++) {
      final slot = day - 1 + offset;
      final x = (slot % 7 + .5) * cell, y = (slot ~/ 7 + .5) * 18;
      if (marked.contains(day)) {
        canvas.save();
        canvas.translate(x - cell / 2, y - 9);
        _HandCircle(ring).paint(canvas, Size(cell, 18));
        canvas.restore();
      }
      text.text = TextSpan(
        text: '$day',
        style: TextStyle(fontSize: 10, color: day == today ? accent : ink),
      );
      text.layout();
      text.paint(canvas, Offset(x - text.width / 2, y - text.height / 2));
    }
    text.dispose();
  }

  @override
  bool shouldRepaint(_MiniMonth old) =>
      old.offset != offset ||
      old.count != count ||
      old.today != today ||
      old.ink != ink ||
      old.accent != accent ||
      old.ring != ring ||
      !listEquals(marked, old.marked);
}

// Keep the section below the calendar on a continuous path between grid heights.
class _GridBlend extends MultiChildRenderObjectWidget {
  const _GridBlend({required this.progress, required super.children});
  final Animation<double> progress;
  @override
  _GridBlendLayout createRenderObject(BuildContext context) =>
      _GridBlendLayout(progress);
  @override
  void updateRenderObject(BuildContext context, _GridBlendLayout renderObject) {
    assert(identical(progress, renderObject.progress));
  }
}

class _GridBlendLayout extends RenderStack {
  _GridBlendLayout(this.progress)
    : super(alignment: Alignment.topCenter, textDirection: TextDirection.ltr);
  final Animation<double> progress;
  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    progress.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    progress.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (childCount == 2) {
      final a = firstChild!.size.height;
      size = constraints.constrain(
        Size(size.width, a + (lastChild!.size.height - a) * progress.value),
      );
    }
  }
}
