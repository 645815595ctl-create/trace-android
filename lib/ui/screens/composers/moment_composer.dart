import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/image_util.dart';
import '../../../core/theme.dart';
import '../../../data/models.dart';
import '../../../data/store.dart';
import '../../widgets/common.dart';


Future<void> openMomentComposer(
  BuildContext context, {
  Moment? existing,
}) {
  return showAppSheet(
    context: context,
    heightFactor: 0.72,
    builder: (context) => _MomentComposer(
      existing: existing,
    ),
  );
}

class _MomentComposer extends StatefulWidget {
  const _MomentComposer({this.existing});

  final Moment? existing;

  @override
  State<_MomentComposer> createState() => _MomentComposerState();
}

class _MomentComposerState extends State<_MomentComposer> {
  late final TextEditingController _text;
  late final List<String> _images;
  bool _picking = false;
  bool _saved = false;
  bool _changed = false;

  /// 打开时恢复了上次没写完的草稿 —— 用来决定要不要显示那行提示。
  bool _restoredDraft = false;
  late final AppStore _store;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    // 在 initState 里取一次 store：dispose 阶段再读 InheritedWidget 会抛异常，
    // 之前的草稿「看起来保存了其实没保存」就是这个原因。
    _store = context.read<AppStore>();
    final e = widget.existing;
    _text = TextEditingController(text: e?.text ?? '');
    _text.addListener(_scheduleDraftSave);
    _images = List<String>.from(e?.images ?? const <String>[]);
    unawaited(_loadDraft());
  }

  Future<void> _loadDraft() async {
    final draft = await _store.loadMomentDraft(momentId: widget.existing?.id);
    if (!mounted) return;
    if (_changed) return;
    if (draft.momentId == null && draft.text.isEmpty && draft.images.isEmpty) return;
    // 草稿要属于同一条想法（新建时 momentId 为空）。
    if (draft.momentId != widget.existing?.id) return;
    setState(() {
      _text.text = draft.text;
      _images..clear()..addAll(draft.images);
      _restoredDraft = true;
    });
  }

  /// 边写边存（800ms 防抖）。不依赖 dispose：进程被系统杀掉也不会丢。
  void _scheduleDraftSave() {
    if (_saved) return;
    _changed = true;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 800), _persistDraft);
  }

  void _persistDraft() {
    if (_saved) return;
    unawaited(_store.saveMomentDraft(
      text: _text.text,
      images: _images,
      momentId: widget.existing?.id,
    ));
  }

  void _discardDraft() async {
    _draftTimer?.cancel();
    final cleared = _store.clearMomentDraft(momentId: widget.existing?.id);
    setState(() {
      _text.text = widget.existing?.text ?? '';
      _images
        ..clear()
        ..addAll(widget.existing?.images ?? const <String>[]);
      _restoredDraft = false;
      _changed = false;
    });
    _draftTimer?.cancel();
    await cleared;
  }

  @override
  void dispose() {
    // 离开时再补一次（防抖可能还没触发）。
    _draftTimer?.cancel();
    if (!_saved && _changed) _persistDraft();
    _text.removeListener(_scheduleDraftSave);
    _text.dispose();
    super.dispose();
  }

  Future<void> _addImages() async {
    setState(() => _picking = true);
    final picked = await pickImages(limit: 9 - _images.length);
    if (!mounted) return;
    setState(() {
      _images.addAll(picked);
      _picking = false;
      if (picked.isNotEmpty) _scheduleDraftSave();
    });
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty && _images.isEmpty) return;
    final store = context.read<AppStore>();

    _saved = true;

    if (widget.existing != null) {
      final updated = widget.existing!
        ..text = text
        ..images = _images
        ..editedAt = DateTime.now();
      store.updateMoment(updated);
      unawaited(store.clearMomentDraft(momentId: widget.existing?.id));
      Navigator.of(context).pop();
      return;
    }

    final moment = Moment(
      id: newId('m'),
      text: text,
      images: List<String>.from(_images),
      createdAt: DateTime.now(),
    );

    store.addMoment(moment);
    unawaited(store.clearMomentDraft(momentId: widget.existing?.id));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SheetHandle(),
        SheetHeader(
          title: widget.existing == null ? '记录此刻' : '编辑想法',
          subtitle: '${md(now)} ${weekdayLabel(now)} · ${hm(now)}',
          leading: CircleIconButton(
            icon: Icons.close_rounded,
            size: 34,
            onTap: () => Navigator.of(context).pop(),
          ),
          trailing: widget.existing == null
              ? null
              : CircleIconButton(
                  icon: Icons.delete_outline_rounded,
                  size: 34,
                  color: context.colors.danger,
                  onTap: () {
                    context.read<AppStore>().deleteMoment(widget.existing!.id);
                    Navigator.of(context).pop();
                  },
                ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gap.x5, 0, Gap.x5, Gap.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_restoredDraft)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.x3),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(Gap.x3, Gap.x2, Gap.x2, Gap.x2),
                      decoration: BoxDecoration(
                        color: c.accentSoft.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.history_rounded, size: 15, color: c.accent),
                          const SizedBox(width: Gap.x2),
                          Expanded(
                            child: Text(
                              '接着上次没写完的内容',
                              style: context.text.labelMedium?.copyWith(
                                color: c.ink,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Pressable(
                            onTap: _discardDraft,
                            borderRadius: 8,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Gap.x2,
                                vertical: 2,
                              ),
                              child: Text(
                                widget.existing == null ? '清空重写' : '恢复原内容',
                                style: context.text.labelMedium?.copyWith(
                                  color: c.accent,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                TextField(
                  controller: _text,
                  autofocus: false,
                  minLines: 4,
                  maxLines: 12,
                  style: context.text.bodyLarge?.copyWith(height: 1.65),
                  decoration: InputDecoration(
                    hintText: '此刻在想什么？\n写下来，它会成为你时间线上的一小段。',
                    hintStyle: context.text.bodyLarge?.copyWith(
                      color: c.inkTertiary,
                      height: 1.65,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (_images.isNotEmpty) ...<Widget>[
                  const SizedBox(height: Gap.x3),
                  _ImageGrid(
                    images: _images,
                    onRemove: (i) => setState(() { _images.removeAt(i); _scheduleDraftSave(); }),
                    onAdd: _images.length >= 9 ? null : _addImages,
                  ),
                ],
                if (_images.isEmpty) ...<Widget>[
                  const SizedBox(height: Gap.x2),
                  GestureDetector(
                    onTap: _picking ? null : _addImages,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: Gap.x4),
                      decoration: BoxDecoration(
                        color: c.surfaceSunken.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: c.line),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          if (_picking)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 1.6, color: c.inkTertiary),
                            )
                          else
                            Icon(Icons.add_photo_alternate_outlined, size: 17, color: c.inkSecondary),
                          const SizedBox(width: 8),
                          Text(
                            _picking ? '正在整理图片…' : '添加图片',
                            style: context.text.labelLarge?.copyWith(color: c.inkSecondary, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Gap.x5),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(label: '保存', onTap: _save),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImageGrid extends StatelessWidget {
  const _ImageGrid({required this.images, required this.onRemove, this.onAdd});

  final List<String> images;
  final ValueChanged<int> onRemove;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (var i = 0; i < images.length; i++)
          SizedBox(
            width: 88,
            height: 88,
            child: Stack(
              children: <Widget>[
                Positioned.fill(child: AppImage(images[i], radius: 12)),
                Positioned(
                  right: 2,
                  top: 2,
                  child: GestureDetector(
                    onTap: () => onRemove(i),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (onAdd != null)
          GestureDetector(
            onTap: onAdd,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: c.surfaceSunken.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.line),
              ),
              child: Icon(Icons.add_rounded, color: c.inkSecondary),
            ),
          ),
      ],
    );
  }
}
