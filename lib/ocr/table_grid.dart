import 'package:image/image.dart' as img;

/// 用像素找表格线，把课表切成一个个格子。
///
/// 为什么要自己找线：ML Kit 的中文识别会把「同一视觉行」的文字并成一条，
/// 表格又正好是「一行里横排七个格子」，于是相邻两列必然粘连。
/// 教务系统的课表截图里表格线是实的，直接从像素上找线比让 OCR 猜版面可靠得多。
class TableGrid {
  TableGrid({required this.vertical, required this.horizontal});

  final List<int> vertical;
  final List<int> horizontal;

  bool get usable => vertical.length >= 6 && horizontal.length >= 3;

  /// 单元格：列 0 是「节次」标签列，1..7 对应周一到周日。
  List<img.Image> cropCells(img.Image source, {int pad = 0}) {
    final cells = <img.Image>[];
    for (var row = 0; row < horizontal.length - 1; row++) {
      for (var column = 0; column < vertical.length - 1; column++) {
        final left = (vertical[column] + pad).clamp(0, source.width - 1);
        final right = (vertical[column + 1] - pad).clamp(
          left + 1,
          source.width,
        );
        final top = (horizontal[row] + pad).clamp(0, source.height - 1);
        final bottom = (horizontal[row + 1] - pad).clamp(
          top + 1,
          source.height,
        );
        cells.add(
          img.copyCrop(
            source,
            x: left,
            y: top,
            width: right - left,
            height: bottom - top,
          ),
        );
      }
    }
    return cells;
  }

  /// 从像素里找横竖线。
  ///
  /// 表格线是「细、长、比周围暗一点」的东西：整行/整列上大量像素略暗于背景。
  /// 用这个特征做投影即可，不需要真的做边缘检测。
  static TableGrid? detect(img.Image source) {
    final width = source.width;
    final height = source.height;
    if (width < 200 || height < 100) return null;

    final gray = img.grayscale(source);

    // 每列有多少个「偏暗」像素 —— 表格线会让这一列几乎整列都偏暗。
    final columnInk = List<int>.filled(width, 0);
    final rowInk = List<int>.filled(height, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = gray.getPixel(x, y);
        final value = pixel.r.toInt();
        if (value < 235) {
          columnInk[x] += 1;
          rowInk[y] += 1;
        }
      }
    }

    // 横线：整行里超过一半的像素偏暗。竖线：整列里超过 30% 偏暗（表格高度只占页面一部分）。
    final horizontal = _clusters(
      rowInk,
      threshold: (width * 0.55).round(),
      minGap: 6,
    );
    final vertical = _clusters(
      columnInk,
      threshold: (height * 0.22).round(),
      minGap: 6,
    );
    if (vertical.length < 6 || horizontal.length < 3) return null;

    final grid = TableGrid(vertical: vertical, horizontal: horizontal);
    return grid.usable ? grid : null;
  }

  /// 把「连续命中的下标」压成中心点，避免一条 2px 的线被算成两条。
  static List<int> _clusters(
    List<int> hits, {
    required int threshold,
    required int minGap,
  }) {
    final result = <int>[];
    var start = -1;
    for (var i = 0; i < hits.length; i++) {
      final on = hits[i] >= threshold;
      if (on && start < 0) {
        start = i;
      } else if (!on && start >= 0) {
        if (i - start >= 1) {
          result.add((start + i - 1) ~/ 2);
        }
        start = -1;
      }
    }
    if (start >= 0) result.add((start + hits.length - 1) ~/ 2);

    // 合并离得太近的线（表格线常有 1-2px 的双线）。
    final merged = <int>[];
    for (final value in result) {
      if (merged.isEmpty || value - merged.last > minGap) {
        merged.add(value);
      } else {
        merged[merged.length - 1] = (merged.last + value) ~/ 2;
      }
    }
    return merged;
  }
}
