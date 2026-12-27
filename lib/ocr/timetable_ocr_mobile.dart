import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import '../data/models.dart';
import '../data/schedule.dart' show effectiveSectionTime, kSectionTimes;
import '../core/image_util.dart';
import 'timetable_ocr_result.dart';
import 'table_grid.dart';
import 'timetable_parser.dart';

const bool ocrSupported = true;

/// 设备端识别课表截图：ML Kit 中文文字识别 + 版面重建。
///
/// 两遍识别，专门对付教务系统那种「细表格」：
/// 1. **结构**：整图识别一次，找出「周一到周日」表头（列）、左侧节次标签（行）；
/// 2. **逐格**：按列 × 行的格子把图片裁开，每格单独识别一次。
///    表格截图里一行常把相邻几格的话粘在一起，整图识别必然串列；切开就没有这个问题；
/// 3. 每格文字拼成 `课名 教室 周次 周X 第N-M节`，交给规则解析器统一解析与合并。
Future<TimetableOcrResult> recognizeTimetableImage(Uint8List bytes) async {
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
  final files = <File>[];
  try {
    // 关键一步：教务系统截图里的字往往只有 10-12px，ML Kit 在这个字号上几乎
    // 认不出整句。先把图放大 2-3 倍（三次插值）+ 对比度增强 + 锐化，
    // 让每个字有 30px 以上的笔画空间，识别质量会明显好转。
    final decoded = img.decodeImage(bytes);
    img.Image? prepared = decoded;
    if (decoded != null && decoded.width < 1600) {
      final target = decoded.width <= 1300
          ? decoded.width * 2
          : (decoded.width * 3) ~/ 2;
      var resized = img.copyResize(
        decoded,
        width: target,
        interpolation: img.Interpolation.cubic,
      );
      // 放大后立即应用图像增强：提高对比度、锐化边缘，改善小字号/低质量截图识别率。
      // 这一步专门对付教务系统截图的常见问题：浅灰文字、JPEG 压缩噪点、字母数字混淆。
      resized = enhanceForOcr(resized);
      prepared = resized;
    }
    final preparedBytes = prepared == null ? bytes : img.encodePng(prepared);

    final full = File('${Directory.systemTemp.path}/trace_tt_$stamp.png');
    files.add(full);
    await full.writeAsBytes(preparedBytes, flush: true);
    final recognized = await recognizer.processImage(
      InputImage.fromFilePath(full.path),
    );

    // 第一优先：截图里有真实表格线，就按线切格 —— 这是最不容易串列的一条路。
    final pixelGrid = prepared == null ? null : TableGrid.detect(prepared);
    if (pixelGrid != null) {
      final byCells = await _recognizeByCells(
        recognizer: recognizer,
        source: prepared!,
        grid: pixelGrid,
        stamp: stamp,
        files: files,
      );
      if (byCells != null) return byCells;
    }

    final grid = _Grid.from(recognized);
    if (grid == null) {
      return _fallback(recognized.text, '没有识别到「周一到周日」表头，已按文字逐行识别。');
    }

    final lines = <String>[];
    final source = prepared;
    if (source == null) {
      return _fallback(recognized.text, '图片解码失败，已按文字逐行识别。');
    }

    // 单遍取字：放大 3 倍之后，同一行的两个格子会被拆成不同的元素，
    // 因此可以直接按几何位置落格，不必再逐格裁切重识别（那样一格一次
    // 推理，28 格在手机上要等一分多钟）。
    final elements = <({String text, Rect box})>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        for (final element in line.elements) {
          final text = element.text.trim();
          if (text.isEmpty) continue;
          elements.add((text: text, box: element.boundingBox));
        }
      }
    }

    for (var row = 0; row < grid.rowCount; row++) {
      for (var column = 0; column < grid.headers.length; column++) {
        final rect = grid.cellRect(column, row, source.width, source.height);
        if (rect == null) continue;
        final inCell =
            elements.where((e) => rect.contains(e.box.center)).toList()
              ..sort((a, b) {
                final dy = a.box.top.compareTo(b.box.top);
                return dy != 0 ? dy : a.box.left.compareTo(b.box.left);
              });
        final text = inCell.map((e) => e.text).join(' ');
        final weekday = grid.headers[column].weekday;
        final section = grid.sectionClause(row);
        for (final course in _courseTexts(text)) {
          lines.add('$course 周${_weekdayChars[weekday - 1]} $section');
        }
      }
    }
    final parsed = parseTimetable(lines.join('\n'));
    return TimetableOcrResult(
      courses: parsed.courses,
      note: parsed.courses.isEmpty ? '没有识别出课程，请检查截图是否完整。' : '',
    );
  } catch (_) {
    return TimetableOcrResult(
      courses: const <Course>[],
      note: '无法在本机识别这张截图，请更换图片或手动录入。',
    );
  } finally {
    try {
      await recognizer.close();
    } catch (_) {
      // 即使原生识别器释放失败，也要继续清理临时图片。
    }
    for (final file in files) {
      try {
        await file.delete();
      } catch (_) {
        // 临时文件清理失败不影响识别结果。
      }
    }
  }
}

