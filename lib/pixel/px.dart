import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

/// '#rrggbb' → Color.
Color hex(String s) => Color(int.parse('FF${s.substring(1)}', radix: 16));

/// Deterministischer 32-Bit-Hash (wie `hash()` in den Mockups).
int hash2(int a, int b) {
  var h = (a * 374761393 + b * 668265263) & 0xFFFFFFFF;
  h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
  return (h ^ (h >> 16)) & 0xFFFFFFFF;
}

/// 4×4-Bayer-Matrix fürs Dithering.
const bayer = [
  [0, 8, 2, 10],
  [12, 4, 14, 6],
  [3, 11, 1, 9],
  [15, 7, 13, 5],
];

/// Zeichnet echte Pixel in Welt-Einheiten (1 Einheit = 1 Pixel).
/// Einzelne Pixel werden gesammelt und je Farbe in einem Aufruf gezeichnet;
/// vor jedem Rechteck wird geleert, damit die Reihenfolge stimmt.
class Px {
  Px(this.canvas);

  final Canvas canvas;
  final Map<int, List<double>> _points = {};
  final Paint _rect = Paint();
  final Paint _point = Paint()
    ..strokeWidth = 1
    ..strokeCap = StrokeCap.square;

  void px(num x, num y, Color c) {
    (_points[c.toARGB32()] ??= <double>[])
      ..add(x.floorToDouble() + 0.5)
      ..add(y.floorToDouble() + 0.5);
  }

  void rect(num x, num y, num w, num h, Color c) {
    if (w <= 0 || h <= 0) return;
    flush();
    _rect.color = c;
    canvas.drawRect(
      Rect.fromLTWH(
        x.floorToDouble(),
        y.floorToDouble(),
        w.toDouble(),
        h.toDouble(),
      ),
      _rect,
    );
  }

  /// Sprite aus Zeichen-Raster direkt zeichnen (für statische Bilder).
  void spr(List<String> rows, Map<String, Color> pal, num x, num y) {
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final col = pal[row[c]];
        if (col != null) px(x + c, y + r, col);
      }
    }
  }

  void image(
    ui.Image img,
    num x,
    num y, {
    bool flip = false,
    double scale = 1,
  }) {
    flush();
    drawPixelImage(
      canvas,
      img,
      x.toDouble(),
      y.toDouble(),
      flip: flip,
      scale: scale,
    );
  }

  void flush() {
    if (_points.isEmpty) return;
    for (final e in _points.entries) {
      _point.color = Color(e.key);
      canvas.drawRawPoints(
        PointMode.points,
        Float32List.fromList(e.value),
        _point,
      );
    }
    _points.clear();
  }
}

final _imagePaint = Paint()..filterQuality = FilterQuality.none;

void drawPixelImage(
  Canvas canvas,
  ui.Image img,
  double x,
  double y, {
  bool flip = false,
  double scale = 1,
}) {
  final ox = x.roundToDouble();
  final oy = y.roundToDouble();
  if (!flip && scale == 1) {
    canvas.drawImage(img, Offset(ox, oy), _imagePaint);
    return;
  }
  canvas.save();
  canvas.translate(ox + (flip ? img.width * scale : 0), oy);
  canvas.scale(flip ? -scale : scale, scale);
  canvas.drawImage(img, Offset.zero, _imagePaint);
  canvas.restore();
}

/// Sprite als Zeichen-Raster plus Palette. Das Bild wird beim ersten
/// Gebrauch einmal gerendert und dann wiederverwendet.
class PixelSprite {
  PixelSprite(this.rows, Map<String, String> palette)
    : pal = palette.map((k, v) => MapEntry(k, hex(v)));

  PixelSprite._(this.rows, this.pal);

  final List<String> rows;
  final Map<String, Color> pal;

  int get width => rows.fold(0, (m, r) => max(m, r.length));
  int get height => rows.length;

  late final ui.Image image = _render();

  ui.Image _render() {
    final rec = ui.PictureRecorder();
    final p = Px(Canvas(rec))..spr(rows, pal, 0, 0);
    p.flush();
    return rec.endRecording().toImageSync(width, height);
  }

  /// Gleiches Raster, andere Farben (z. B. Haarfarbe).
  PixelSprite recolor(Map<String, String> overrides) => PixelSprite._(rows, {
    ...pal,
    ...overrides.map((k, v) => MapEntry(k, hex(v))),
  });

  void draw(Canvas canvas, double x, double y, {bool flip = false}) =>
      drawPixelImage(canvas, image, x, y, flip: flip);
}
