/// On-device timetable text parsing.
///
/// The pipeline is intentionally decoupled: whatever produces text (an OCR
/// engine today, a pasted timetable tomorrow) is fed into [parseTimetable],
/// which returns structured courses that the import flow lets the user correct.
library;

import '../data/models.dart';

class TimetableParseResult {
  TimetableParseResult({
    required this.courses,
    required this.lines,
    required this.skipped,
  });

  final List<Course> courses;
  final int lines;
  final List<String> skipped;
}

const Map<String, int> _weekdayMap = <String, int>{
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

final RegExp _weekdayRe = RegExp(r'(?:周|星期|礼拜)\s*([一二三四五六日天1-7])');
final RegExp _sectionRangeRe = RegExp(r'(?:第\s*)?(\d{1,2})\s*[-~—到至]\s*(\d{1,2})\s*节');
final RegExp _sectionSingleRe = RegExp(r'(?:第\s*)?(\d{1,2})\s*节');
// OCR 常把「1-16周」读成「1-165」（周 → 5），所以结尾的「周」后面允许跟一两位数字。
final RegExp _weeksRe = RegExp(
  r'(\d{1,2})\s*[-~—到至]\s*(\d{1,2})\s*(?:周|[0-9]{1,2})?(?:[（(]\s*(单|双)\s*[）)])?',
);
final RegExp _weekSingleRe = RegExp(r'(\d{1,2})\s*周');
// 教务系统常见写法：1-18(周) / 1-9|11-18(周) / 1-10,12-18(周) / 1-8周(单)
final RegExp _weeksParenRe = RegExp(
  r'((?:\d{1,2}(?:\s*[-~—到至]\s*\d{1,2})?)(?:\s*[,，、|/]\s*\d{1,2}(?:\s*[-~—到至]\s*\d{1,2})?)*)'
  r'\s*[（(]?\s*(单|双)?\s*周(?:次)?\s*[）)]?',
);
// 独立的单双周标记：(单) / (双) / (单周) / (双周)
final RegExp _parityChipRe = RegExp(r'[（(]\s*(单|双)\s*周?\s*[）)]');

// 中文节次：第一、二节 / 第九、十一节 / 第一二节
final RegExp _sectionCnRe = RegExp(
  r'第\s*([一二三四五六七八九十]{1,3})\s*(?:[、,，~—-]\s*([一二三四五六七八九十]{1,3}))?\s*节',
);
// 楼栋号和教室号用短横线连接。
final RegExp _roomDashRe = RegExp(r'^(\d{1,2})\s*-\s*(\d{2,4})$');
// 校区：括号里 2-5 个汉字，但排除 单周/双周 这类周次标记。
final RegExp _campusRe =
    RegExp(r'[（(]\s*(?!单|双)([\u4e00-\u9fa5]{2,5})\s*[）)]');

const Map<String, int> _cnDigitMap = <String, int>{
  '一': 1, '二': 2, '三': 3, '四': 4, '五': 5,
  '六': 6, '七': 7, '八': 8, '九': 9, '十': 10,
};

int? _cnNumber(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  if (s.length == 1) return _cnDigitMap[s];
  if (s.startsWith('十')) return 10 + (_cnDigitMap[s[1]] ?? 0);
  if (s.endsWith('十')) return (_cnDigitMap[s[0]] ?? 0) * 10;
  if (s.length == 2) return (_cnDigitMap[s[0]] ?? 0) * 10 + (_cnDigitMap[s[1]] ?? 0);
  return null;
}

/// 把「1-9|11-18」这类多段周次展开成具体周。
List<int> _expandWeeks(String raw, String? parity) {
  final weeks = <int>[];
  for (final segment in raw.split(RegExp(r'[,，、|/]'))) {
    final piece = segment.trim();
    if (piece.isEmpty) continue;
    final range = RegExp(r'^(\d{1,2})\s*[-~—到至]\s*(\d{1,2})$').firstMatch(piece);
    if (range != null) {
      final from = int.parse(range.group(1)!);
      final to = int.parse(range.group(2)!);
      for (var w = from; w <= to && w <= 30; w++) {
        if (parity == '单' && w.isEven) continue;
        if (parity == '双' && w.isOdd) continue;
        weeks.add(w);
      }
      continue;
    }
    final single = int.tryParse(piece);
    if (single != null && single <= 30) weeks.add(single);
  }
  return weeks;
}
final List<RegExp> _roomRes = <RegExp>[
  RegExp(r'^(?:[A-Za-z]{1,3})?\d{2,4}[A-Za-z]?$'),
  RegExp(r'^[A-Za-z]{1,3}\d{1,3}$'),
  RegExp(
    r'^(?:[\u4e00-\u9fa5]{1,6})?(?:楼|馆|厅|室|场|机房|教室|栋|座)'
    r'(?:[A-Za-z]{0,3}\d{1,4}[A-Za-z]?)?$',
  ),
  RegExp(r'^[\u4e00-\u9fa5]{1,4}(?:机房|教室)[A-Za-z]{0,3}\d{1,4}$'),
];


/// OCR 常把教室楼栋里的数字认成形近的字母或汉字。
///
/// 纠正门牌号中 OCR 易混淆的汉字、字母与数字。
/// 只在「看起来像教室」的词上做纠正，避免把老师名字或课名改坏。
String _fixRoomDigits(String raw) {
  if (raw.isEmpty) return raw;
  // 只纠正「数字/字母 + 分隔符 + 数字」这种楼栋-房间形态。
  final shape = RegExp(r'^[\s]*([A-Za-z0-9\u4e00-\u9fa5]{1,3})\s*[-－—]\s*([A-Za-z0-9]{2,4})\s*$');
  final match = shape.firstMatch(raw);
  if (match == null) return raw;
  String fix(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final ch = String.fromCharCode(rune);
      final lower = ch.toLowerCase();
      final mapped = _roomDigitFix[lower];
      buffer.write(mapped ?? ch);
    }
    return buffer.toString();
  }

  final building = fix(match.group(1)!);
  final room = fix(match.group(2)!);
  if (!RegExp(r'^\d{1,2}$').hasMatch(building)) return raw;
  if (!RegExp(r'^\d{2,4}$').hasMatch(room)) return raw;
  return '$building-$room';
}