const List<String> _weekdayChars = <String>['一', '二', '三', '四', '五', '六', '日'];
const Map<String, int> _weekdayOf = <String, int>{
  '一': 1,
  '二': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '日': 7,
  '天': 7,
  '1': 1,
  '2': 2,
  '3': 3,
  '4': 4,
  '5': 5,
  '6': 6,
  '7': 7,
};
final RegExp _weekdayTokenRe = RegExp(r'^(?:周|星期|礼拜)\s*([一二三四五六日天1-7])$');
final RegExp _weekdayBareRe = RegExp(r'^([一二三四五六日天])$');
final RegExp _digitRe = RegExp(r'[0-9０-９]');
final RegExp _clockSearchRe = RegExp(
  r'([01]?[0-9]|2[0-3])\s*[:：]\s*([0-5][0-9])',
);
// 教务页面上的标题 / 工具栏 / 备注区，会在表格外被识别成文字，必须整块丢掉。
final RegExp _pageChromeRe = RegExp(
  r'备注|未排课|教学安排|个人中心|学期理论课表|教学一体化|周次\s*[:：]'
  r'|学年学期|打印|放大|智慧树|服务平台|课程[:：]',
);
// 表格里「周次 + 教室」的标准写法，用来确认表格的上下边界。
final RegExp _scheduleCellRe = RegExp(r'[0-9]\s*[-~—‑|,，]\s*[0-9]');

/// 课名行：至少两个汉字，且不含数字与「周/节」。
bool _looksLikeTitle(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (text.length < 2) return false;
  if (_digitRe.hasMatch(text)) return false;
  if (text.contains('周') || text.contains('节')) return false;
  final han = RegExp(r'[\u4e00-\u9fa5]').allMatches(text).length;
  return han >= 2;
}

bool _hasScheduleInfo(String raw) =>
    _digitRe.hasMatch(raw) || raw.contains('周') || raw.contains('节');

/// 把一个格子里识别到的文字拆成若干门课：
/// 遇到「课名行」且上一门课已经拿到周次/教室信息时，就收一条。
List<String> _courseTexts(String cellText) {
  final rawLines = cellText
      .split(RegExp(r'[\r\n]+'))
      .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (rawLines.isEmpty) return const <String>[];
  final out = <String>[];
  final buffer = <String>[];
  void flush() {
    if (buffer.isEmpty) return;
    final text = buffer.join(' ').trim();
    // 至少要有两个汉字，才算「课」——页面上的按钮/工具栏残片只有数字和符号。
    final han = RegExp(r'[\u4e00-\u9fa5]').allMatches(text).length;
    if (han >= 2 && (_hasScheduleInfo(text) || _looksLikeTitle(text))) {
      out.add(text);
    }
    buffer.clear();
  }

  for (final line in rawLines) {
    if (_looksLikeTitle(line)) {
      final hasInfo = buffer.any(_hasScheduleInfo);
      if (buffer.isNotEmpty && hasInfo) flush();
      buffer.add(line);
    } else {
      buffer.add(line);
    }
  }
  flush();
  return out;
}

/// 表结构：列 = 周一到周日，行 = 节次。
class _Grid {
  _Grid({
    required this.headers,
    required this.rowLabels,
    required this.tableTop,
    required this.tableBottom,
    required this.tableLeft,
    required this.tableRight,
  });

  final List<({int weekday, double cx})> headers;
  final List<({int start, int end, double cy})> rowLabels;
  final double tableTop;
  final double tableBottom;
  final double tableLeft;
  final double tableRight;

  int get rowCount => rowLabels.isEmpty ? 5 : rowLabels.length;

