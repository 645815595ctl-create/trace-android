import '../widgets/drag_select.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../../ocr/timetable_ocr.dart';
import '../../ocr/timetable_parser.dart';
import '../widgets/common.dart';
import 'course_editor.dart';
import 'manual_timetable.dart';

Future<void> openTimetableImport(BuildContext context) {
  return Navigator.of(context).push<Object?>(
    PageRouteBuilder<Object?>(
      opaque: true,
      barrierColor: Colors.transparent,
      transitionDuration: Motion.slow,
      reverseTransitionDuration: Motion.fast,
      pageBuilder: (context, animation, secondaryAnimation) => const TimetableImportPage(),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Motion.standard);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.035), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

enum _ImportStep { pick, scanning, review }

class TimetableImportPage extends StatefulWidget {
  const TimetableImportPage({super.key});

  @override
  State<TimetableImportPage> createState() => _TimetableImportPageState();
}

/// 碎片的特征：课名过短、以碎片字符结尾、或大量课名里夹着括号/数字残渣。
bool _looksFragmentary(List<Course> courses) {
  if (courses.isEmpty) return false;
  var bad = 0;
  for (final course in courses) {
    final name = course.name.trim();
    final short = name.replaceAll(RegExp(r'[^\u4e00-\u9fa5]'), '').length < 4;
    final scrap = RegExp(r'[()（）]$|^[A-Za-z()（）]+$|^[0-9]').hasMatch(name);
    final bleedsRoom = RegExp(r'[（(][\u4e00-\u9fa5]?$').hasMatch(name);
    if (short || scrap || bleedsRoom) bad++;
  }
  return bad >= 2 && bad * 2 >= courses.length;
}

class _TimetableImportPageState extends State<TimetableImportPage> {
  _ImportStep _step = _ImportStep.pick;
  Uint8List? _pickedImage;
  String? _sourceLabel;
  List<Course> _drafts = <Course>[];
  List<String> _skipped = <String>[];
  bool _replace = true;
  bool _busy = false;
  int _scanIndex = 0;
  bool _picking = false;
  String? _notice;

  static const List<String> _scanStages = <String>[
    '读取截图内容',
    '提取文字并定位课程块',
    '解析时间、教室与周次',
    '整理待核对的课程',
  ];

  Future<void> _pickImage() async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _notice = null;
      _pickedImage = null;
    });
    try {
      // 单选只请求用户挑中的一张图，不通过想法附件的持久化编码流程。
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        maxHeight: 2400,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() => _notice = '读取图片失败，请重新选择。');
        return;
      }
      setState(() {
        _pickedImage = bytes;
        _sourceLabel = '课表截图';
      });
      await _recognize(bytes);
    } catch (_) {
      if (mounted) setState(() => _notice = '无法读取图片，请重新选择。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// 用设备端 OCR 识别截图，识别结果先进「核对」页，由用户确认后再入库。
  Future<void> _recognize(Uint8List bytes) async {
    setState(() {
      _step = _ImportStep.scanning;
      _scanIndex = 0;
      _skipped = <String>[];
      _notice = null;
    });
    final stages = _animateStages();
    try {
      final result = await recognizeTimetableImage(bytes);
      await stages;
      if (!mounted) return;
      if (result.courses.isEmpty) {
        setState(() {
          _step = _ImportStep.pick;
          _notice = result.note ?? '没有识别出课程，请换一张更清晰的截图。';
        });
        return;
      }
      setState(() {
        _pickedImage = null;
        _drafts = result.courses;
        _notice = _looksFragmentary(result.courses)
            ? '部分课程名可能不完整，请核对后再导入。'
            : result.note;
        _step = _ImportStep.review;
      });
    } catch (_) {
      await stages;
      if (!mounted) return;
      setState(() {
        _step = _ImportStep.pick;
        _notice = '识别失败，请换一张清晰截图或尝试手动填课表。';
      });
    }
  }

  Future<void> _animateStages() async {
    for (var i = 0; i < _scanStages.length - 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      setState(() => _scanIndex = i + 1);
    }
  }

  Future<void> _scan(String text) async {
    setState(() {
      _step = _ImportStep.scanning;
      _scanIndex = 0;
      _skipped = <String>[];
      _notice = null;
    });
    for (var i = 0; i < _scanStages.length - 1; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      setState(() => _scanIndex = i + 1);
    }
    final result = parseTimetable(text);
    await Future<void>.delayed(const Duration(milliseconds: 380));
    if (!mounted) return;
    setState(() {
      _drafts = result.courses;
      _skipped = result.skipped;
      _step = _ImportStep.review;
    });
  }

  Future<void> _pasteText() async {
    final controller = TextEditingController();
    final text = await showAppSheet<String>(
      context: context,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetHandle(),
            const SheetHeader(
              title: '粘贴课表文字',
              subtitle: '每行一门课，按顺序填写课程名、教师、教室、周次、星期和节次。',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
              child: TextField(
                controller: controller,
                minLines: 6,
                maxLines: 10,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: '课程名 教师 教室 1-16周 周一 1-2节',
                ),
              ),
            ),
            const SizedBox(height: Gap.x4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.x5),
              child: PrimaryButton(
                label: '开始解析',
                onTap: () => Navigator.of(context).pop(controller.text),
              ),
            ),
            const SizedBox(height: Gap.x2),
          ],
        ),
      ),
    );
    controller.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    _sourceLabel = '粘贴的文字';
    setState(() => _pickedImage = null);
    unawaited(_scan(text));
  }

  void _import() {
    if (_drafts.isEmpty) return;
    final store = context.read<AppStore>();
    setState(() => _busy = true);
    store.importCourses(_drafts, replace: _replace);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已导入 ${_drafts.length} 门课程'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _editDraft(int index) async {
    final edited = await openCourseDraftEditor(context, _drafts[index]);
    if (edited == null || !mounted) return;
    setState(() => _drafts[index] = edited);
  }

  int get _draftNames => _drafts.map((Course course) => course.name).toSet().length;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: <Widget>[
                _TopBar(
                  step: _step,
                  title: switch (_step) {
                    _ImportStep.pick => '导入课表',
                    _ImportStep.scanning => '正在识别',
                    _ImportStep.review => '核对课表',
                  },
                  onClose: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.base,
                    switchInCurve: Motion.standard,
                    switchOutCurve: Motion.standard,
                    transitionBuilder: (Widget child, Animation<double> animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.02),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: switch (_step) {
                      _ImportStep.pick => _buildPick(context),
                      _ImportStep.scanning => KeyedSubtree(
                        key: const ValueKey<String>('scan'),
                        child: _ScanView(stages: _scanStages, index: _scanIndex),
                      ),
                      _ImportStep.review => KeyedSubtree(
                        key: const ValueKey<String>('review'),
                        child: _buildReview(context),
                      ),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPick(BuildContext context) {
    final c = context.colors;
    return SingleChildScrollView(
      key: const ValueKey<String>('pick'),
      padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x2, Gap.x5, Gap.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('一张截图，变成一周的课表', style: context.text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            '用 Google ML Kit 在本机识别所选截图，核对后再保存。SDK 的诊断指标说明见设置中的「隐私与许可」。',
            style: context.text.bodySmall?.copyWith(height: 1.7),
          ),
          const SizedBox(height: Gap.x5),
          Pressable(
            onTap: _picking ? null : _pickImage,
            borderRadius: Radii.card,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Gap.x4),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: c.line),
              ),
              child: Column(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Container(
                        color: c.surfaceSunken,
                        child: _pickedImage != null
                            ? Image.memory(
                                _pickedImage!,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stack) =>
                                    Icon(Icons.broken_image_outlined, color: c.inkTertiary),
                              )
                            : Icon(
                                Icons.calendar_month_outlined,
                                size: 56,
                                color: c.inkTertiary,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Gap.x4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      if (_picking)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                        )
                      else
                        Icon(Icons.add_photo_alternate_outlined, size: 18, color: c.accent),
                      const SizedBox(width: 8),
                      Text(
                        _picking ? '正在读取图片…' : '从相册选择课表截图',
                        style: context.text.labelLarge?.copyWith(color: c.accent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '支持 JPG / PNG 截图',
                    style: context.text.labelSmall?.copyWith(color: c.inkTertiary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Gap.x4),
          if (_notice != null) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(Gap.x3),
              decoration: BoxDecoration(
                color: c.goldSoft.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.gold.withValues(alpha: 0.28)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.info_outline_rounded, size: 16, color: c.gold),
                  const SizedBox(width: Gap.x2),
                  Expanded(
                    child: Text(
                      _notice!,
                      style: context.text.labelMedium?.copyWith(
                        color: c.ink,
                        height: 1.6,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.x4),
          ],
          PillButton(
            '粘贴文字导入',
            icon: Icons.content_paste_rounded,
            onTap: _pasteText,
          ),
          const SizedBox(height: Gap.x3),
          PillButton(
            '手动填课表',
            icon: Icons.edit_calendar_outlined,
            variant: PillVariant.ghost,
            onTap: () async {
              await openManualTimetable(context);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: Gap.x6),
          const SectionLabel('导入后会怎样'),
          _Benefit(
            icon: Icons.auto_awesome_outlined,
            title: '自动区分单双周',
            message: '「1-8周(单)」这类安排会精确落到对应周次，调休日也可手动调整。',
          ),
          _Benefit(
            icon: Icons.calendar_view_week_outlined,
            title: '保留本周课表',
            message: '课表页按周展示全部课程，滑动即可查看前后几周。',
          ),
          _Benefit(
            icon: Icons.notifications_none_rounded,
            title: '课前自动提醒',
            message: '在设置中开启通知后，可按课程设置提前提醒。',
          ),
          const SizedBox(height: Gap.x4),
          Container(
            padding: const EdgeInsets.all(Gap.x4),
            decoration: BoxDecoration(
              color: c.goldSoft.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.gold.withValues(alpha: 0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline_rounded, size: 16, color: c.gold),
                const SizedBox(width: Gap.x2),
                Expanded(
                  child: Text(
                    '图片在本机识别。请逐条核对，漏掉的课程可以手动补录，确认导入后才会写入课表。',
                    style: context.text.labelMedium?.copyWith(
                      color: c.gold,
                      height: 1.6,
                      fontSize: 11.5,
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

  Widget _buildReview(BuildContext context) {
    final c = context.colors;
    final existing = context.watch<AppStore>().courses.length;
    return Column(
      key: const ValueKey<String>('review'),
      children: <Widget>[
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x2, Gap.x5, Gap.x4),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text('识别到 ', style: context.text.headlineSmall),
                  Text(
                    '${_draftNames}',
                    style: context.text.headlineSmall?.copyWith(
                      color: c.accent,
                      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(' 门课程', style: context.text.headlineSmall),
                  if (_draftNames != _drafts.length)
                    Text(
                      ' · ${_drafts.length} 个时段',
                      style: context.text.labelMedium?.copyWith(
                        color: c.inkTertiary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _sourceLabel == null ? '请核对后导入' : '来源：$_sourceLabel · 点击任意一行可以修改',
                style: context.text.bodySmall,
              ),
              if (_notice?.isNotEmpty ?? false) ...<Widget>[
                const SizedBox(height: Gap.x3),
                Text(
                  _notice!,
                  style: context.text.labelMedium?.copyWith(color: c.ink),
                ),
              ],
              if (_skipped.isNotEmpty) ...<Widget>[
                const SizedBox(height: Gap.x3),
                Text(
                  '有 ${_skipped.length} 行没能识别，请核对并补录。',
                  style: context.text.labelMedium?.copyWith(color: c.danger, fontSize: 11.5),
                ),
              ],
              const SizedBox(height: Gap.x4),
              _ModeSwitcher(
                replace: _replace,
                onChanged: (v) => setState(() => _replace = v),
                existingCount: existing,
              ),
              const SizedBox(height: Gap.x4),
              for (var i = 0; i < _drafts.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.x2),
                  child: FadeSlideIn(
                    delay: i < 8 ? i * 22 : 0,
                    child: _DraftRow(
                      course: _drafts[i],
                      onTap: () => _editDraft(i),
                      onRemove: () => setState(() => _drafts.removeAt(i)),
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: () async {
                  final created = await openCourseDraftEditor(
                    context,
                    Course(
                      id: newId('c'),
                      name: '',
                      weekday: 1,
                      startSection: 1,
                      endSection: 2,
                      weeks: List<int>.generate(16, (i) => i + 1),
                      colorIndex: _drafts.length % 8,
                    ),
                  );
                  if (created != null && mounted) {
                    setState(() => _drafts.add(created));
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('补一门课'),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(Gap.x5, Gap.x3, Gap.x5, Gap.x4),
          decoration: BoxDecoration(
            color: c.canvas,
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _replace ? '将替换现有 $existing 门课程' : '将追加到现有 $existing 门课程',
                  style: context.text.labelMedium?.copyWith(color: c.inkTertiary),
                ),
              ),
              const SizedBox(width: Gap.x3),
              Flexible(
                child: PrimaryButton(
                  label: _busy ? '导入中…' : '导入 ${_drafts.length} 门',
                  busy: _busy,
                  height: 46,
                  onTap: _drafts.isEmpty ? null : _import,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.step, required this.title, required this.onClose});

  final _ImportStep step;
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final index = step.index;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.x4, Gap.x3, Gap.x4, Gap.x2),
      child: Row(
        children: <Widget>[
          CircleIconButton(icon: Icons.close_rounded, onTap: onClose),
          const SizedBox(width: Gap.x4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: context.text.titleMedium),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: Motion.base,
                        width: i == index ? 22 : 8,
                        height: 3,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: i <= index ? c.accent : c.lineStrong,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      '第 ${index + 1} 步 / 3',
                      style: context.text.labelSmall?.copyWith(color: c.inkTertiary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.x3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 15, color: c.accent),
          ),
          const SizedBox(width: Gap.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: context.text.titleSmall?.copyWith(fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(message, style: context.text.bodySmall?.copyWith(height: 1.6)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanView extends StatefulWidget {
  const _ScanView({required this.stages, required this.index});

  final List<String> stages;
  final int index;

  @override
  State<_ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<_ScanView> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      key: const ValueKey<String>('scanning'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.x8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 120,
              height: 120,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final t = _controller.value;
                  return Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 56 + i * 22.0 + t * 26,
                          height: 56 + i * 22.0 + t * 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: c.accent.withValues(alpha: (1 - t) * (0.26 - i * 0.06)),
                            ),
                          ),
                        ),
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(color: c.accentSoft, shape: BoxShape.circle),
                        child: Icon(Icons.document_scanner_outlined, size: 22, color: c.accent),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: Gap.x6),
            Text('正在解析课表', style: context.text.titleMedium),
            const SizedBox(height: 6),
            Text('通常需要几秒钟', style: context.text.bodySmall),
            const SizedBox(height: Gap.x6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = 0; i < widget.stages.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: <Widget>[
                        AnimatedContainer(
                          duration: Motion.base,
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: i < widget.index
                                ? c.sage
                                : (i == widget.index ? c.accentSoft : Colors.transparent),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: i <= widget.index ? Colors.transparent : c.lineStrong,
                            ),
                          ),
                          child: i < widget.index
                              ? const Icon(Icons.check_rounded, size: 11, color: Colors.white)
                              : (i == widget.index
                                  ? Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.6,
                                        color: c.accent,
                                      ),
                                    )
                                  : null),
                        ),
                        const SizedBox(width: Gap.x3),
                        Text(
                          widget.stages[i],
                          style: context.text.bodySmall?.copyWith(
                            color: i <= widget.index ? c.ink : c.inkTertiary,
                          ),
                        ),
                      ],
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

class _ModeSwitcher extends StatelessWidget {
  const _ModeSwitcher({
    required this.replace,
    required this.onChanged,
    required this.existingCount,
  });

  final bool replace;
  final ValueChanged<bool> onChanged;
  final int existingCount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surfaceSunken.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: DragSelect(count:2,onSelect:(i)=>onChanged(i==0),builder:(preview,itemKey)=>Row(
        children: <Widget>[
          for (final option in <(bool, String)>[
            (true, '替换现有课表'),
            (false, '追加到现有课表'),
          ])
            Expanded(
              child: Pressable(
                onTap: () => onChanged(option.$1),
                borderRadius: 11,
                child: AnimatedContainer(
                  duration: Motion.fast,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: (preview==null?replace:preview==0)==option.$1 ? c.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: (preview==null?replace:preview==0)==option.$1 ? c.line : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    option.$2,
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium?.copyWith(
                      fontSize: 12,
                      color: (preview==null?replace:preview==0)==option.$1 ? c.ink : c.inkTertiary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      )),
    );
  }
}

class _DraftRow extends StatelessWidget {
  const _DraftRow({required this.course, required this.onTap, required this.onRemove});

  final Course course;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = c.subjectForeground(course.colorIndex);
    return Pressable(
      onTap: onTap,
      borderRadius: 16,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.x3, vertical: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: Gap.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    course.name.isEmpty ? '未命名课程' : course.name,
                    style: context.text.titleSmall?.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${kWeekdayFull[course.weekday - 1]} · ${sectionRangeLabel(course.startSection, course.endSection)}'
                    '${course.room.isEmpty ? '' : ' · ${course.room}'}',
                    style: context.text.labelMedium?.copyWith(
                      color: c.inkTertiary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            TagChip(
              course.weeksLabel,
              color: color,
              background: c.subjectBackground(course.colorIndex),
            ),
            const SizedBox(width: 4),
            Pressable(
              onTap: onRemove,
              borderRadius: 99,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 15, color: c.inkTertiary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
