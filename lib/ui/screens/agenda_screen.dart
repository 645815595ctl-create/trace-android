import 'settings_sheet.dart';
import '../widgets/drag_select.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../shell.dart';
import '../widgets/common.dart';
import 'composers/reminder_composer.dart';

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  final GlobalKey _coursesPillKey = GlobalKey();
  DateTime _selected = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final sessions = store.engine.sessionsOn(_selected);
    final reminders = store
        .remindersOn(_selected)
        .where((r) => !r.done)
        .toList();
    final doneReminders = store
        .remindersOn(_selected)
        .where((r) => r.done)
        .toList();
    final isToday = sameDay(_selected, DateTime.now());
    final nextSession = store.upcomingSessions.isEmpty
        ? null
        : store.upcomingSessions.first;
    final wide = context.isDesktop && MediaQuery.sizeOf(context).width >= 1180;

    final timeline = <Widget>[
      _Header(
        pillKey: _coursesPillKey,
        selected: _selected,
        sessions: sessions,
        reminders: reminders,
        onBackToToday: isToday
            ? null
            : () => setState(() => _selected = dateOnly(DateTime.now())),
      ),
      const SizedBox(height: Gap.x6),
      _WeekPager(
        selected: _selected,
        onSelect: (d) => setState(() => _selected = d),
        store: store,
      ),
      if (isToday && nextSession != null) ...<Widget>[
        const SizedBox(height: Gap.x6),
        FadeSlideIn(
          delay: 15,
          child: _NextUpCard(session: nextSession, store: store),
        ),
      ],
      const SizedBox(height: Gap.x7),
      FadeSlideIn(
        delay: 45,
        child: _Timeline(
          sessions: sessions,
          reminders: reminders,
          selected: _selected,
          store: store,
          onEditReminder: (r) => openReminderComposer(context, existing: r),
        ),
      ),
      if (doneReminders.isNotEmpty) ...<Widget>[
        const SizedBox(height: Gap.x6),
        _DoneSection(reminders: doneReminders, store: store),
      ],
      const SizedBox(height: Gap.x8),
      if (context.isDesktop)
        Align(
          alignment: Alignment.centerLeft,
          child: PillButton(
            '新建日程',
            icon: Icons.add_rounded,
            variant: PillVariant.accent,
            onTap: () => openReminderComposer(context),
          ),
        ),
    ];

    return SafeArea(
      bottom: false,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: Gap.x5,
            right: Gap.x5,
            top: Gap.x4,
            bottom: context.isDesktop ? Gap.x10 : 132,
          ),
          child: ContentFrame(
            maxWidth: wide ? 1120 : 860,
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: timeline,
                        ),
                      ),
                      const SizedBox(width: Gap.x6),
                      SizedBox(
                        width: 310,
                        child: _DesktopAside(store: store, selected: _selected),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: timeline,
                  ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.selected,
    required this.sessions,
    required this.reminders,
    this.onBackToToday,
    this.pillKey,
  });

  final DateTime selected;
  final List<CourseSession> sessions;
  final List<ReminderItem> reminders;

  /// 已经不在今天时才给「回到本日」，避免多一个没用的按钮。
  final VoidCallback? onBackToToday;

  /// 「N 节课」胶囊的 anchor，气泡要贴着它长出来。
  final GlobalKey? pillKey;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = context.watch<AppStore>();
    final summary = reminders.isEmpty
        ? (sessions.isEmpty ? '今天没有安排，留白也很好' : '今天没有待办，留白也很好')
        : '${reminders.length} 件事';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Gap.x3,
                runSpacing: Gap.x2,
                children: <Widget>[
                  Text(
                    '${ymd(selected)}   ${weekdayLabel(selected)}',
                    style: context.text.labelMedium?.copyWith(
                      color: c.inkTertiary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  _WeekBadge(
                    week: weekNumberOf(selected, store.settings.semesterStart),
                  ),
                ],
              ),
              const SizedBox(height: Gap.x3),
              Text(
                '${greeting(DateTime.now().hour)}，${store.settings.displayName.isEmpty ? '同学' : store.settings.displayName}',
                style: context.text.displaySmall?.copyWith(
                  fontSize: context.isCompact ? 26 : 30,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  if (sessions.isNotEmpty) ...<Widget>[
                    Pressable(
                      key: pillKey,
                      onTap: () {
                        final box =
                            pillKey?.currentContext?.findRenderObject()
                                as RenderBox?;
                        final anchor = box == null
                            ? null
                            : (box.localToGlobal(Offset.zero) & box.size);
                        _showCoursesBubble(context, sessions, anchor: anchor);
                      },
                      borderRadius: 999,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceSunken,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.calendar_view_week_rounded,
                              size: 12,
                              color: c.inkTertiary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${sessions.length} 节课',
                              style: context.text.labelSmall?.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.x2),
                  ],
                  Flexible(child:Text(summary, style: context.text.bodySmall)),
                ],
              ),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(children: [
            CircleIconButton(icon: Icons.settings_outlined, tooltip: '设置',
              onTap: () => showSettingsSheet(context)),
            const SizedBox(width: 6),
            CircleIconButton(icon: Icons.add_rounded, tooltip: '新建日程',
              onTap: () => openReminderComposer(context)),
          ]),
          if (onBackToToday != null) ...<Widget>[
              AnimatedSize(
                duration: Motion.base,
                curve: Motion.standard,
                child: PillButton(
                  '回到今天',
                  icon: Icons.undo_rounded,
                  variant: PillVariant.tonal,
                  dense: true,
                  onTap: onBackToToday!,
                ),
              ),
              const SizedBox(width: Gap.x2),
            ],

            const SizedBox(width: Gap.x2),
          ],
        ),
      ],
    );
  }
}