/// 形近字纠正表（只在小写字母/常见误认汉字上生效）。
const Map<String, String> _roomDigitFix = <String, String>{
  'o': '0', 'd': '0', 'q': '0',
  'l': '1', 'i': '1', '|': '1', 't': '7',
  'z': '2', 's': '5', 'b': '8', 'g': '9', 'a': '4',
  '的': '8', '日': '8', '目': '8', '巳': '8',
  '口': '0', 'Ｏ': '0', '０': '0',
};

/// 先去掉校区括号再判断是不是教室。
String _stripCampus(String token) =>
    token.replaceAll(_campusRe, '').trim();

bool _looksLikeRoom(String token) {
  final bare = _stripCampus(token);
  return _roomRes.any((re) => re.hasMatch(bare)) ||
      _roomDashRe.hasMatch(bare) ||
      _roomWords.any((w) => bare.contains(w));
}

/// 保留完整教室名里的方位词。
bool _isPureRoom(String segment) {
  for (final word in _roomWords) {
    if (segment == word) return true;
    if (!segment.endsWith(word)) continue;
    final head = segment.substring(0, segment.length - word.length);
    if (head.isEmpty) return true;
    if (head.length <= 2 && _areaTailRe.hasMatch(head)) return true;
  }
  return false;
}
final RegExp _teacherRe = RegExp(r'^(?:[\u4e00-\u9fa5]{2,4}|[A-Za-z][A-Za-z .]{1,20})$');

/// OCR/pasted text often arrives with the name, teacher and room run together.
/// We re-insert a space before the room and the
/// teacher so the tokeniser below can tell them apart. Anchors like 周几 / 节 /
/// 周 are already separated by their keywords and handled earlier.
final RegExp _roomTailAlphaRe = RegExp(r'([A-Za-z]{1,3}\d{2,4}[A-Za-z]?)$');
final RegExp _roomTailHanRe = RegExp(
  r'([\u4e00-\u9fa5]{0,8}(?:楼|馆|厅|室|场|机房|教室|栋|座)(?:[A-Za-z]{0,3}\d{0,4}[A-Za-z]?)?)$',
);
final RegExp _roomKwAtEndRe = RegExp(r'(机房|教室|楼|馆|厅|室|场|栋|座)$');
final RegExp _areaTailRe = RegExp(r'(东|西|南|北|主)(校|院)?区?$');
final RegExp _hanPrefixRe = RegExp(r'([\u4e00-\u9fa5]{1,4})$');