  static _Grid? from(RecognizedText recognized) {
    final words = <({String text, Rect box})>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        if (line.elements.isEmpty) {
          final text = line.text.trim();
          if (text.isNotEmpty && !_pageChromeRe.hasMatch(text)) {
            words.add((text: text, box: line.boundingBox));
          }
          continue;
        }
        for (final element in line.elements) {
          final text = element.text.trim();
          if (text.isEmpty || _pageChromeRe.hasMatch(text)) continue;
          words.add((text: text, box: element.boundingBox));
        }
      }
    }
    if (words.isEmpty) return null;

    // ---- 表头：把「周一到周日」按 y 聚成一簇，取最靠上、成员最多的那一簇 ----
    final candidates = <({int weekday, double cx, double cy, double bottom})>[];
    for (final word in words) {
      final text = word.text.replaceAll(RegExp(r'\s+'), '');
      final token = _weekdayTokenRe.firstMatch(text);
      final bare = token == null ? _weekdayBareRe.firstMatch(text) : null;
      final key = token?.group(1) ?? bare?.group(1);
      if (key == null) continue;
      final weekday = _weekdayOf[key];
      if (weekday == null) continue;
      candidates.add((
        weekday: weekday,
        cx: word.box.center.dx,
        cy: word.box.center.dy,
        bottom: word.box.bottom,
      ));
    }
    candidates.sort((a, b) => a.cy.compareTo(b.cy));
    final bands =
        <List<({int weekday, double cx, double cy, double bottom})>>[];
    for (final candidate in candidates) {
      if (bands.isNotEmpty && (candidate.cy - bands.last.last.cy).abs() < 40) {
        bands.last.add(candidate);
      } else {
        bands.add(<({int weekday, double cx, double cy, double bottom})>[
          candidate,
        ]);
      }
    }
    if (bands.isEmpty) return null;
    final headerBand = bands.reduce((a, b) => b.length > a.length ? b : a);
    final headers = <({int weekday, double cx})>[];
    for (final candidate in headerBand) {
      if (headers.any((h) => h.weekday == candidate.weekday)) continue;
      headers.add((weekday: candidate.weekday, cx: candidate.cx));
    }
    headers.sort((a, b) => a.cx.compareTo(b.cx));
    if (headers.length < 3) return null;
    var headerBottom = 0.0;
    for (final candidate in headerBand) {
      if (candidate.bottom > headerBottom) headerBottom = candidate.bottom;
    }

    // ---- 行标签：左侧、表头下方 ----
    final leftEdge = headers.first.cx - _gap(headers) * 0.5;
    final labels = <({int start, int end, double cy})>[];
    for (final word in words) {
      if (word.box.center.dy <= headerBottom) continue;
      if (word.box.left > leftEdge + 6) continue;
      final text = word.text.replaceAll(RegExp(r'\s+'), '');
      final range = sectionRangeFromLabel(text);
      var start = range?.start ?? sectionFromLabel(text);
      var end = range?.end ?? start;
      if (start == null) {
        final clock = _clockSearchRe.firstMatch(text);
        if (clock != null) {
          start = _sectionOfClock(
            int.parse(clock.group(1)!),
            int.parse(clock.group(2)!),
          );
          end = start;
        }
      }
      if (start == null) continue;
      labels.add((start: start, end: end ?? start, cy: word.box.center.dy));
    }
    labels.sort((a, b) => a.cy.compareTo(b.cy));
    final rows = <({int start, int end, double cy})>[];
    for (final label in labels) {
      if (rows.isNotEmpty && (label.cy - rows.last.cy).abs() < 40) {
        final previous = rows.removeLast();
        rows.add((
          start: label.start < previous.start ? label.start : previous.start,
          end: label.end > previous.end ? label.end : previous.end,
          cy: (label.cy + previous.cy) / 2,
        ));
        continue;
      }
      rows.add(label);
    }
    _fillMissingRows(rows, headerBottom, tableBottomGuess(words, headerBottom));

    // ---- 表格范围 ----
    var left = double.infinity, right = 0.0;
    var bottom = headerBottom;
    for (final word in words) {
      if (word.box.center.dy <= headerBottom) continue;
      if (!_scheduleCellRe.hasMatch(word.text)) continue;
      if (word.box.left < left) left = word.box.left;
      if (word.box.right > right) right = word.box.right;
      if (word.box.bottom > bottom) bottom = word.box.bottom;
    }
    if (right <= left) {
      left = headers.first.cx - 40;
      right = headers.last.cx + 60;
    }
    final gap = _gap(headers);
    final gridLeft = (left - gap * 0.12).clamp(0.0, double.infinity);
    final gridRight = right + gap * 0.12;

    return _Grid(
      headers: headers,
      rowLabels: rows,
      tableTop: headerBottom,
      tableBottom: bottom + 2,
      tableLeft: gridLeft,
      tableRight: gridRight,
    );
  }

  static double _gap(List<({int weekday, double cx})> headers) {
    if (headers.length < 2) return 80;
    final gaps = <double>[];
    for (var i = 1; i < headers.length; i++) {
      gaps.add(headers[i].cx - headers[i - 1].cx);
    }
    gaps.sort();
    return gaps[gaps.length ~/ 2];
  }

  /// 每一行对应的节次文案。
  String sectionClause(int row) {
    if (rowLabels.isEmpty) {
      final start = row * 2 + 1;
      return '第$start-${start + 1}节';
    }
    final label = rowLabels[row.clamp(0, rowLabels.length - 1)];
    final start = label.start.clamp(1, 12);
    final end = label.end.clamp(start, 12);
    return start == end ? '第$start节' : '第$start-$end节';
  }

  /// 第 [column] 列、第 [row] 行的格子（像素）。
  Rect? cellRect(int column, int row, int width, int height) {
    final gap = _Grid._gap(headers);
    final centers = <double>[for (final h in headers) h.cx];
    // 第一列的左边界用内容左边缘，避免把左侧节次标签裁进来。
    final left = column == 0
        ? (centers[0] - gap * 0.55).clamp(tableLeft, double.infinity)
        : (centers[column - 1] + centers[column]) / 2;
    final right = column == headers.length - 1
        ? centers[column] + gap * 0.55
        : (centers[column] + centers[column + 1]) / 2;

    final tops = <double>[tableTop];
    if (rowLabels.isNotEmpty) {
      for (var i = 1; i < rowLabels.length; i++) {
        tops.add((rowLabels[i - 1].cy + rowLabels[i].cy) / 2);
      }
      tops.add(tableBottom);
    } else {
      final step = (tableBottom - tableTop) / 5;
      for (var i = 1; i <= 5; i++) {
        tops.add(tableTop + step * i);
      }
    }
    final top = tops[row];
    final bottom = tops[row + 1];

    final rect = Rect.fromLTRB(
      left.clamp(0.0, width.toDouble()),
      (top + 1).clamp(0.0, height.toDouble()),
      right.clamp(0.0, width.toDouble()),
      (bottom + 3).clamp(0.0, height.toDouble()),
    );
    if (rect.width < 8 || rect.height < 8) return null;
    return rect;
  }
}

