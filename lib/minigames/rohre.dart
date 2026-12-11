import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Offene Seiten eines Rohrs als Bits.
const rohrN = 1, rohrO = 2, rohrS = 4, rohrW = 8;

const _bits = [rohrN, rohrO, rohrS, rohrW];
const _dx = [0, 1, 0, -1];
const _dy = [-1, 0, 1, 0];

int _gegenueber(int bit) => ((bit << 2) | (bit >> 2)) & 15;

/// Drehung im Uhrzeigersinn um 90°: N→O→S→W→N.
int rohrDrehen(int mask) => ((mask << 1) | (mask >> 3)) & 15;

/// Anzahl offener Seiten.
int rohrOeffnungen(int mask) =>
    (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1) + ((mask >> 3) & 1);

/// Gestalt eines Rohrs: Sackgasse (1 Öffnung), gerade, Ecke, T-Stück, Kreuz.
enum RohrForm { sackgasse, gerade, ecke, tStueck, kreuz }

RohrForm rohrForm(int mask) => switch (rohrOeffnungen(mask)) {
  1 => RohrForm.sackgasse,
  2 => (mask == (rohrN | rohrS) || mask == (rohrO | rohrW))
      ? RohrForm.gerade
      : RohrForm.ecke,
  3 => RohrForm.tStueck,
  _ => RohrForm.kreuz,
};

/// Parameter eines Rangs (ux-spec 8.7.2, Rohre verbinden).
class RohreRang {
  const RohreRang({
    required this.breite,
    required this.hoehe,
    required this.weg,
    this.tStuecke = 0,
    this.kreuze = 0,
    this.blindT = false,
  });

  final int breite;
  final int hoehe;

  /// Zahl der Wegstücke.
  final int weg;

  /// T-Stücke auf dem Weg, jedes mit einer Sackgasse.
  final int tStuecke;
  final int kreuze;

  /// Blindteile dürfen T-Stücke sein.
  final bool blindT;
}

/// Rohre verbinden (ux-spec 8.1.2): Der Strom soll vom Mond (links neben
/// Reihe [startReihe]) ins Glas (rechts neben Reihe [zielReihe]) fließen.
class RohrePuzzle extends Puzzle {
  RohrePuzzle._(
    this.rang,
    this.cfg,
    this.startReihe,
    this.zielReihe,
    this.mask,
    this.loesung,
    this.weg,
    this.minTipps,
  );

  /// Raster (Breite × Höhe) und Weg: R0 3×3/5 · R1 4×4/7 · R2 4×5/8 (+ 1 T) ·
  /// R3 5×5/9 (2 T, Blindteile) · R4 5×6/11 · R5 6×6/13 (+ Kreuze) · R6 6×7/15
  /// (3 Sackgassen).
  static const tabelle = [
    RohreRang(breite: 3, hoehe: 3, weg: 5),
    RohreRang(breite: 4, hoehe: 4, weg: 7),
    RohreRang(breite: 4, hoehe: 5, weg: 8, tStuecke: 1),
    RohreRang(breite: 5, hoehe: 5, weg: 9, tStuecke: 2, blindT: true),
    RohreRang(breite: 5, hoehe: 6, weg: 11, tStuecke: 2, blindT: true),
    RohreRang(
      breite: 6,
      hoehe: 6,
      weg: 13,
      tStuecke: 2,
      kreuze: 1,
      blindT: true,
    ),
    RohreRang(
      breite: 6,
      hoehe: 7,
      weg: 15,
      tStuecke: 3,
      kreuze: 2,
      blindT: true,
    ),
  ];