/// Common Chinese surnames, used to tell a teacher name apart from a building
/// prefix when the two are glued together.
const Set<String> _surnames = <String>{
  '赵', '钱', '孙', '李', '周', '吴', '郑', '王', '冯', '陈', '蒋', '沈', '韩',
  '杨', '朱', '秦', '许', '何', '吕', '施', '张', '孔', '曹', '严', '华', '金',
  '魏', '陶', '姜', '谢', '邹', '苏', '潘', '葛', '范', '彭', '鲁', '韦', '马',
  '苗', '方', '俞', '任', '袁', '柳', '唐', '罗', '薛', '雷', '贺', '倪', '汤',
  '滕', '殷', '毕', '郝', '安', '常', '傅', '皮', '齐', '康', '伍', '余', '元',
  '卜', '顾', '孟', '平', '黄', '和', '穆', '萧', '尹', '姚', '邵', '汪', '祁',
  '毛', '禹', '狄', '米', '贝', '明', '臧', '计', '伏', '成', '戴', '谈', '宋',
  '茅', '庞', '熊', '纪', '舒', '屈', '项', '祝', '董', '梁', '杜', '阮', '蓝',
  '闵', '席', '季', '麻', '强', '贾', '路', '娄', '危', '江', '童', '颜', '郭',
  '梅', '盛', '林', '刁', '钟', '徐', '邱', '骆', '高', '夏', '蔡', '田', '樊',
  '胡', '凌', '霍', '虞', '万', '支', '柯', '管', '卢', '莫', '房', '裘', '缪',
  '干', '解', '应', '宗', '丁', '宣', '邓', '郁', '单', '杭', '洪', '包', '诸',
  '左', '石', '崔', '吉', '龚', '程', '邢', '裴', '陆', '荣', '翁', '荀', '羊',
  '甄', '曲', '封', '芮', '储', '靳', '段', '富', '巫', '乌', '焦', '巴', '弓',
  '牧', '隗', '山', '谷', '车', '侯', '宓', '蓬', '全', '郗', '班', '仰', '秋',
  '仲', '伊', '宫', '宁', '仇', '栾', '暴', '甘', '厉', '戎', '祖', '武', '符',
  '刘', '景', '詹', '束', '龙', '叶', '幸', '司', '韶', '郜', '黎', '蓟', '薄',
  '印', '宿', '白', '怀', '蒲', '邰', '从', '鄂', '索', '咸', '籍', '赖', '卓',
  '蔺', '屠', '蒙', '池', '乔', '阴', '胥', '能', '苍', '双', '闻', '莘', '党',
  '翟', '谭', '贡', '劳', '逄', '姬', '申', '扶', '堵', '冉', '宰', '郦', '雍',
  '却', '璩', '桑', '桂', '濮', '牛', '寿', '通', '边', '扈', '燕', '冀', '郏',
  '浦', '尚', '农', '温', '别', '庄', '晏', '柴', '瞿', '阎', '充', '慕', '连',
  '茹', '习', '宦', '艾', '鱼', '容', '向', '古', '易', '慎', '戈', '廖', '庾',
  '终', '暨', '居', '衡', '步', '都', '耿', '满', '弘', '匡', '国', '文', '寇',
  '广', '禄', '阙', '东', '欧', '殳', '沃', '利', '蔚', '越', '夔', '隆', '师',
  '巩', '厍', '聂', '晁', '勾', '敖', '融', '冷', '訾', '辛', '阚', '那', '简',
  '饶', '空', '曾', '毋', '沙', '乜', '养', '鞠', '须', '丰', '巢', '关', '蒯',
  '相', '查', '后', '荆', '红', '游', '竺', '权', '逯', '盖', '益', '桓', '公',
};

bool _looksLikeTeacherName(String s) =>
    s.length >= 2 && s.length <= 3 && _surnames.contains(s.substring(0, 1));

/// Returns the 2-3 char teacher name (surname + given name) at the end of
/// [segment], or null when none is found.
String? _tailTeacher(String segment) {
  for (var len = 2; len <= 3; len++) {
    if (segment.length <= len) continue;
    final tail = segment.substring(segment.length - len);
    if (_looksLikeTeacherName(tail)) return tail;
  }
  return null;
}

/// Splits the trailing room off [segment]. Returns the re-spaced string, or the
/// original segment when no room was found.
/// 有些教室名不带楼名也不带门牌号（如报告厅、自习室），
/// 靠关键词后缀识别，避免它们被并进课名。
const List<String> _roomWords = <String>[
  '报告厅', '自习室', '体育馆', '会议室', '实验室', '阶梯教室', '教室', '机房',
  '图书馆', '礼堂', '操场', '运动场', '食堂', '活动室', '演播厅',
];

