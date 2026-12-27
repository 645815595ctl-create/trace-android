import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/schedule.dart';
import '../../data/store.dart';
import '../shell.dart';
import '../widgets/common.dart';
import '../widgets/dissolve.dart';
import 'composers/moment_composer.dart';

/// 想法：平时就是一条一条的时间线。
/// 当你一路往下翻、翻得足够深，它会把更早的内容顺手折叠成 周 / 月 / 年 三档，
/// 点开任意一档又可以在原地丝滑展开。

class MomentsScreen extends StatefulWidget {
  const MomentsScreen({super.key});

  @override
  State<MomentsScreen> createState() => _MomentsScreenState();
}

class _MomentsScreenState extends State<MomentsScreen> {
  final ScrollController _scroll = ScrollController();
  final Set<String> _expanded = <String>{};

  /// 累计向下滑动的距离（向上滑会回退），用来决定折叠深度。
  double _travelled = 0;
  double _lastOffset = 0;
  int _level = 0;

  /// 刚折叠过就先别急着再折一次：内容会突然变短，手指下的那一格会跑掉，
  /// 用户会以为「点不开」。
  DateTime _levelChangedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// 有文件夹被展开时冻结折叠 —— 正在翻旧记录，不该被继续折叠打断。
  bool get _frozen => _expanded.isNotEmpty;

