import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Richtungen, in die sich die Lücke bewegt: 0 hoch, 1 rechts, 2 runter,
/// 3 links.
const _dr = [-1, 0, 1, 0];
const _dc = [0, 1, 0, -1];

/// Parameter eines Rangs (ux-spec 8.7.2, Schiebepuzzle).
class SchiebeRang {
  const SchiebeRang({
    required this.n,
    required this.zahlen,
    this.mischzuege = 0,
    this.mindestLoesung = 0,
  });

  /// Raster n × n (seit D16 immer 3; die Ansichten können auch 4).
  final int n;

  /// Zahl-Ecke in jedem Teil (R0–R4).
  final bool zahlen;

  /// > 0: Aufgabe entsteht durch so viele zufällige Züge vom gelösten Bild
  /// aus (ohne Rücknahme).
  final int mischzuege;

  /// > 0: volle Zufallsmischung (nur lösbare), die kürzeste Lösung hat
  /// mindestens so viele Züge.
  final int mindestLoesung;
}

/// Schiebepuzzle (ux-spec 8.1.1): Das Bild wieder ganz machen. Die Lücke ist
/// das letzte Teil (Nummer n²−1), unten rechts im gelösten Zustand.
class SchiebePuzzle extends Puzzle {
  SchiebePuzzle._(
    this.rang,
    this.cfg,
    this.bild,
    this.board,
    this.referenz,
    this._pfad,
  );

  /// Kurve nach D16, immer 3×3 (nie 4×4): R0 4 Mischzüge · R1 6 · R2 10 ·
  /// R3 14 · R4 20 (R0–R4 mit Zahlen, Mischzüge vom gelösten Bild aus ohne
  /// Rücknahme) · R5 volle Mischung, kürzeste Lösung ≥ 14 · R6 ≥ 20 (beide
  /// ohne Zahlen).
  static const tabelle = [
    SchiebeRang(n: 3, zahlen: true, mischzuege: 4),
    SchiebeRang(n: 3, zahlen: true, mischzuege: 6),
    SchiebeRang(n: 3, zahlen: true, mischzuege: 10),
    SchiebeRang(n: 3, zahlen: true, mischzuege: 14),
    SchiebeRang(n: 3, zahlen: true, mischzuege: 20),
    SchiebeRang(n: 3, zahlen: false, mindestLoesung: 14),
    SchiebeRang(n: 3, zahlen: false, mindestLoesung: 20),
  ];

  /// Anzahl der Bilder (Wolkenwiese, Spielzimmer, Unterwasser,
  /// Süßigkeitenwald, Begleiter, Grummel).
  static const bilder = 6;

  /// Zuletzt gezeigtes Bild, damit nie zweimal dasselbe kommt.
  static int _letztesBild = -1;

  factory SchiebePuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    final n = cfg.n;
    final size = n * n;
    final bild = _letztesBild < 0
        ? rng.nextInt(bilder)
        : (_letztesBild + 1 + rng.nextInt(bilder - 1)) % bilder;
    _letztesBild = bild;

    if (cfg.mischzuege > 0) {
      while (true) {
        final board = List.generate(size, (i) => i);
        var blank = size - 1;
        final zuege = <int>[];
        var letzte = -1;
        while (zuege.length < cfg.mischzuege) {
          final d = rng.nextInt(4);
          if (letzte >= 0 && d == (letzte + 2) % 4) continue;
          final r = blank ~/ n + _dr[d], c = blank % n + _dc[d];
          if (r < 0 || r >= n || c < 0 || c >= n) continue;
          final np = r * n + c;
          board[blank] = board[np];
          board[np] = size - 1;
          blank = np;
          zuege.add(d);
          letzte = d;
        }
        if (_geloest(board)) continue;
        // Rückweg: die Züge rückwärts, jeweils in Gegenrichtung.
        final pfad = [for (final d in zuege.reversed) (d + 2) % 4];
        return SchiebePuzzle._(rang, cfg, bild, board, zuege.length, pfad);
      }
    }

