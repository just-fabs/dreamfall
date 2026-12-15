/// „Reihenfolge mischen“ (D28 Nachtrag 1, Festlegung 6, und Nachtrag 4):
/// Die zwei Spiele je Level kommen aus einer reinen Funktion, die nur von
/// gespeicherten Werten abhängt. Kein Flutter, kein `dart:math`: Der Plan
/// bleibt bei einem Flutter-Wechsel gleich.
library;

/// Wo die neuen Spiele stehen (Frage F2, Fabian: A gilt).
enum NeuZuerst {
  /// In den Leveln `L0 + k` ist das zweite Rätsel `neu[k]`, das erste ein
  /// bekanntes Spiel.
  a,

  /// Je zwei neue Spiele in einem Level: `L0` bekommt `neu[0]`, `neu[1]`,
  /// `L0 + 1` bekommt `neu[2]`, `neu[3]` (bei zwei neuen nur `L0`).
  b,

  /// Keine Pflichtplätze, die neuen Spiele werden nur mitgemischt.
  c,
}

/// Anzahl Level einer Reise.
const mischLevel = 16;

/// Mulberry32, Startwert wie in der Formel: `mischSeed XOR (durchlauf × 0x9E3779B1)`
/// auf 32 Bit. Eigenbau, damit die Folge nicht an einer Flutter-Version hängt.
class Mulberry32 {
  Mulberry32(int mischSeed, int durchlauf)
    : _a = (mischSeed ^ (durchlauf * 0x9E3779B1)) & _maske;

  static const _maske = 0xFFFFFFFF;
  int _a;

  /// 32-Bit-Multiplikation ohne Überlauf-Annahme (auch ohne 64-Bit-Ints richtig).
  static int _imul(int x, int y) =>
      (((x & 0xFFFF) * y) + ((((x >> 16) * y) & 0xFFFF) << 16)) & _maske;

  /// Nächste Zahl in [0, 2³²).
  int naechste() {
    _a = (_a + 0x6D2B79F5) & _maske;
    var t = _a;
    t = _imul(t ^ (t >> 15), t | 1);
    t = (t ^ (t + _imul(t ^ (t >> 7), t | 61))) & _maske;
    return (t ^ (t >> 14)) & _maske;
  }

  /// Ganzzahl in [0, n).
  int naechsteBis(int n) => (naechste() * n) ~/ 0x100000000;

  /// Fisher-Yates, von hinten nach vorn.
  List<T> mische<T>(Iterable<T> quelle) {
    final l = [...quelle];
    for (var i = l.length - 1; i > 0; i--) {
      final j = naechsteBis(i + 1);
      final t = l[i];
      l[i] = l[j];
      l[j] = t;
    }
    return l;
  }
}

/// Die 16 Paare (Platz 1, Platz 2) einer Reise.
///
/// [topf]: alle ziehbaren Spiele (für das Alter). [neueSpiele]: die neuen
/// Spiele darin (Teilmenge von [topf]). [neueSpieleAb]: `null` oder Level
/// 1 bis 16; ohne Wert gibt es keine Pflichtplätze.
List<(T, T)> mischPlan<T>({
  required int mischSeed,
  required int durchlauf,
  required List<T> topf,
  required List<T> neueSpiele,
  int? neueSpieleAb,
  NeuZuerst neuZuerst = NeuZuerst.a,
}) {
  assert(topf.length >= 6, 'mischPlan: Topf zu klein');
  final rng = Mulberry32(mischSeed, durchlauf);
  final neueImTopf = [
    for (final t in neueSpiele)
      if (topf.contains(t)) t,
  ];
  final l0 =
      (neueSpieleAb != null && neueSpieleAb >= 1 && neueSpieleAb <= mischLevel)
      ? neueSpieleAb
      : null;

  // Pflichtplätze: pflicht[level] = [Platz 1 oder null, Platz 2 oder null].
  final pflicht = <int, List<T?>>{};
  if (l0 != null && neuZuerst != NeuZuerst.c && neueImTopf.isNotEmpty) {
    final neu = rng.mische(neueImTopf);
    if (neuZuerst == NeuZuerst.a) {
      for (var k = 0; k < neu.length; k++) {
        if (l0 + k <= mischLevel) pflicht[l0 + k] = [null, neu[k]];
      }
    } else {
      for (var k = 0; k < neu.length; k += 2) {
        final level = l0 + k ~/ 2;
        if (level > mischLevel) break;
        pflicht[level] = [
          if (k + 1 < neu.length) neu[k] else null,
          if (k + 1 < neu.length) neu[k + 1] else neu[k],
        ];
      }
    }
  }
  Set<T> pflichtSpiele(int level) => {
    for (final t in pflicht[level] ?? <T?>[]) ?t,
  };

  // Auffüllen: Vorrat = gemischter Topf.
  var vorrat = rng.mische(topf);
  final plan = <List<T?>>[
    for (var n = 1; n <= mischLevel; n++)
      List<T?>.of(pflicht[n] ?? <T?>[null, null]),
  ];

  for (var n = 1; n <= mischLevel; n++) {
    final level = plan[n - 1];
    if (pflicht.containsKey(n)) {
      // Pflicht-Spiele dieses Levels sind erreicht: aus dem Vorrat streichen.
      final p = pflichtSpiele(n);
      vorrat = [
        for (final t in vorrat)
          if (!p.contains(t)) t,
      ];
    }
    for (var platz = 0; platz < 2; platz++) {
      if (level[platz] != null) continue;
      final gesperrt = <T>{
        for (final t in level) ?t,
        if (n > 1)
          for (final t in plan[n - 2]) ?t,
        if (n < mischLevel) ...pflichtSpiele(n + 1),
        if (platz == 0 && pflicht.containsKey(n)) ...neueImTopf,
      };
      T? gewaehlt;
      for (var runde = 0; runde < 4 && gewaehlt == null; runde++) {
        final i = vorrat.indexWhere((t) => !gesperrt.contains(t));
        if (i >= 0) {
          gewaehlt = vorrat.removeAt(i);
        } else {
          vorrat = [...vorrat, ...rng.mische(topf)];
        }
      }
      if (gewaehlt == null) {
        throw StateError(
          'mischPlan: kein Spiel frei (Level $n, Platz ${platz + 1})',
        );
      }
      level[platz] = gewaehlt;
    }
  }
  return [for (final l in plan) (l[0] as T, l[1] as T)];
}
