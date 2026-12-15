import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

// Coordinates on the 1280 × 720 equipment screen. The first two values are
// indented less than the five substats, whose right edge is at x = 1225.
const _rowCenters = [166, 191, 215, 238, 261, 285, 308];
const _labelLeft = 1029;
const _numberRight = 1225;

typedef _Band = ({double center, int right});

/// The source rectangle corresponding to the OCR template. It may extend
/// beyond the input when the user pasted only the detail panel.
Rect locateEchoScreenshot(Uint8List rgba, int width, int height) {
  bool isText(int x, int y) {
    final offset = (y * width + x) * 4;
    final green = rgba[offset + 1];
    return green >= 140 &&
        (rgba[offset] - green).abs() < 36 &&
        (rgba[offset + 2] - green).abs() < 36;
  }

  // Project the end of each line onto the y axis. Looking for repeated right
  // edges keeps the bright character art and the inventory out of the fit.
  final ends = Int32List(height);
  for (var y = 0; y < height; y++) {
    for (var x = width - 1; x >= width ~/ 2; x--) {
      if (isText(x, y)) {
        ends[y] = x + 1;
        break;
      }
    }
  }

  Rect? best;
  var bestScore = 0.0;
  // Overlapping windows allow for antialiasing and the different indentation
  // of the main stats. The search bitmap is bounded to 720 pixels in height.
  for (var right = width; right >= width ~/ 2; right -= 10) {
    final bands = _numberBands(ends, right);
    for (var first = 0; first + 5 < bands.length; first++) {
      // Permit one missing value and isolated noise between the rows.
      for (
        var last = first + 5;
        last < math.min(first + 9, bands.length);
        last++
      ) {
        final fit = _fitRows(bands, first, last, width);
        if (fit == null) continue;
        final (:top, :scaleY, :rows, :end, :error) = fit;
        final label = _findLabelStart(isText, end, rows, scaleY, height);
        if (label == null) continue;
        final score = rows.length * 10 - error + label.score;
        if (score <= bestScore) continue;
        bestScore = score;
        final measuredX = (end - label.x) / (_numberRight - _labelLeft);
        final scaleX = (measuredX - scaleY).abs() < .025 * scaleY
            ? scaleY
            : measuredX;
        best = Rect.fromLTWH(
          end - _numberRight * scaleX,
          top,
          1280 * scaleX,
          720 * scaleY,
        );
      }
    }
  }

  // Snap to the game viewport when it agrees with both measured columns.
  // This preserves exact crops for full screenshots as well as black bars.
  final full = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  final visible = _contentBounds(rgba, width, height);
  Rect alignRight(Rect rect) => Rect.fromLTWH(
    rect.right - rect.height * 1280 / 720,
    rect.top,
    rect.height * 1280 / 720,
    rect.height,
  );
  if (best == null) {
    return (visible.width / visible.height - 16 / 9).abs() < .08
        ? visible
        : alignRight(visible);
  }
  for (final rect in [alignRight(full), full, alignRight(visible), visible]) {
    if (_samePanel(best, rect)) return rect;
  }
  return best;
}

typedef _RowFit = ({
  double top,
  double scaleY,
  List<double> rows,
  int end,
  double error,
});

_RowFit? _fitRows(List<_Band> bands, int first, int last, int width) {
  _RowFit? best;
  // With six visible values, either endpoint can be missing. The gap after
  // the first stat and the inset of the five substats distinguish the shifts.
  for (final (firstRow, lastRow) in const [(0, 6), (1, 6), (0, 5)]) {
    final anchor = bands[first].center;
    final measuredY =
        (bands[last].center - anchor) /
        (_rowCenters[lastRow] - _rowCenters[firstRow]);
    final scaleY = (measuredY - 1).abs() < .01 ? 1.0 : measuredY;
    if (scaleY < .36 || scaleY * 190 > width) continue;
    final top = anchor - _rowCenters[firstRow] * scaleY;
    final rows = <double>[];
    final edges = <int>[];
    var error = 0.0;
    var secondRight = 0;
    var index = first;
    for (var row = firstRow; row <= lastRow; row++) {
      final expected = top + _rowCenters[row] * scaleY;
      while (index < last && bands[index].center < expected - 4 * scaleY) {
        index++;
      }
      final band = bands[index];
      final delta = (band.center - expected).abs();
      if (delta > 4 * scaleY) continue;
      if (rows.length == 1) secondRight = band.right;
      rows.add(band.center);
      if (row >= 2) edges.add(band.right);
      error += delta / scaleY;
    }
    if (rows.length < 6) continue;
    edges.sort();
    final end = edges[edges.length ~/ 2];

    if (lastRow - firstRow == 5) {
      final secondInset = (secondRight - end) / scaleY;
      error += (secondInset - (firstRow == 0 ? 4 : 0)).abs().clamp(0, 4);
    }
    final fit = (top: top, scaleY: scaleY, rows: rows, end: end, error: error);
    if (rows.length == _rowCenters.length) return fit;
    if (best == null || error < best.error) best = fit;
  }
  return best;
}