String _splitRoomTail(String segment) {
  // 先处理整词教室。
  for (final word in _roomWords) {
    if (!segment.endsWith(word)) continue;
    var before = segment.substring(0, segment.length - word.length).trim();
    if (before.length < 2) continue;
    // 方位词属于教室名。
    var room = word;
    final area = _areaTailRe.firstMatch(before);
    if (area != null && area.start > 0) {
      room = '${before.substring(area.start)}$word';
      before = before.substring(0, area.start).trim();
    }
    if (before.length < 2) continue;
    return '$before $room';
  }
  final alpha = _roomTailAlphaRe.firstMatch(segment);
  if (alpha != null && alpha.start > 0) {
    var room = alpha.group(1)!;
    var before = segment.substring(0, alpha.start);
    final kw = _roomKwAtEndRe.firstMatch(before);
    if (kw != null) {
      if (kw.start == 0) return segment;
      final beforeKw = before.substring(0, kw.start);
      final teacher = _tailTeacher(beforeKw);
      if (teacher != null) {
        final namePart = beforeKw.substring(0, beforeKw.length - teacher.length);
        room = '${kw.group(1)}$room';
        before = '$namePart $teacher';
      } else {
        final prefix = _hanPrefixRe.firstMatch(beforeKw);
        if (prefix != null) {
          room = '${prefix.group(1)}${kw.group(1)}$room';
          before = beforeKw.substring(0, prefix.start);
        } else {
          room = '${kw.group(1)}$room';
          before = beforeKw;
        }
      }
    }
    return before.isEmpty ? room : '$before $room';
  }
  final han = _roomTailHanRe.firstMatch(segment);
  if (han != null && han.start > 0) {
    return '${segment.substring(0, han.start)} ${han.group(1)}';
  }
  return segment;
}

/// Splits a teacher name off the end of [segment] when it looks like a surname
/// + given name. Only applied after a room was split off, so a bare course name
/// is never touched.
String _splitTeacherTail(String segment) {
  final teacher = _tailTeacher(segment);
  if (teacher == null) return segment;
  final prefix = segment.substring(0, segment.length - teacher.length);
  if (prefix.length < 2) return segment;
  return '$prefix $teacher';
}

/// Re-inserts spaces into a glued name·teacher·room run. The teacher is only
/// split when a room was found on the same run, keeping standalone course names
/// intact.
String _normalizeGlue(String segment) {
  if (_isPureRoom(segment)) return segment;
  final withRoom = _splitRoomTail(segment);
  if (withRoom == segment) return segment;
  final parts = withRoom.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return segment;
  parts[0] = _splitTeacherTail(parts[0]);
  return parts.join(' ');
}

/// 清理 OCR 或粘贴文本里混入课程名的周次和重复字符。
String _sanitizeName(String raw) {
  var name = raw.trim();
  // 括号中的重复字符。
  name = name.replaceAllMapped(
    RegExp(r'([（(])([\u4e00-\u9fa5])\2([）)])'),
    (m) => '${m.group(1)}${m.group(2)}${m.group(3)}',
  );
  // 尾部的周次残渣：数字、连字符、单双周标记
  name = name.replaceAll(RegExp(r'[\s\d\-~—到至单双周第。.,，]*$'), '');
  // 只剩括号或空
  name = name.replaceAll(RegExp(r'[（(\s]*$'), '');
  return name.trim();
}

/// 从行标签里取出节次区间：「第3-4节」「第一、二节」「第九、十一节」「第一二节」。
({int start, int end})? sectionRangeFromLabel(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  final arabic = _sectionRangeRe.firstMatch(text);
  if (arabic != null) {
    final a = int.parse(arabic.group(1)!);
    final b = int.parse(arabic.group(2)!);
    return (start: a < b ? a : b, end: a < b ? b : a);
  }
  // 中文标签常被折行，只剩「第一、二」甚至「第一」，没有「节」字。
  final loose = RegExp(
    r'^[|｜\s]*第\s*([一二三四五六七八九十]{1,3})\s*(?:[、,，~—‑-]\s*([一二三四五六七八九十]{1,3}))?',
  ).firstMatch(text);
  if (loose != null) {
    final a = _cnNumber(loose.group(1)!);
    final b = loose.group(2) == null ? a : _cnNumber(loose.group(2)!);
    if (a != null) {
      final end = b ?? a;
      return (start: a < end ? a : end, end: a < end ? end : a);
    }
  }
  final cn = _sectionCnRe.firstMatch(text);
  if (cn != null) {
    final a = _cnNumber(cn.group(1)!);
    final b = cn.group(2) == null ? a : _cnNumber(cn.group(2)!);
    if (a == null) return null;
    final end = b ?? a;
    return (start: a < end ? a : end, end: a < end ? end : a);
  }
  return null;
}