    // Volle Zufallsmischung, aber nur lösbare (3×3: gerade Fehlstände).
    while (true) {
      final board = List.generate(size, (i) => i)..shuffle(rng);
      if (!loesbar(board, n)) {
        // Zwei Teile (nicht die Lücke) tauschen macht sie lösbar.
        final a = board.indexWhere((v) => v != size - 1);
        final b = board.indexWhere((v) => v != size - 1, a + 1);
        final t = board[a];
        board[a] = board[b];
        board[b] = t;
      }
      if (_geloest(board)) continue;
      final pfad = loese(board, n);
      if (pfad.length < cfg.mindestLoesung) continue;
      return SchiebePuzzle._(rang, cfg, bild, board, pfad.length, pfad);
    }
  }

  static bool _geloest(List<int> b) {
    for (var i = 0; i < b.length; i++) {
      if (b[i] != i) return false;
    }
    return true;
  }

  /// Fehlstände (ohne die Lücke).
  static int fehlstaende(List<int> board) {
    final lueck = board.length - 1;
    var count = 0;
    for (var i = 0; i < board.length; i++) {
      if (board[i] == lueck) continue;
      for (var j = i + 1; j < board.length; j++) {
        if (board[j] != lueck && board[i] > board[j]) count++;
      }
    }
    return count;
  }

  /// Ist die Mischung lösbar? 3×3 (ungerade Breite): gerade Zahl Fehlstände.
  /// 4×4: (Fehlstände + Reihe der Lücke von unten, 1 = unten) ungerade.
  static bool loesbar(List<int> board, int n) {
    final inv = fehlstaende(board);
    if (n.isOdd) return inv.isEven;
    final reiheVonUnten = n - board.indexOf(board.length - 1) ~/ n;
    return (inv + reiheVonUnten).isOdd;
  }

  /// Kürzeste Lösung (Folge von Lückenbewegungen, 0 hoch, 1 rechts, 2 runter,
  /// 3 links) per IDA* mit Manhattan-Abstand. Nur für 3×3 gedacht (4×4 kann
  /// sehr lange dauern).
  static List<int> loese(List<int> start, int n) {
    final b = [...start];
    final lueck = n * n - 1;
    var blank = b.indexOf(lueck);
    var h = 0;
    for (var i = 0; i < b.length; i++) {
      if (b[i] != lueck) {
        h += (i ~/ n - b[i] ~/ n).abs() + (i % n - b[i] % n).abs();
      }
    }
    final pfad = <int>[];

    int suche(int g, int grenze, int letzte) {
      final f = g + h;
      if (f > grenze) return f;
      if (h == 0) return -1;
      var kleinste = 1 << 30;
      for (var d = 0; d < 4; d++) {
        if (letzte >= 0 && d == (letzte + 2) % 4) continue;
        final r = blank ~/ n + _dr[d], c = blank % n + _dc[d];
        if (r < 0 || r >= n || c < 0 || c >= n) continue;
        final np = r * n + c;
        final teil = b[np];
        final alt = (np ~/ n - teil ~/ n).abs() + (np % n - teil % n).abs();
        final neu =
            (blank ~/ n - teil ~/ n).abs() + (blank % n - teil % n).abs();
        final alteLuecke = blank;
        b[blank] = teil;
        b[np] = lueck;
        blank = np;
        h += neu - alt;
        pfad.add(d);
        final t = suche(g + 1, grenze, d);
        if (t == -1) return -1;
        if (t < kleinste) kleinste = t;
        pfad.removeLast();
        h -= neu - alt;
        blank = alteLuecke;
        b[np] = teil;
        b[blank] = lueck;
      }
      return kleinste;
    }

    var grenze = h;
    while (true) {
      final t = suche(0, grenze, -1);
      if (t == -1) return pfad;
      grenze = t;
    }
  }

  @override
  MinigameType get type => MinigameType.schiebepuzzle;
  @override
  final int rang;
  final SchiebeRang cfg;

  /// Welches der 6 Bilder (0–5).
  final int bild;

  /// `board[platz] = Teil`; das Teil `n²−1` ist die Lücke.
  final List<int> board;

  /// Länge der Lösung, an der die Züge des Kindes gemessen werden (3×3 mit
  /// Zufallsmischung: kürzeste Lösung, sonst die Länge der Mischung).
  final int referenz;

  /// Ein Lösungsweg von hier aus (für die Hilfe), Lückenbewegungen.
  final List<int> _pfad;

  /// Züge (Tipps) des Kindes.
  int moves = 0;

  int get n => cfg.n;
  int get size => n * n;
  int get blank => board.indexOf(size - 1);
  bool get zahlen => cfg.zahlen;

  /// Rest des Lösungswegs (nur Länge, für Tests).
  int get restweg => _pfad.length;

  @override
  bool get solved => _geloest(board);

  /// Liegt [pos] in derselben Reihe oder Spalte wie die Lücke (und ist nicht
  /// die Lücke)?
  bool kannSchieben(int pos) {
    final b = blank;
    if (pos == b || pos < 0 || pos >= size) return false;
    return pos ~/ n == b ~/ n || pos % n == b % n;
  }

  /// Das Kind tippt ein Teil: alle Teile zwischen ihm und der Lücke rutschen
  /// zusammen einen Schritt, das ist **ein** Zug. Ohne Wirkung (false), wenn
  /// das Teil nicht in Reihe oder Spalte der Lücke liegt.
  bool tap(int pos) {
    if (solved || !kannSchieben(pos)) return false;
    final b = blank;
    final d = pos ~/ n < b ~/ n
        ? 0
        : pos ~/ n > b ~/ n
        ? 2
        : (pos % n > b % n ? 1 : 3);
    final schritte = d.isEven
        ? (pos ~/ n - b ~/ n).abs()
        : (pos % n - b % n).abs();
    for (var k = 0; k < schritte; k++) {
      _schritt(d);
    }
    moves++;
    return true;
  }

  /// Lücke einen Schritt in Richtung [d]; hält den Lösungsweg aktuell.
  void _schritt(int d) {
    final b = blank;
    final np = (b ~/ n + _dr[d]) * n + b % n + _dc[d];
    board[b] = board[np];
    board[np] = size - 1;
    if (_pfad.isNotEmpty && _pfad.first == d) {
      _pfad.removeAt(0);
    } else {
      _pfad.insert(0, (d + 2) % 4);
    }
  }

  /// Teil, das der Lösungsweg als Nächstes schiebt (Platz), oder -1. Dient
  /// den Tests, um ein Rätsel durch Antippen zu lösen.
  int get hinweisPlatz {
    if (solved || _pfad.isEmpty) return -1;
    final b = blank;
    final d = _pfad.first;
    return (b ~/ n + _dr[d]) * n + b % n + _dc[d];
  }

  /// „Fehler“ für den Rang (8.1.5): Züge Z gegenüber der Lösung L:
  /// Z ≤ 2·L → 0, ≤ 3·L → 1, ≤ 4·L → 2, sonst 3.
  @override
  int get mistakes {
    final l = max(1, referenz);
    final base = moves <= 2 * l
        ? 0
        : moves <= 3 * l
        ? 1
        : moves <= 4 * l
        ? 2
        : 3;
    return base;
  }

  /// Die Hilfe schiebt alle Teile an ihren Platz (nicht als Zug des Kindes).
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    for (var i = 0; i < board.length; i++) {
      board[i] = i;
    }
    _pfad.clear();
    return true;
  }
}