List<_Band> _numberBands(Int32List ends, int right) {
  final height = ends.length;
  final bands = <_Band>[];
  var start = -1;
  var last = -1;
  var edge = 0;
  for (var y = 0; y <= height; y++) {
    if (y < height && ends[y] > 0 && ends[y] <= right && ends[y] > right - 24) {
      if (start < 0) start = y;
      edge = math.max(edge, ends[y]);
      last = y;
    } else if (start >= 0 && (y == height || y - last > 1)) {
      if (last - start >= 2) {
        bands.add((center: (start + last + 1) / 2, right: edge));
      }
      start = -1;
      edge = 0;
    }
  }
  return bands;
}

bool _samePanel(Rect measured, Rect candidate) {
  final tolerance = 4 * candidate.height / 720;
  double dx(int x) =>
      (measured.left -
              candidate.left +
              x * (measured.width - candidate.width) / 1280)
          .abs();
  double dy(int y) =>
      (measured.top -
              candidate.top +
              y * (measured.height - candidate.height) / 720)
          .abs();
  return dx(_labelLeft) < tolerance &&
      dx(_numberRight) < tolerance &&
      dy(_rowCenters.first) < tolerance &&
      dy(_rowCenters.last) < tolerance;
}

Rect _contentBounds(Uint8List rgba, int width, int height) {
  bool blackLine(int position, {required bool vertical}) {
    final length = vertical ? height : width;
    final step = math.max(1, length ~/ 40);
    for (var i = 0; i < length; i += step) {
      final offset =
          (vertical ? i * width + position : position * width + i) * 4;
      if (rgba[offset] > 12 || rgba[offset + 1] > 12 || rgba[offset + 2] > 12) {
        return false;
      }
    }
    return true;
  }

  var left = 0;
  var right = width;
  var top = 0;
  var bottom = height;
  while (left < width && blackLine(left, vertical: true)) {
    left++;
  }
  while (right > left && blackLine(right - 1, vertical: true)) {
    right--;
  }
  while (top < height && blackLine(top, vertical: false)) {
    top++;
  }
  while (bottom > top && blackLine(bottom - 1, vertical: false)) {
    bottom--;
  }
  if (right <= left || bottom <= top) {
    return Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  }
  return Rect.fromLTRB(
    left.toDouble(),
    top.toDouble(),
    right.toDouble(),
    bottom.toDouble(),
  );
}

// Find the common gap between the icons and the labels. Measuring this second
// anchor independently also handles screenshots resized non-proportionally.
({int x, double score})? _findLabelStart(
  bool Function(int, int) isText,
  int end,
  List<double> rows,
  double scale,
  int height,
) {
  final start = math.max(0, end - (320 * scale).round());
  final stop = end - (90 * scale).round();
  if (stop <= start) return null;
  final coverage = Uint8List(stop - start);
  for (final center in rows) {
    final top = math.max(0, (center - 7 * scale).round());
    final bottom = math.min(height, (center + 7 * scale).round());
    for (var x = start; x < stop; x++) {
      for (var y = top; y < bottom; y++) {
        if (isText(x, y)) {
          coverage[x - start]++;
          break;
        }
      }
    }
  }
  var bestScore = 0.0;
  var bestX = -1;
  for (var i = 0; i < coverage.length; i++) {
    if (coverage[i] < 3) continue;
    final x = start + i;
    final scaleX = (end - x) / (_numberRight - _labelLeft);
    final gap = (6 * scaleX).round();
    final span = (21 * scaleX).round();
    if (i < gap || i + span > coverage.length || span < 1) continue;
    var ink = 0;
    for (var j = i; j < i + span; j++) {
      ink += coverage[j];
    }
    var before = 0;
    for (var j = i - gap; j < i; j++) {
      before += coverage[j];
    }
    final score = ink / span - before / gap - (scaleX / scale - 1).abs();
    if (score > bestScore) {
      bestScore = score;
      bestX = x;
    }
  }
  return bestScore >= 1.5 ? (x: bestX, score: bestScore) : null;
}
