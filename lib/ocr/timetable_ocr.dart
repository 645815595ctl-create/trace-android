import 'dart:typed_data';

import 'timetable_ocr_result.dart';
import 'timetable_ocr_stub.dart' if (dart.library.io) 'timetable_ocr_mobile.dart' as impl;

export 'timetable_ocr_result.dart';

/// 当前平台是否支持设备端课表识别（Web 不支持）。
bool get ocrSupported => impl.ocrSupported;

/// 识别课表截图，返回可以被人工校正的课程草稿。
Future<TimetableOcrResult> recognizeTimetableImage(Uint8List bytes) =>
    impl.recognizeTimetableImage(bytes);