/// 从课表左侧的行标签里取出起始节次。
/// 支持「第3节」「第3、4节」「第三、四节」「第九、十一节」。
int? sectionFromLabel(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  final arabic = _sectionRangeRe.firstMatch(text);
  if (arabic != null) return int.parse(arabic.group(1)!);
  final single = _sectionSingleRe.firstMatch(text);
  if (single != null) return int.parse(single.group(1)!);
  final cn = _sectionCnRe.firstMatch(text);
  if (cn != null) return _cnNumber(cn.group(1)!);
  return null;
}

/// Parses one "course block" worth of text into a [Course].
/// Returns null when the line carries no recognisable course name.
Course? parseTimetableEntry(String raw, {required int index}) {
  final line = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (line.isEmpty) return null;

  var working = line;

  int weekday = 1;
  var hasStructure = false;
  final weekdayMatch = _weekdayRe.firstMatch(working);
  if (weekdayMatch != null) {
    hasStructure = true;
    weekday = _weekdayMap[weekdayMatch.group(1)!] ?? 1;
    working = working.replaceRange(weekdayMatch.start, weekdayMatch.end, ' ');
  }

  var startSection = 1;
  var endSection = 2;
  final rangeMatch = _sectionRangeRe.firstMatch(working);
  final cnRange = rangeMatch == null ? _sectionCnRe.firstMatch(working) : null;
  if (rangeMatch != null) {
    startSection = int.parse(rangeMatch.group(1)!);
    endSection = int.parse(rangeMatch.group(2)!);
    working = working.replaceRange(rangeMatch.start, rangeMatch.end, ' ');
  } else if (cnRange != null) {
    startSection = _cnNumber(cnRange.group(1)!) ?? 1;
    endSection = _cnNumber(cnRange.group(2) ?? '') ?? startSection;
    working = working.replaceRange(cnRange.start, cnRange.end, ' ');
  } else {
    final single = _sectionSingleRe.firstMatch(working);
    if (single != null) {
      startSection = int.parse(single.group(1)!);
      endSection = startSection;
      working = working.replaceRange(single.start, single.end, ' ');
    }
  }
  if (endSection < startSection) {
    final tmp = startSection;
    startSection = endSection;
    endSection = tmp;
  }
  startSection = startSection.clamp(1, 10);
  endSection = endSection.clamp(startSection, 10);

  var weeks = <int>[];
  final parenWeeks = _weeksParenRe.firstMatch(working);
  if (parenWeeks != null) {
    // 单双周标记可能写在周次前面，也可能写在后面：「(双)1-18周」「1-8周(单)」。
    final parity = parenWeeks.group(2) ?? _parityChipRe.firstMatch(working)?.group(1);
    weeks = _expandWeeks(parenWeeks.group(1)!, parity);
    working = working.replaceRange(parenWeeks.start, parenWeeks.end, ' ');
    // 周次之外的单双周标记（例如「(双) 1-18周」），用 replaceAll 清理，
    // 避免用已失效的下标二次切片。
    working = working.replaceAll(_parityChipRe, ' ');
  }
  final weeksMatch = weeks.isEmpty ? _weeksRe.firstMatch(working) : null;
  if (weeksMatch != null) {
    final from = int.parse(weeksMatch.group(1)!);
    final to = int.parse(weeksMatch.group(2)!);
    final parity = weeksMatch.group(3);
    for (var w = from; w <= to; w++) {
      if (parity == '单' && w.isEven) continue;
      if (parity == '双' && w.isOdd) continue;
      weeks.add(w);
    }
    working = working.replaceRange(weeksMatch.start, weeksMatch.end, ' ');
  } else if (weeks.isEmpty) {
    // 兜底：OCR 常把「周」认成「月 / 用 / 自」等形近字，导致上面的规则全部失配。
    // 只要行里还能找到「a-b」这种范围，就按周次范围展开（1-30 周内才收）。
    final looseRange = RegExp(r'(\d{1,2})\s*[-~—到至]\s*(\d{1,2})').firstMatch(working);
    if (looseRange != null) {
      final from = int.parse(looseRange.group(1)!);
      final to = int.parse(looseRange.group(2)!);
      if (from >= 1 && to <= 30 && from <= to) {
        for (var w = from; w <= to; w++) {
          weeks.add(w);
        }
        working = working.replaceRange(looseRange.start, looseRange.end, ' ');
      }
    }
    final single = _weekSingleRe.firstMatch(working);
    if (single != null) {
      weeks = <int>[int.parse(single.group(1)!)];
      working = working.replaceRange(single.start, single.end, ' ');
    }
  }
  if (parenWeeks != null || weeksMatch != null || _weekSingleRe.hasMatch(line)) {
    hasStructure = true;
  }
  if (weeks.isEmpty) {
    weeks = List<int>.generate(16, (i) => i + 1);
  }

  // Timetable headers, semester titles and stray annotation lines carry no
  // weekday and no week range — keep them out of the course list.
  if (!hasStructure) return null;

  final tokens = working
      .split(RegExp(r'[\s|,，;；]+'))
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return null;

  // Re-split any name·teacher·room that arrived glued together.
  working = tokens.map(_normalizeGlue).join(' ');
  final split = working
      .split(RegExp(r'\s+'))
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  var room = '';
  var teacher = '';
  var campus = '';
  final rest = <String>[];
  for (var i = 0; i < split.length; i++) {
    final token = split[i];
    // 括号内的校区名归入教室。
    final campusOnly = _campusRe.firstMatch(token);
    if (campusOnly != null && campusOnly.group(0) == token) {
      campus = campusOnly.group(1)!;
      continue;
    }
    // The first token is the course name; never mistake it for a teacher.
    if (room.isEmpty && _looksLikeRoom(_fixRoomDigits(token))) {
      var value = _fixRoomDigits(token);
      // 拆开相连的教室和校区。
      final inlineCampus = _campusRe.firstMatch(value);
      if (inlineCampus != null) {
        campus = inlineCampus.group(1)!;
        value = value.replaceRange(inlineCampus.start, inlineCampus.end, '').trim();
      }
      room = value;
    } else if (i != 0 && teacher.isEmpty && _teacherRe.hasMatch(token)) {
      teacher = token;
    } else {
      rest.add(token);
    }
  }
  if (room.isNotEmpty && campus.isNotEmpty) {
    room = '$room·$campus';
  }
  var name = _sanitizeName(rest.isEmpty ? split.first : rest.join(''));
  if (name.isEmpty) return null;
  // 教室和课名相同时优先保留课名。
  if (room == name) room = '';

  return Course(
    id: newId('c'),
    name: name,
    teacher: teacher,
    room: room,
    weekday: weekday,
    startSection: startSection,
    endSection: endSection,
    weeks: weeks,
    colorIndex: index % 8,
    remindBeforeMinutes: 20,
  );
}