/// 行标签偶尔会被 OCR 读坏（「第五、六」粘进内容里、「第九、十一」认成乱码），
/// 这里按相邻两行的节次差把中间缺的行补齐，避免整行课程落到错误的节次上。
void _fillMissingRows(
  List<({int start, int end, double cy})> rows,
  double top,
  double bottom,
) {
  if (rows.isEmpty) return;
  for (var i = rows.length - 1; i > 0; i--) {
    final previous = rows[i - 1];
    final current = rows[i];
    final missing = current.start - previous.end - 1;
    if (missing <= 0 || missing > 4) continue;
    final step = (current.cy - previous.cy) / (missing + 1);
    for (var k = 1; k <= missing; k++) {
      rows.insert(i + k - 1, (
        start: previous.end + (k - 1) * 2 + 1,
        end: previous.end + (k - 1) * 2 + 2,
        cy: previous.cy + step * k,
      ));
    }
  }
  // 最后一行之后还有内容（例如「第九、十一节」），补一行。
  final last = rows.last;
  if (bottom - last.cy >
          (rows.length > 1 ? (last.cy - rows[rows.length - 2].cy) : 120) *
              1.15 &&
      last.end < 11) {
    rows.add((
      start: last.end + 1,
      end: last.end + 2,
      cy:
          last.cy +
          (rows.length > 1 ? last.cy - rows[rows.length - 2].cy : 120),
    ));
  }
}

/// 表格底部的大致位置：出现「周次 + 教室」写法的文字的最低点。
double tableBottomGuess(
  List<({String text, Rect box})> words,
  double headerBottom,
) {
  var bottom = headerBottom;
  for (final word in words) {
    if (word.box.center.dy <= headerBottom) continue;
    if (!_scheduleCellRe.hasMatch(word.text)) continue;
    if (word.box.bottom > bottom) bottom = word.box.bottom;
  }
  return bottom;
}

