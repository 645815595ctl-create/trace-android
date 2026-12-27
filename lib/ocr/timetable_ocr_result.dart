import '../data/models.dart';

/// 一次课表截图识别的结果。
class TimetableOcrResult {
  const TimetableOcrResult({
    required this.courses,
    this.note,
  });

  final List<Course> courses;

  /// 失败或降级时的说明，供界面直接展示给用户。
  final String? note;

  bool get ok => courses.isNotEmpty;
}