TimetableParseResult parseTimetable(String raw) {
  final lines = raw
      .split(RegExp(r'[\r\n]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final courses = <Course>[];
  final skipped = <String>[];
  for (final line in lines) {
    final course = parseTimetableEntry(line, index: courses.length);
    if (course == null) {
      skipped.add(line);
    } else {
      _mergeInto(courses, course);
    }
  }
  for (var i = 0; i < courses.length; i++) {
    courses[i].colorIndex = i % 8;
  }
  return TimetableParseResult(courses: courses, lines: lines.length, skipped: skipped);
}

/// Folds a freshly parsed block into the running list: identical blocks are
/// dropped, and back-to-back sections of the same course become one block so the
/// week grid shows a single taller card instead of two stacked ones.
void _mergeInto(List<Course> courses, Course next) {
  for (var i = 0; i < courses.length; i++) {
    final existing = courses[i];
    final sameCourse = existing.name == next.name &&
        existing.room == next.room &&
        existing.teacher == next.teacher &&
        existing.weekday == next.weekday &&
        existing.weeks.length == next.weeks.length &&
        existing.weeks.join(',') == next.weeks.join(',');
    if (!sameCourse) continue;
    if (existing.startSection == next.startSection && existing.endSection == next.endSection) {
      return;
    }
    final adjacent = existing.endSection + 1 == next.startSection ||
        next.endSection + 1 == existing.startSection;
    if (adjacent) {
      existing.startSection =
          existing.startSection < next.startSection ? existing.startSection : next.startSection;
      existing.endSection =
          existing.endSection > next.endSection ? existing.endSection : next.endSection;
      return;
    }
  }
  courses.add(next);
}