int? _sectionOfClock(int hour, int minute) {
  // 匹配课表当前生效的节次，尊重用户在本机修改的作息。
  final value = hour * 60 + minute;
  for (final period in kSectionTimes) {
    final current = effectiveSectionTime(period.section);
    final start = current.startHour * 60 + current.startMinute;
    if ((value - start).abs() <= 6) return period.section;
  }
  return null;
}

TimetableOcrResult _fallback(String raw, String note) {
  final parsed = parseTimetable(raw);
  return TimetableOcrResult(
    courses: parsed.courses,
    note: parsed.courses.isEmpty ? note : '没有还原出表格结构，已按文字逐行识别，请逐条核对。',
  );
}

/// 按像素表格线切格，一格一次识别。
///
/// 格子小（约 300×150），单次识别只要几十毫秒，7×5 个格子也就三五秒；
/// 换来的是「一格只含一门课」，不会再有相邻两列粘在一起的问题。
Future<TimetableOcrResult?> _recognizeByCells({
  required TextRecognizer recognizer,
  required img.Image source,
  required TableGrid grid,
  required int stamp,
  required List<File> files,
}) async {
  final lines = <String>[];
  // grid.vertical 有 n+1 条线 → n 列；第 0 列是「节次」标签列。
  final columns = grid.vertical.length - 1;
  final rows = grid.horizontal.length - 1;
  if (columns < 7 || rows < 1) return null;

  // 表头行（第一行）用来确认列顺序：教务系统偶尔会把周日放最左。
  final headerCells = <int, String>{};
  for (var column = 1; column < columns; column++) {
    final text = await _cellText(
      recognizer,
      source,
      grid,
      column,
      0,
      stamp,
      files,
    );
    final weekday = _weekdayFromHeader(text);
    if (weekday != null) headerCells[column] = weekday.toString();
  }
  final orderedWeekdays = <int?>[];
  for (var column = 1; column < columns; column++) {
    orderedWeekdays.add(int.tryParse(headerCells[column] ?? ''));
  }
  final hasHeaders = orderedWeekdays.where((e) => e != null).length >= 5;

  for (var row = 1; row < rows; row++) {
    final label = await _cellText(
      recognizer,
      source,
      grid,
      0,
      row,
      stamp,
      files,
    );
    final section = sectionRangeFromLabel(label);
    // 没有节次的行（周六周日、备注区）就跳过。
    if (section == null) continue;
    final sectionClause = '第${section.start}-${section.end}节';

    for (var column = 1; column < columns; column++) {
      final weekday = hasHeaders ? orderedWeekdays[column - 1] : column;
      if (weekday == null || weekday < 1 || weekday > 7) continue;
      final text = await _cellText(
        recognizer,
        source,
        grid,
        column,
        row,
        stamp,
        files,
      );
      for (final course in _courseTexts(text)) {
        lines.add('$course 周${_weekdayChars[weekday - 1]} $sectionClause');
      }
    }
  }

  if (lines.isEmpty) return null;
  final parsed = parseTimetable(lines.join('\n'));
  return TimetableOcrResult(
    courses: parsed.courses,
    note: parsed.courses.isEmpty ? '没有识别出课程，请检查截图是否完整。' : '',
  );
}

Future<String> _cellText(
  TextRecognizer recognizer,
  img.Image source,
  TableGrid grid,
  int column,
  int row,
  int stamp,
  List<File> files,
) async {
  final cells = grid.cropCells(source, pad: 3);
  final index = row * (grid.vertical.length - 1) + column;
  if (index < 0 || index >= cells.length) return '';
  final cell = cells[index];
  // 太小的格子（线没找全时会切出细条）直接跳过，避免白跑一次推理。
  if (cell.width < 40 || cell.height < 24) return '';
  final file = File(
    '${Directory.systemTemp.path}/trace_cell_${stamp}_${row}_$column.png',
  );
  files.add(file);
  await file.writeAsBytes(img.encodePng(cell), flush: true);
  try {
    final recognized = await recognizer.processImage(
      InputImage.fromFilePath(file.path),
    );
    return recognized.text.replaceAll('\n', ' ').trim();
  } catch (_) {
    return '';
  }
}

int? _weekdayFromHeader(String text) {
  final compact = text.replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty) return null;
  final match = RegExp(r'(?:周|星期|礼拜)([一二三四五六日天1-7])').firstMatch(compact);
  if (match != null) return _weekdayOf[match.group(1)!];
  if (compact.length <= 3) {
    for (final entry in _weekdayOf.entries) {
      if (compact.contains(entry.key)) return entry.value;
    }
  }
  return null;
}