  static const List<double> _thresholds = <double>[700, 1600, 2800];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    // 折叠已改为固定结构（最近 12 条常显 + 更早的按周/月/年归档），
    // 不再根据滚动距离动态改写列表，避免「滑不动 / 文件夹点不开」这类
    // 由内容高度突变引起的问题。
    if (true) return;
    // ignore: dead_code
    final offset = _scroll.offset;
    final delta = offset - _lastOffset;
    _lastOffset = offset;
    if (offset <= 0) {
      // 回到顶部才算「重新开始」，这时才允许把折叠全部展开。
      if (_travelled != 0 || _level != 0) {
        _travelled = 0;
        if (!_frozen) {
          setState(() => _level = 0);
        }
      }
      return;
    }
    if (delta == 0) return;
    // 只累加、不重建：滑动过程中每帧都 setState 会让整页卡片重新 build，
    // 手感会变成「滑不动」。
    _travelled = (_travelled + delta).clamp(0.0, double.infinity);
    var level = 0;
    for (var i = 0; i < _thresholds.length; i++) {
      if (_travelled >= _thresholds[i]) level = i + 1;
    }
    if (level == _level) return;
    if (_frozen && level > _level) return;
    final since = DateTime.now().difference(_levelChangedAt).inMilliseconds;
    if (level > _level && since < 320) return;
    _levelChangedAt = DateTime.now();
    setState(() => _level = level);
    // 折叠后内容会变短，把滚动位置收回到合法范围内，避免「卡在半空」。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (_scroll.offset > max) {
        _scroll.jumpTo(max);
      }
      _lastOffset = _scroll.offset;
    });
  }

  void _toggleFolder(String key) {
    _levelChangedAt = DateTime.now();
    setState(() {
      if (!_expanded.remove(key)) _expanded.add(key);
    });
  }

  void _expandAll() {
    setState(() {
      _travelled = 0;
      _level = 0;
      _expanded.clear();
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: Motion.slow, curve: Motion.expressive);
    }
  }

  int get _flatCount => switch (_level) {
    0 => 1 << 30,
    1 => 12,
    2 => 8,
    _ => 6,
  };

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final moments = store.sortedMoments;
    final c = context.colors;
    // 最近 12 条直接铺开，更早的按 周 / 月 / 年 归到下面的文件夹里。
    // 固定切分（不再随滚动变化）—— 列表高度稳定，滑动和点击都不会被打断。
    const int visibleCount = 12;
    final flat = moments.take(visibleCount).toList();
    final tail = moments.skip(visibleCount).toList();

    return SafeArea(
      bottom: false,
      child: Scrollbar(
        controller: _scroll,
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(
            Gap.x6,
            Gap.x4,
            Gap.x6,
            context.isDesktop ? Gap.x12 : 140,
          ),
          children: <Widget>[
            Center(
              child: ContentFrame(
                maxWidth: 720,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _Header(
                      total: moments.length,
                      streak: store.streakDays,
                      onAdd: () => openMomentComposer(context),
                    ),
                    const SizedBox(height: Gap.x5),
                    if (moments.isEmpty)
                      EmptyState(
                        title: '还没有记录',
                        message: '写下一句话，它就留在这里了。',
                        icon: Icons.edit_note_rounded,
                        action: PillButton(
                          '记录此刻',
                          icon: Icons.add_rounded,
                          variant: PillVariant.solid,
                          onTap: () => openMomentComposer(context),
                        ),
                      )
                    else ...<Widget>[
                      AnimatedSize(
                        duration: Motion.slow,
                        curve: Motion.expressive,
                        alignment: Alignment.topCenter,
                        child: _MomentFeed(
                          flat: flat,
                          level: _level,
                          expanded: _expanded,
                          onToggle: (key) => _toggleFolder(key),
                        ),
                      ),
                      if (tail.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Gap.x2),
                          // 这里原来用 AnimatedSwitcher + SizeTransition 做过渡，
                          // 但折叠档位连续变化时旧子树会被压成 0 高度并卡住，
                          // 表现就是「文件夹看不见也点不开、滑到底就没内容了」。
                          child: KeyedSubtree(
                            key: ValueKey<String>('tail-$_level'),
                            child: _ArchiveTail(
                              tail: tail,
                              level: _level,
                              expanded: _expanded,
                              onToggle: (key) => _toggleFolder(key),
                            ),
                          ),
                        ),

                      const SizedBox(height: Gap.x6),
                      Center(
                        child: Text(
                          '— 已经是最早的一条了 —',
                          style: context.text.labelSmall?.copyWith(
                            color: c.inkTertiary,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.total,
    required this.streak,
    required this.onAdd,
  });

  final int total;
  final int streak;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('想法', style: context.text.displaySmall),
                  const SizedBox(height: 6),
                  Text(
                    total == 0 ? '记录你的每一天' : '已记录 $total 条 · 连续 $streak 天',
                    style: context.text.bodyMedium?.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            CircleIconButton(
              icon: Icons.add_rounded,
              onTap: onAdd,
              tooltip: '记录此刻',
            ),
            const SizedBox(width: Gap.x2),
          ],
        ),

      ],
    );
  }
}

/// 未折叠的时间线：按天分组，每条都是等高预览卡。
class _MomentFeed extends StatelessWidget {
  const _MomentFeed({
    required this.flat,
    required this.level,
    required this.expanded,
    required this.onToggle,
  });

  final List<Moment> flat;
  final int level;
  final Set<String> expanded;
  final void Function(String key) onToggle;

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<Moment>>{};
    for (final moment in flat) {
      groups
          .putIfAbsent(dateOnly(moment.createdAt), () => <Moment>[])
          .add(moment);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < days.length; i++) ...<Widget>[
          SectionLabel(_dayLabel(days[i])),
          for (final moment in groups[days[i]]!)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.x3),
              child: MomentPreviewCard(moment: moment),
            ),
        ],
      ],
    );
  }
}

/// 折叠后的早期想法：按当前档位（周/月/年）分组。
class _ArchiveTail extends StatelessWidget {
  const _ArchiveTail({
    required this.tail,
    required this.level,
    required this.expanded,
    required this.onToggle,
  });

  final List<Moment> tail;
  final int level;
  final Set<String> expanded;
  final void Function(String key) onToggle;