  factory RohrePuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    final w = cfg.breite, h = cfg.hoehe;
    while (true) {
      // 1. Der Weg zuerst: selbstvermeidende Linie von links nach rechts.
      final schritte = cfg.weg - 1;
      final reihen = <(int, int)>[
        for (var s = 0; s < h; s++)
          for (var z = 0; z < h; z++)
            if ((w - 1) + (s - z).abs() <= schritte &&
                (schritte - ((w - 1) + (s - z).abs())).isEven)
              (s, z),
      ]..shuffle(rng);
      if (reihen.isEmpty) continue;
      final (sr, zr) = reihen.first;
      final weg = _suche(w, h, sr, zr, cfg.weg, rng);
      if (weg == null) continue;

      // 2. Wegstücke mit ihrer Form.
      final loes = List<int>.filled(w * h, 0);
      final onPath = List<bool>.filled(w * h, false);
      for (var i = 0; i < weg.length; i++) {
        final (x, y) = weg[i];
        var m = 0;
        m |= i == 0 ? rohrW : _richtung(x, y, weg[i - 1]);
        m |= i == weg.length - 1 ? rohrO : _richtung(x, y, weg[i + 1]);
        loes[y * w + x] = m;
        onPath[y * w + x] = true;
      }
      final pathIdx = [for (final (x, y) in weg) y * w + x];

      // 3. Kreuze (ein Stück, das von allen Seiten verbindet).
      final kandidaten = [...pathIdx]..shuffle(rng);
      var kreuze = 0;
      for (final i in kandidaten) {
        if (kreuze == cfg.kreuze) break;
        loes[i] = 15;
        kreuze++;
      }

      // 4. T-Stücke: ein Abzweig in eine Sackgasse neben dem Weg.
      final sackgassen = <int, int>{}; // Zelle → Maske der Sackgasse
      var tCount = 0;
      for (final i in [...pathIdx]..shuffle(rng)) {
        if (tCount == cfg.tStuecke) break;
        if (loes[i] == 15) continue;
        final x = i % w, y = i ~/ w;
        final dirs = [0, 1, 2, 3]..shuffle(rng);
        for (final d in dirs) {
          final nx = x + _dx[d], ny = y + _dy[d];
          if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
          final ni = ny * w + nx;
          if (onPath[ni] || sackgassen.containsKey(ni)) continue;
          if (loes[i] & _bits[d] != 0) continue;
          loes[i] |= _bits[d];
          sackgassen[ni] = _gegenueber(_bits[d]);
          tCount++;
          break;
        }
      }

      // 5. Blindteile füllen den Rest, zuletzt wird alles gedreht.
      final mask = List<int>.filled(w * h, 0);
      for (var i = 0; i < w * h; i++) {
        if (onPath[i]) continue;
        if (sackgassen.containsKey(i)) {
          loes[i] = sackgassen[i]!;
        } else {
          final k = rng.nextInt(cfg.blindT ? 5 : 4);
          loes[i] = switch (k) {
            0 || 1 => rohrN | rohrS,
            2 || 3 => rohrN | rohrO,
            _ => rohrN | rohrO | rohrS,
          };
        }
      }
      final drehbar = [for (final i in pathIdx) if (loes[i] != 15) i];
      for (var versuch = 0; versuch < 200; versuch++) {
        var falsch = 0;
        for (var i = 0; i < w * h; i++) {
          var m = loes[i];
          final r = rng.nextInt(4);
          for (var k = 0; k < r; k++) {
            m = rohrDrehen(m);
          }
          mask[i] = m;
        }
        for (final i in drehbar) {
          if (mask[i] != loes[i]) falsch++;
        }
        // Mindestens die Hälfte der Wegstücke falsch gedreht und nicht schon
        // gelöst.
        if (falsch * 2 < drehbar.length) continue;
        final p = RohrePuzzle._(
          rang,
          cfg,
          sr,
          zr,
          mask,
          loes,
          pathIdx,
          _minTipps(mask, loes, pathIdx),
        );
        if (p.solved) continue;
        return p;
      }
    }
  }

  static int _richtung(int x, int y, (int, int) nach) {
    for (var d = 0; d < 4; d++) {
      if (x + _dx[d] == nach.$1 && y + _dy[d] == nach.$2) return _bits[d];
    }
    throw StateError('Nachbar nicht angrenzend');
  }

  static int _minTipps(List<int> mask, List<int> loes, List<int> pathIdx) {
    var summe = 0;
    for (final i in pathIdx) {
      var m = mask[i];
      var k = 0;
      while (m != loes[i] && k < 4) {
        m = rohrDrehen(m);
        k++;
      }
      summe += k == 4 ? 0 : k;
    }
    return summe;
  }

  /// Zufälliger selbstvermeidender Weg mit genau [laenge] Zellen von
  /// (0, [sr]) nach ([w]−1, [zr]).
  static List<(int, int)>? _suche(
    int w,
    int h,
    int sr,
    int zr,
    int laenge,
    Random rng,
  ) {
    final besucht = List<bool>.filled(w * h, false);
    final weg = <(int, int)>[(0, sr)];
    besucht[sr * w] = true;
    var budget = 20000;
    bool dfs(int x, int y) {
      if (budget-- <= 0) return false;
      final rest = laenge - weg.length;
      if (rest == 0) return x == w - 1 && y == zr;
      final dist = (w - 1 - x).abs() + (zr - y).abs();
      if (dist > rest || (rest - dist).isOdd) return false;
      final dirs = [0, 1, 2, 3]..shuffle(rng);
      for (final d in dirs) {
        final nx = x + _dx[d], ny = y + _dy[d];
        if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
        if (besucht[ny * w + nx]) continue;
        besucht[ny * w + nx] = true;
        weg.add((nx, ny));
        if (dfs(nx, ny)) return true;
        weg.removeLast();
        besucht[ny * w + nx] = false;
      }
      return false;
    }

    return dfs(0, sr) ? weg : null;
  }

  @override
  MinigameType get type => MinigameType.rohre;
  @override
  final int rang;
  final RohreRang cfg;

  /// Reihe des Mondes (links neben Spalte 0) und des Glases (rechts neben der
  /// letzten Spalte).
  final int startReihe;
  final int zielReihe;

  /// Aktuelle Öffnungen je Zelle (`y * breite + x`).
  final List<int> mask;

  /// Öffnungen im gelösten Zustand (Wegstücke und Sackgassen; Blindteile
  /// zeigen nur ihre Form).
  final List<int> loesung;

  /// Zellen des Weges in Reihenfolge Mond → Glas.
  final List<int> weg;

  /// Mindestzahl der Tipps (Summe aller nötigen Drehungen).
  final int minTipps;

  /// Tipps des Kindes.
  int taps = 0;

  int get breite => cfg.breite;
  int get hoehe => cfg.hoehe;

  /// Dreht die Zelle [i] im Uhrzeigersinn (ein Tipp).
  void tap(int i) {
    if (solved) return;
    mask[i] = rohrDrehen(mask[i]);
    taps++;
  }

  /// Zellen, durch die der Strom vom Mond aus fließt.
  Set<int> get strom {
    final w = breite, h = hoehe;
    final result = <int>{};
    final start = startReihe * w;
    if (mask[start] & rohrW == 0) return result;
    final queue = [start];
    result.add(start);
    while (queue.isNotEmpty) {
      final i = queue.removeLast();
      final x = i % w, y = i ~/ w;
      for (var d = 0; d < 4; d++) {
        if (mask[i] & _bits[d] == 0) continue;
        final nx = x + _dx[d], ny = y + _dy[d];
        if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
        final ni = ny * w + nx;
        if (mask[ni] & _gegenueber(_bits[d]) == 0) continue;
        if (result.add(ni)) queue.add(ni);
      }
    }
    return result;
  }

  @override
  bool get solved {
    final ziel = zielReihe * breite + breite - 1;
    return mask[ziel] & rohrO != 0 && strom.contains(ziel);
  }

  /// „Fehler“ für den Rang (8.1.5): Tipps T gegenüber Mindest-Tipps M:
  /// T ≤ M+3 → 0, ≤ 1,5·M+3 → 1, ≤ 2·M+3 → 2, sonst 3. Die Hilfe zählt der Rang (Puzzle.fehlerFuerRang).
  @override
  int get mistakes {
    final m = minTipps;
    final base = taps <= m + 3
        ? 0
        : taps <= 1.5 * m + 3
        ? 1
        : taps <= 2 * m + 3
        ? 2
        : 3;
    return base;
  }

  /// Das erste falsch liegende Wegstück (Mond → Glas), oder -1.
  int get ersterFalscher {
    for (final i in weg) {
      if (mask[i] != loesung[i]) return i;
    }
    return -1;
  }

  /// Die Hilfe dreht alle Rohre in die Lösung: der Strom fließt.
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    for (var i = 0; i < mask.length; i++) {
      mask[i] = loesung[i];
    }
    return true;
  }
}