class _WeekBadge extends StatelessWidget {
  const _WeekBadge({required this.week});

  final int week;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.sageSoft,
        borderRadius: BorderRadius.circular(Radii.chip),
      ),
      child: Text(
        semesterWeekLabel(week, context.watch<AppStore>().settings),
        style: context.text.labelMedium?.copyWith(
          color: c.sage,
          fontSize: 10.5,
          height: 1.25,
        ),
      ),
    );
  }
}

class _WeekPager extends StatefulWidget {
  const _WeekPager({
    required this.selected,
    required this.onSelect,
    required this.store,
  });

  final DateTime selected;
  final ValueChanged<DateTime> onSelect;
  final AppStore store;

  @override
  State<_WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<_WeekPager> {
  // 以「本周」为基准页，向前后可翻一年。
  static const int _anchor = 52;
  late final PageController _controller = PageController(initialPage: _anchor);

  DateTime get _baseMonday => mondayOf(DateTime.now());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 28,
      child: SizedBox(
        height: 92,
        child: PageView.builder(
          controller: _controller,
          itemCount: _anchor * 2 + 1,
          onPageChanged: (page) {
            final monday = _baseMonday.add(
              Duration(days: (page - _anchor) * 7),
            );
            // 翻到哪一周，就选中同一天：保持“周几”不变，谁都不迷失。
            widget.onSelect(
              monday.add(Duration(days: widget.selected.weekday - 1)),
            );
          },
          itemBuilder: (context, page) {
            final monday = _baseMonday.add(
              Duration(days: (page - _anchor) * 7),
            );
            final days = List<DateTime>.generate(
              7,
              (i) => monday.add(Duration(days: i)),
            );
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: DragSelect(count:days.length,onSelect:(i)=>widget.onSelect(days[i]),builder:(preview,itemKey)=>Row(
                children: <Widget>[
                  for (var i = 0; i < days.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: i == days.length - 1 ? 0 : 4,
                        ),
                        child: _DayCell(
                          day: days[i],
                          active: preview==null?sameDay(days[i], widget.selected):preview==i,
                          isToday: sameDay(days[i], DateTime.now()),
                          hasCourse: widget.store.engine
                              .sessionsOn(days[i])
                              .isNotEmpty,
                          hasReminder: widget.store
                              .remindersOn(days[i])
                              .any((r) => !r.done),
                          onTap: () => widget.onSelect(days[i]),
                        ),
                      ),
                    ),
                ],
              )),
            );
          },
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.active,
    required this.isToday,
    required this.hasCourse,
    required this.hasReminder,
    required this.onTap,
  });

  final DateTime day;
  final bool active;
  final bool isToday;
  final bool hasCourse;
  final bool hasReminder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // 今天永远是实色，扫一眼就能定位；选中的其他日期只描一圈边，
    // 这样「今天」和「当前选中」不会互相冒充。
    final solid = isToday;
    final outlined = active && !isToday;
    final fg = solid ? c.accentInk : (outlined ? c.accent : c.ink);
    return Pressable(
      onTap: onTap,
      borderRadius: 14,
      scale: 0.94,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fast,
        curve: Motion.standard,
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: solid
              ? c.accent
              : outlined
              ? c.accent.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: solid ? [BoxShadow(color:c.accent.withValues(alpha:.17),
            offset:const Offset(0,3),blurRadius:6)] : null,
          border: outlined ? Border.all(color: c.accent, width: 1.4) : null,
        ),
        child: Column(
          children: <Widget>[
            Text(
              weekdayLabel(day).replaceAll('周', ''),
              style: context.text.labelMedium?.copyWith(
                color: solid
                    ? c.accentInk.withValues(alpha: 0.75)
                    : (outlined ? c.accent : c.inkTertiary),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${day.day}',
              style: context.text.titleLarge?.copyWith(
                color: fg,
                fontSize: 16,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (hasCourse)
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: solid
                          ? c.accentInk.withValues(alpha: 0.85)
                          : (outlined ? c.accent : c.accent),
                      shape: BoxShape.circle,
                    ),
                  ),
                if (hasCourse && hasReminder) const SizedBox(width: 3),
                if (hasReminder)
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: solid
                          ? c.accentInk.withValues(alpha: 0.5)
                          : c.inkTertiary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NextUpCard extends StatelessWidget {
  const _NextUpCard({required this.session, required this.store});

  final CourseSession session;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final until = session.start.difference(now);
    final isOngoing = session.start.isBefore(now) && session.end.isAfter(now);
    final color = c.subjectForeground(session.course.colorIndex);
    final bg = c.subjectBackground(session.course.colorIndex);

    return Container(
      padding: const EdgeInsets.all(Gap.x5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,end:Alignment.topRight,
          colors: [c.surface,Color.lerp(c.surface,bg,.78)!]),
        borderRadius: BorderRadius.circular(Radii.hero),
        border: Border.all(color: c.surfaceElevated.withValues(alpha:.86)),
        boxShadow: [BoxShadow(color: color.withValues(alpha:.08),offset: const Offset(0,4),blurRadius:16)],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  isOngoing
                      ? '进行中'
                      : (sameDay(session.date, now)
                            ? (until.inHours >= 1
                                  ? '${until.inHours}'
                                  : '${until.inMinutes}')
                            : weekdayLabel(session.date)),
                  style: context.text.headlineSmall?.copyWith(
                    color: color,
                    height: 1.1,
                    fontSize: isOngoing || !sameDay(session.date, now)
                        ? 13
                        : 18,
                  ),
                ),
                if (!isOngoing)
                  Text(
                    sameDay(session.date, now)
                        ? (until.inHours >= 1 ? '小时后' : '分钟后')
                        : '上课',
                    style: context.text.labelSmall?.copyWith(
                      color: color,
                      fontSize: 9,
                      letterSpacing: 0.5,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Gap.x4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      sameDay(session.date, now)
                          ? '下一节'
                          : '下一节 · ${relativeDay(session.date)}',
                      style: context.text.labelSmall?.copyWith(
                        color: c.inkTertiary,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  session.course.name,
                  style: context.text.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${courseTimeLabel(session.course.startSection, session.course.endSection)} · ${session.course.room}',
                  style: context.text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (session.isAdjusted)
            TagChip('调休', color: c.gold, background: c.goldSoft)
          else
            Icon(Icons.chevron_right_rounded, color: c.inkTertiary),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.sessions,
    required this.reminders,
    required this.selected,
    required this.store,
    required this.onEditReminder,
  });

  final List<CourseSession> sessions;
  final List<ReminderItem> reminders;
  final DateTime selected;
  final AppStore store;
  final ValueChanged<ReminderItem> onEditReminder;

  @override
  Widget build(BuildContext context) {
    // 课程不再进时间线：它们是背景信息，收进头部的「N 节课」气泡里。
    final entries = <_Entry>[
      for (final r in reminders) _Entry(reminder: r, at: r.dueAt),
    ]..sort((a, b) => a.at.compareTo(b.at));

    final groups = <String, List<_Entry>>{};
    for (final e in entries) {
      final hour = e.at.hour;
      final label = hour < 12 ? '上午' : (hour < 18 ? '下午' : '晚上');
      groups.putIfAbsent(label, () => <_Entry>[]).add(e);
    }

    if (entries.isEmpty) {
      return SurfaceCard(
        padding: const EdgeInsets.symmetric(
          vertical: Gap.x8,
          horizontal: Gap.x6,
        ),
        child: EmptyState(
          title: sameDay(selected, DateTime.now()) ? '今天空着' : '这天没有安排',
          message: '给自己留一点空白，或者记下想做的一件事。',
          icon: Icons.wb_sunny_outlined,
          action: PillButton(
            '写一件事',
            icon: Icons.add_rounded,
            variant: PillVariant.tonal,
            onTap: () => openReminderComposer(context, initialDate: selected),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final group in groups.entries) ...<Widget>[
          SectionLabel(group.key),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: <Widget>[
                for (var i = 0; i < group.value.length; i++)
                  if (group.value[i].session != null)
                    const SizedBox.shrink()
                  else
                    _CompletingRow(
                      store: store,
                      reminder: group.value[i].reminder,
                      builder: (animation, onComplete) => _AgendaRow(
                        entry: group.value[i],
                        store: store,
                        onEditReminder: onEditReminder,
                        isLast: i == group.value.length - 1,
                        completion: animation,
                        onComplete: onComplete,
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: Gap.x5),
        ],
      ],
    );
  }
}

/// 勾选完成的小动效：先划掉、往上飘一点、淡出，再真正写进 store。
class _CompletingRow extends StatefulWidget {
  const _CompletingRow({
    required this.store,
    required this.reminder,
    required this.builder,
  });

  final AppStore store;
  final ReminderItem? reminder;
  final Widget Function(Animation<double> animation, VoidCallback onComplete)
  builder;

  @override
  State<_CompletingRow> createState() => _CompletingRowState();
}

class _CompletingRowState extends State<_CompletingRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  Future<void> _complete() async {
    final reminder = widget.reminder;
    if (reminder == null) return;
    if (reminder.done) {
      widget.store.toggleReminder(reminder.id);
      return;
    }
    await _controller.forward();
    widget.store.toggleReminder(reminder.id);
    _controller.reset();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(_controller, _complete),
    );
  }
}

class _Entry {
  _Entry({this.session, this.reminder, required this.at});
  final CourseSession? session;
  final ReminderItem? reminder;
  final DateTime at;
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({
    this.completion,
    this.onComplete,
    required this.entry,
    required this.store,
    required this.onEditReminder,
    required this.isLast,
  });

  final _Entry entry;
  final AppStore store;
  final ValueChanged<ReminderItem> onEditReminder;
  final bool isLast;
  final Animation<double>? completion;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final session = entry.session;
    final reminder = entry.reminder;

    final accent = session != null
        ? c.subjectForeground(session.course.colorIndex)
        : (reminder?.priority == 3
              ? c.danger
              : reminder?.priority == 2
              ? c.gold
              : c.inkTertiary);

    final title = session?.course.name ?? reminder!.title;
    // completion：勾选完成时的进度（0→1），用来做「划掉、上移、淡出」。
    final t = completion?.value ?? 0;
    final struck = (reminder?.done ?? false) || t > 0.3;
    final meta = session != null
        ? '${session.course.room} · ${courseTimeLabel(session.course.startSection, session.course.endSection)}'
              '${session.course.teacher.isEmpty ? '' : ' · ${session.course.teacher}'}'
        : <String>[
            if (reminder!.notes.isNotEmpty) reminder.notes,
            if (reminder.repeat != RepeatKind.none) reminder.repeat.label,
            if (reminder.remindBeforeMinutes > 0)
              '提前 ${reminder.remindBeforeMinutes} 分钟提醒',
          ].join(' · ');

    return Opacity(
      opacity: 1 - 0.92 * t,
      child: Transform.translate(
        offset: Offset(0, -8 * t),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (session != null) {
              showSessionSheet(context, session, store);
            } else {
              onEditReminder(reminder!);
            }
          },
          child: Padding(
            padding: EdgeInsets.only(
              left: Gap.x5,
              right: Gap.x4,
              top: Gap.x3,
              bottom: isLast ? Gap.x3 : Gap.x3,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 46,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        hm(entry.at),
                        style: context.text.titleMedium?.copyWith(
                          fontSize: 13.5,
                          height: 1.2,
                          color: reminder != null && reminder.done
                              ? c.inkTertiary
                              : c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        session != null
                            ? sectionRangeLabel(
                                session.course.startSection,
                                session.course.endSection,
                              ).replaceAll('第 ', '').replaceAll(' 节', '')
                            : (reminder!.allDay ? '全天' : ''),
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                          fontSize: 9.5,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 2,
                  height: 26,
                  margin: const EdgeInsets.only(right: Gap.x3, top: 4),
                  decoration: BoxDecoration(
                    color: session != null
                        ? accent.withValues(alpha: 0.7)
                        : c.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (reminder != null)
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.x3, top: 2),
                    child: _CheckDot(
                      done: reminder.done,
                      accent: accent,
                      onTap:
                          onComplete ?? () => store.toggleReminder(reminder.id),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              title,
                              style: context.text.titleMedium?.copyWith(
                                height: 1.3,
                                decoration: struck
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: c.inkTertiary,
                                decorationThickness: 1.4,
                                color: struck ? c.inkTertiary : c.ink,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (session != null)
                            TagChip(
                              session.isAdjusted ? '调休课' : '课程',
                              color: accent,
                              background: c.subjectBackground(
                                session.course.colorIndex,
                              ),
                            ),
                        ],
                      ),
                      if (meta.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          meta,
                          style: context.text.bodySmall?.copyWith(
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (session != null)
                  Padding(
                    padding: const EdgeInsets.only(left: Gap.x2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: c.inkTertiary,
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

class _CheckDot extends StatelessWidget {
  const _CheckDot({
    required this.done,
    required this.accent,
    required this.onTap,
  });

  final bool done;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: Motion.fast,
        width: 21,
        height: 21,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? accent.withValues(alpha: 0.15) : Colors.transparent,
          border: Border.all(
            color: done ? accent.withValues(alpha: 0.5) : c.lineStrong,
            width: 1.6,
          ),
        ),
        child: done ? Icon(Icons.check_rounded, size: 13, color: accent) : null,
      ),
    );
  }
}

class _DoneSection extends StatelessWidget {
  const _DoneSection({required this.reminders, required this.store});

  final List<ReminderItem> reminders;
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: Gap.x2),
        shape: const Border(),
        leading: Icon(
          Icons.check_circle_outline_rounded,
          size: 18,
          color: c.inkTertiary,
        ),
        title: Text(
          '已完成 · ${reminders.length}',
          style: context.text.labelLarge?.copyWith(
            color: c.inkTertiary,
            fontSize: 13,
          ),
        ),
        iconColor: c.inkTertiary,
        collapsedIconColor: c.inkTertiary,
        children: <Widget>[
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: <Widget>[
                for (final r in reminders)
                  ListTile(
                    dense: true,
                    onTap: () => store.toggleReminder(r.id),
                    leading: Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: c.sage,
                    ),
                    title: Text(
                      r.title,
                      style: context.text.bodyMedium?.copyWith(
                        color: c.inkTertiary,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    trailing: Text(
                      hm(r.dueAt),
                      style: context.text.labelMedium?.copyWith(
                        color: c.inkTertiary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showSessionSheet(
  BuildContext context,
  CourseSession session,
  AppStore store,
) {
  return showAppSheet(
    context: context,
    builder: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SheetHandle(),
        SheetHeader(
          title: session.course.name,
          subtitle: '${weekdayLabel(session.date)} · ${md(session.date)}',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _InfoRow(
                icon: Icons.schedule_rounded,
                label: courseTimeLabel(
                  session.course.startSection,
                  session.course.endSection,
                ),
              ),
              _InfoRow(
                icon: Icons.place_outlined,
                label: session.course.room.isEmpty
                    ? '地点待定'
                    : session.course.room,
              ),
              _InfoRow(
                icon: Icons.person_outline_rounded,
                label: session.course.teacher.isEmpty
                    ? '教师待定'
                    : session.course.teacher,
              ),
              _InfoRow(
                icon: Icons.calendar_month_outlined,
                label: session.course.weeksLabel,
              ),
              _InfoRow(
                icon: Icons.notifications_none_rounded,
                label: '课前 ${session.course.remindBeforeMinutes} 分钟提醒',
              ),
              if (session.isAdjusted)
                _InfoRow(
                  icon: Icons.swap_horiz_rounded,
                  label: session.overrideLabel,
                ),
              const SizedBox(height: Gap.x4),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
          child: Row(
            children: <Widget>[
              Expanded(
                child: PillButton(
                  '编辑课程',
                  icon: Icons.edit_outlined,
                  variant: PillVariant.tonal,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: Gap.x3),
              Expanded(
                child: PillButton(
                  '关闭',
                  variant: PillVariant.solid,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 17, color: c.inkTertiary),
          const SizedBox(width: Gap.x3),
          Expanded(child: Text(label, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}

/// The right-hand column that only appears on a wide window. It turns the empty
/// space next to the timeline into a quiet "today at a glance" board.
class _DesktopAside extends StatelessWidget {
  const _DesktopAside({required this.store, required this.selected});

  final AppStore store;
  final DateTime selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final week = store.currentWeek;
    final isOdd = week.isOdd;
    final sessions = store.engine.sessionsOn(selected);
    final pending = store.remindersOn(selected).where((r) => !r.done).length;
    final upcoming = store.upcomingSessions.take(3).toList();
    final moments = store.moments.take(2).toList();

    return Padding(
      padding: const EdgeInsets.only(top: Gap.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SurfaceCard(
            padding: const EdgeInsets.all(Gap.x5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '${selected.day}',
                  style: context.text.displayLarge?.copyWith(
                    fontSize: 44,
                    height: 0.95,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(width: Gap.x3),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${selected.month} 月 · ${weekdayLabel(selected)}',
                        style: context.text.bodySmall?.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '第 $week 周 · ${isOdd ? '单周' : '双周'}',
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.x4),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(
              horizontal: Gap.x5,
              vertical: Gap.x4,
            ),
            child: Column(
              children: <Widget>[
                _AsideStat(label: '今日课程', value: '${sessions.length} 节'),
                const SizedBox(height: Gap.x3),
                _AsideStat(label: '待办', value: '$pending 件'),
                const SizedBox(height: Gap.x3),
                _AsideStat(label: '连续记录', value: '${store.streakDays} 天'),
              ],
            ),
          ),
          const SizedBox(height: Gap.x6),
          const SectionLabel('接下来'),
          if (upcoming.isEmpty)
            Text(
              '暂无安排',
              style: context.text.bodySmall?.copyWith(color: c.inkTertiary),
            )
          else
            for (final session in upcoming)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.x2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 44,
                      child: Text(
                        hm(session.start),
                        style: context.text.labelMedium?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            session.course.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (session.course.room.isNotEmpty)
                            Text(
                              '${relativeDay(session.date)} · ${session.course.room}',
                              style: context.text.labelSmall?.copyWith(
                                color: c.inkTertiary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: Gap.x5),
          const SectionLabel('最近想法'),
          if (moments.isEmpty)
            Text(
              '还没有记录',
              style: context.text.bodySmall?.copyWith(color: c.inkTertiary),
            )
          else
            for (final moment in moments)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          friendlyTime(moment.createdAt),
                          style: context.text.labelSmall?.copyWith(
                            color: c.inkTertiary,
                          ),
                        ),
                        if (moment.mood.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Text(
                            moodById(moment.mood)?.emoji ?? '',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      moment.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: c.inkSecondary,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: Gap.x4),
          Text(
            '记录时间，也记录你',
            style: context.text.labelSmall?.copyWith(
              color: c.inkTertiary,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _AsideStat extends StatelessWidget {
  const _AsideStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: <Widget>[
        Text(
          label,
          style: context.text.bodySmall?.copyWith(color: c.inkSecondary),
        ),
        const Spacer(),
        Text(
          value,
          style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}

/// 日程页里的课程「细线」：课程不该和待办抢版面，
/// 用一行小字带过，点一下仍然能看到完整信息。
class _CourseLine extends StatelessWidget {
  const _CourseLine({required this.session, required this.isLast});

  final CourseSession session;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = c.subjectForeground(session.course.colorIndex);
    final store = context.read<AppStore>();
    return Pressable(
      onTap: () => showSessionSheet(context, session, store),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Gap.x4, 5, Gap.x4, 5),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : Border(
                  bottom: BorderSide(color: c.line.withValues(alpha: 0.35)),
                ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 3,
              height: 15,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: Gap.x2),
            SizedBox(
              width: 40,
              child: Text(
                hm(session.start),
                style: context.text.labelSmall?.copyWith(
                  color: c.inkTertiary,
                  fontSize: 11,
                ),
              ),
            ),
            Expanded(
              child: Text(
                session.course.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: c.inkSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
            if (session.course.room.isNotEmpty) ...<Widget>[
              const SizedBox(width: Gap.x2),
              Text(
                session.course.room,
                style: context.text.labelSmall?.copyWith(
                  color: c.inkTertiary,
                  fontSize: 10.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 「N 节课」气泡：从这枚小胶囊里「长」出来，带一个小尖角指着它。
Future<void> _showCoursesBubble(
  BuildContext context,
  List<CourseSession> sessions, {
  Rect? anchor,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '课程',
    barrierColor: Colors.black.withValues(alpha: 0.12),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, _, __) => const SizedBox.shrink(),
    transitionBuilder: (context, animation, _, __) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      final media = MediaQuery.of(context);
      final width = (media.size.width - Gap.x6 * 2)
          .clamp(0.0, 440.0)
          .toDouble();
      final left = anchor == null
          ? (media.size.width - width) / 2
          : anchor.left.clamp(Gap.x3, media.size.width - width - Gap.x3);
      final top = anchor == null ? media.padding.top + 120 : anchor.bottom + 9;
      final tailX = anchor == null
          ? width / 2 - 7
          : (anchor.center.dx - left - 7).clamp(16.0, width - 30.0);
      final scaleOriginX = ((tailX + 7) / width) * 2 - 1;

      return Stack(
        children: <Widget>[
          Positioned(
            left: left.toDouble(),
            top: top,
            width: width,
            child: FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.9, end: 1).animate(curved),
                alignment: Alignment(scaleOriginX, -1),
                child: _CoursesBubble(sessions: sessions, tailX: tailX),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _CoursesBubble extends StatelessWidget {
  const _CoursesBubble({required this.sessions, this.tailX});

  final List<CourseSession> sessions;

  /// 小尖角的横向位置（相对于卡片左边缘）。
  final double? tailX;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = context.read<AppStore>();
    final card = Container(
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.line),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.16),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < sessions.length; i++)
            Pressable(
              onTap: () {
                Navigator.of(context).pop();
                showSessionSheet(context, sessions[i], store);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.x3,
                  vertical: 9,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                        color: c
                            .subjectForeground(sessions[i].course.colorIndex)
                            .withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: Gap.x3),
                    SizedBox(
                      width: 44,
                      child: Text(
                        hm(sessions[i].start),
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        sessions[i].course.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: c.ink,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (sessions[i].course.room.isNotEmpty)
                      Text(
                        sessions[i].course.room,
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    // 指向小胶囊的尖角：与卡片同底色、同描边，视觉上连成一体。
    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (tailX != null)
            Padding(
              padding: EdgeInsets.only(left: tailX!),
              child: Transform.translate(
                offset: const Offset(0, 7),
                child: Transform.rotate(
                  angle: 0.7854,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: c.canvas,
                      border: Border(
                        left: BorderSide(color: c.line),
                        top: BorderSide(color: c.line),
                      ),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ),
              ),
            ),
          card,
        ],
      ),
    );
  }
}