  @override
  Widget build(BuildContext context) {
    final buckets = <String, List<Moment>>{};
    final titles = <String, String>{};
    final order = <String>[];
    for (final moment in tail) {
      final key = _bucketKey(moment.createdAt);
      if (!buckets.containsKey(key)) {
        buckets[key] = <Moment>[];
        titles[key] = _bucketTitle(moment.createdAt);
        order.add(key);
      }
      buckets[key]!.add(moment);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final key in order)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.x3),
            child: _FolderTile(
              label: titles[key]!,
              moments: buckets[key]!,
              expanded: expanded.contains(key),
              onTap: () => onToggle(key),
            ),
          ),
      ],
    );
  }

  String _bucketKey(DateTime date) => switch (level) {
    1 => 'w-${mondayOf(date).toIso8601String()}',
    2 => 'm-${date.year}-${date.month}',
    _ => 'y-${date.year}',
  };

  String _bucketTitle(DateTime date) => switch (level) {
    1 =>
      '${md(mondayOf(date))} — ${md(mondayOf(date).add(const Duration(days: 6)))}',
    2 => '${date.year} 年 ${date.month} 月',
    _ => '${date.year} 年',
  };
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.label,
    required this.moments,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final List<Moment> moments;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final days = moments.map((m) => dateOnly(m.createdAt)).toSet().length;
    return Column(
      children: <Widget>[
        Pressable(
          onTap: onTap,
          borderRadius: Radii.card,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Gap.x3,
              vertical: Gap.x3,
            ),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.folder_rounded, size: 18, color: c.accent),
                ),
                const SizedBox(width: Gap.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: context.text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        '${moments.length} 条 · 分布在 $days 天',
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0,
                  duration: Motion.fast,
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
        AnimatedSize(
          duration: Motion.slow,
          curve: Motion.expressive,
          alignment: Alignment.topCenter,
          child: expanded
              ? Padding(
                  padding: const EdgeInsets.only(top: Gap.x3),
                  child: Column(
                    children: <Widget>[
                      for (final moment in moments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Gap.x3),
                          child: MomentPreviewCard(moment: moment),
                        ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// 等高预览卡：不管写了多少字，在列表里都占同样的高度。
class MomentPreviewCard extends StatefulWidget {
  const MomentPreviewCard({super.key, required this.moment});

  final Moment moment;

  static const double _height = 128;

  @override
  State<MomentPreviewCard> createState() => _MomentPreviewCardState();

  static String timeLabel(DateTime date) {
    final now = DateTime.now();
    final day = dateOnly(date);
    final today = dateOnly(now);
    if (day == today) return '今天 ${hm(date)}';
    if (day == today.subtract(const Duration(days: 1))) return '昨天 ${hm(date)}';
    return '${md(date)} ${hm(date)}';
  }
}

class _MomentPreviewCardState extends State<MomentPreviewCard> {
  /// 删除时用它抓一张卡片快照，做成粒子消散。
  final GlobalKey _captureKey = GlobalKey();

  Moment get moment => widget.moment;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasImages = moment.images.isNotEmpty;
    return RepaintBoundary(
      key: _captureKey,
      child: Pressable(
        onTap: () => _openDetail(context),
        onLongPress: () => _showActions(context),
        borderRadius: Radii.card,
        child: Container(
          height: MomentPreviewCard._height,
          padding: const EdgeInsets.all(Gap.x3),
          decoration: cardDecoration(c,color:c.surface.withValues(alpha:.94)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.schedule_rounded, size: 14, color: c.accent),
                        const SizedBox(width: 5),
                        Text(
                          MomentPreviewCard.timeLabel(moment.createdAt),
                          style: context.text.labelSmall?.copyWith(
                            color: c.accent,
                            letterSpacing: 0.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        moment.text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium?.copyWith(
                          height: 1.62,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (moment.text.isEmpty)
                      Text(
                        '仅一张图片',
                        style: context.text.labelSmall?.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              if (hasImages) ...<Widget>[
                const SizedBox(width: Gap.x3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: AppImage(moment.images.first, radius: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 删除前先把卡片吹散，再真的删。
  Future<void> _deleteWithBurst(BuildContext context) async {
    final store = context.read<AppStore>();
    await dissolveAndRemove(
      context,
      _captureKey,
      onRemove: () => store.deleteMoment(moment.id),
    );
  }

  void _openDetail(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => MomentDetailPage(momentId: moment.id),
      ),
    );
  }

  void _showActions(BuildContext context) {
    showAppSheet<void>(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          const SheetHeader(title: '这条想法'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
            child: Column(
              children: <Widget>[
                _ActionRow(
                  icon: Icons.open_in_new_rounded,
                  label: '打开',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openDetail(context);
                  },
                ),
                _ActionRow(
                  icon: Icons.edit_outlined,
                  label: '编辑',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    openMomentComposer(context, existing: moment);
                  },
                ),
                _ActionRow(
                  icon: Icons.delete_outline_rounded,
                  label: '删除',
                  danger: true,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _deleteWithBurst(context);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.x4),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      borderRadius: 14,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: Gap.x3,
          horizontal: Gap.x2,
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: danger ? c.danger : c.inkSecondary),
            const SizedBox(width: Gap.x3),
            Text(
              label,
              style: context.text.bodyMedium?.copyWith(
                color: danger ? c.danger : c.ink,
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

/// 单条想法的完整页面。
class MomentDetailPage extends StatefulWidget {
  const MomentDetailPage({super.key, required this.momentId});

  final String momentId;

  @override
  State<MomentDetailPage> createState() => _MomentDetailPageState();
}

class _MomentDetailPageState extends State<MomentDetailPage> {
  /// 就地编辑：点铅笔后正文自己变成可编辑，不再弹半屏面板。
  bool _editing = false;
  bool _restoredDraft = false;
  late final TextEditingController _text;
  late final AppStore _store;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    _store = context.read<AppStore>();
    final moment = _store.moments
        .where((m) => m.id == widget.momentId)
        .firstOrNull;
    _text = TextEditingController(text: moment?.text ?? '');
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    // 编辑到一半直接返回：把这次的改动留成草稿，下次点铅笔能接上。
    if (_editing) {
      unawaited(
        _store.saveMomentDraft(
          text: _text.text,
          images: _store.moments.where((m) => m.id == widget.momentId).firstOrNull?.images ?? const <String>[],
          momentId: widget.momentId,
        ),
      );
    }
    _text.dispose();
    super.dispose();
  }

  void _onChanged() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), () {
      if (!_editing) return;
      unawaited(
        _store.saveMomentDraft(
          text: _text.text,
          images: _store.moments.where((m) => m.id == widget.momentId).firstOrNull?.images ?? const <String>[],
          momentId: widget.momentId,
        ),
      );
    });
  }

  Future<void> _startEditing(Moment moment) async {
    _text.text = moment.text;
    final draft = await _store.loadMomentDraft(momentId: moment.id);
    if (!mounted) return;
    var restored = false;
    if (draft.momentId == moment.id &&
        draft.text.trim() != moment.text.trim()) {
      _text.text = draft.text;
      restored = true;
    }
    if (!mounted) return;
    setState(() {
      _editing = true;
      _restoredDraft = restored;
    });
  }

  Future<void> _save(Moment moment) async {
    final next = _text.text.trim();
    _draftTimer?.cancel();
    await _store.clearMomentDraft(momentId: moment.id);
    setState(() => _editing = false);
    if (next.isEmpty || next == moment.text) return;
    moment.text = next;
    moment.editedAt = DateTime.now();
    _store.updateMoment(moment);
  }

  Future<void> _cancel() async {
    _draftTimer?.cancel();
    // 取消编辑但保留草稿，避免手滑丢掉刚写的内容。
    {
      await _store.saveMomentDraft(
        text: _text.text,
        images: _store.moments.where((m) => m.id == widget.momentId).firstOrNull?.images ?? const <String>[],
        momentId: widget.momentId,
      );
    }
    setState(() {
      _editing = false;
      _restoredDraft = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final c = context.colors;
    final moment = store.moments
        .where((m) => m.id == widget.momentId)
        .firstOrNull;
    if (moment == null) {
      return Scaffold(
        backgroundColor: c.canvas,
        body: const Center(child: Text('这条想法已经不在了')),
      );
    }
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.x4,
                Gap.x3,
                Gap.x4,
                Gap.x2,
              ),
              child: Row(
                children: <Widget>[
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: Gap.x3),
                  Expanded(
                    child: Text(
                      MomentPreviewCard.timeLabel(moment.createdAt),
                      style: context.text.labelLarge?.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ),
                  if (_editing) ...<Widget>[
                    CircleIconButton(
                      icon: Icons.check_rounded,
                      tooltip: '保存',
                      background: c.accent,
                      color: c.accentInk,
                      onTap: () => _save(moment),
                    ),
                    const SizedBox(width: Gap.x2),
                    CircleIconButton(
                      icon: Icons.close_rounded,
                      tooltip: '取消',
                      onTap: _cancel,
                    ),
                  ] else ...<Widget>[
                    CircleIconButton(
                      icon: Icons.edit_outlined,
                      tooltip: '编辑',
                      onTap: () => _startEditing(moment),
                    ),
                    const SizedBox(width: Gap.x2),
                    CircleIconButton(
                      icon: Icons.delete_outline_rounded,
                      onTap: () async {
                        Navigator.of(context).maybePop();
                        store.deleteMoment(moment.id);
                      },
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _editing
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.x5,
                        Gap.x2,
                        Gap.x5,
                        Gap.x2,
                      ),
                      child: ContentFrame(
                        maxWidth: 680,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (_restoredDraft)
                              Padding(
                                padding: const EdgeInsets.only(bottom: Gap.x3),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.history_rounded,
                                      size: 14,
                                      color: c.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '接着上次没写完的内容',
                                      style: context.text.labelSmall?.copyWith(
                                        color: c.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Expanded(
                              child: TextField(
                                controller: _text,
                                onChanged: (_) => _onChanged(),
                                autofocus: true,
                                // expands：让 TextField 自己滚。外层不再套 ScrollView，
                                // 键盘弹出时才能滚到正文最上面，长按选择/复制粘贴也正常。
                                expands: true,
                                maxLines: null,
                                minLines: null,
                                textAlignVertical: TextAlignVertical.top,
                                style: context.text.bodyLarge?.copyWith(
                                  height: 1.85,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  hintText: '此刻在想什么？',
                                  hintStyle: context.text.bodyLarge?.copyWith(
                                    color: c.inkTertiary,
                                    height: 1.85,
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.x5,
                        Gap.x2,
                        Gap.x5,
                        Gap.x10,
                      ),
                      child: ContentFrame(
                        maxWidth: 680,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (_restoredDraft)
                              Padding(
                                padding: const EdgeInsets.only(bottom: Gap.x3),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.history_rounded,
                                      size: 14,
                                      color: c.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '接着上次没写完的内容',
                                      style: context.text.labelSmall?.copyWith(
                                        color: c.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (moment.text.isNotEmpty)
                              Text(
                                moment.text,
                                style: context.text.bodyLarge?.copyWith(
                                  height: 1.85,
                                ),
                              ),
                            if (moment.images.isNotEmpty) ...<Widget>[
                              const SizedBox(height: Gap.x4),
                              for (final image in moment.images)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: Gap.x3,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      Radii.card,
                                    ),
                                    child: AppImage(image, radius: Radii.card),
                                  ),
                                ),
                            ],
                            const SizedBox(height: Gap.x5),
                            Row(
                              children: <Widget>[
                                const Spacer(),
                                Text(
                                  ymd(moment.createdAt) +
                                      ' ' +
                                      hm(moment.createdAt),
                                  style: context.text.labelSmall?.copyWith(
                                    color: c.inkTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

String _dayLabel(DateTime day) => '${relativeDay(day)} · ${weekdayLabel(day)}';
