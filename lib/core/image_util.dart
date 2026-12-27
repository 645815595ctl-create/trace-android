import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Picks images from the gallery and returns compressed data-URIs so the whole
/// prototype can persist without a file-storage layer.
Future<List<String>> pickImages({int limit = 9}) async {
  try {
    final picker = ImagePicker();
    if (limit < 1) return const <String>[];
    final List<XFile> files;
    if (limit == 1) {
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return const <String>[];
      files = [file];
    } else {
      files = await picker.pickMultiImage(limit: limit);
    }
    if (files.isEmpty) return const <String>[];
    final result = <String>[];
    for (final file in files.take(limit)) {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) continue;
      final compressed = await compute(_compress, bytes);
      if (compressed == null) continue;
      result.add('data:image/jpeg;base64,${base64Encode(compressed)}');
    }
    return result;
  } catch (error) {
    debugPrint('pickImages failed: ${error.runtimeType}');
    return const <String>[];
  }
}

Uint8List? _compress(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    const maxSide = 1400.0;
    final longest = math.max(decoded.width, decoded.height).toDouble();
    final resized = longest > maxSide
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? maxSide.toInt() : null,
            height: decoded.height > decoded.width ? maxSide.toInt() : null,
            interpolation: img.Interpolation.linear,
          )
        : decoded;
    return img.encodeJpg(resized, quality: 82);
  } catch (error) {
    debugPrint('compress failed: ${error.runtimeType}');
    return null;
  }
}

/// OCR 图像预处理增强：提高对比度、锐化、调整亮度，改善小字号/低质量截图的识别率。
/// 专门针对教务系统课表截图的常见问题：字号小、对比度低、有 JPEG 压缩噪点。
img.Image enhanceForOcr(img.Image source) {
  var enhanced = source;

  // 1. 对比度增强 + 亮度微调：让浅灰文字与白底更分明，同时防止过曝。
  //    adjustColor 的 brightness 参数：1.0 = 不变，< 1.0 变暗，> 1.0 变亮。
  //    contrast 参数：1.0 = 不变，> 1.0 增强对比度。
  //    提高对比度到 1.4 （40% 增强），进一步改善边缘检测。
  enhanced = img.adjustColor(
    enhanced,
    contrast: 1.4,     // 增强 40% 对比度（从 1.3 提升）
    brightness: 0.92,  // 降低 8% 亮度，防止过曝（从 0.95 调整）
  );

  // 2. 锐化：补偿 JPEG 压缩 + 缩放带来的模糊，让笔画边缘更清晰。
  //    使用拉普拉斯算子（Laplacian）锐化核。
  enhanced = img.convolution(
    enhanced,
    filter: <double>[
       0, -1,  0,
      -1,  5, -1,
       0, -1,  0,
    ],
    div: 1,
  );

  return enhanced;
}
