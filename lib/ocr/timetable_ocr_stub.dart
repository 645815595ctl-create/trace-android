import 'dart:typed_data';

import '../data/models.dart';
import 'timetable_ocr_result.dart';

const bool ocrSupported = false;

Future<TimetableOcrResult> recognizeTimetableImage(Uint8List bytes) async {
  return const TimetableOcrResult(
    courses: <Course>[],
    note: '网页版暂不支持设备端文字识别，请在手机 App 里导入课表截图。',
  );
}
