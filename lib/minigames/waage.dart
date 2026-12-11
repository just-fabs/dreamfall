import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Parameter eines Rangs (ux-spec 8.7.2, Waage).
class WaageRang {
  const WaageRang({
    required this.zahlenraum,
    required this.links,
    required this.rechts,
    required this.antworten,
    this.punkte = false,
    this.zehner = false,
    this.uebergang = false,
  });

  /// Größte Gesamtsumme.
  final int zahlenraum;

  /// Gewichte links, und rechts neben dem „?“ (Bereich von … bis).
  final (int, int) links;
  final (int, int) rechts;

  /// Antwort-Knöpfe: 3 (R0–R2) oder 4 (ab R3).
  final int antworten;

  /// Gewichte als Punkte statt Zahlen (R0–R1, zum Zählen).
  final bool punkte;

  /// Ab R5 auch ±10 als falsche Antwort (Zehner und Einer).
  final bool zehner;

  /// Fehlendes Gewicht und rechte Summe laufen über einen Zehner (R6).
  final bool uebergang;
}

/// Eine Aufgabe: links stehen [links], rechts [rechts] plus das fehlende
/// Gewicht [fehlt]. Gleichung: `Summe(links) = Summe(rechts) + fehlt`.
class WaageTask {
  const WaageTask(this.links, this.rechts, this.fehlt, this.options);

  final List<int> links;
  final List<int> rechts;
  final int fehlt;
  final List<int> options;

  int get summeLinks => links.fold(0, (a, b) => a + b);
  int get summeRechts => rechts.fold(0, (a, b) => a + b);

  /// Gleichung in Zahlen, z. B. `12=4+?`.
  String get gleichung =>
      '$summeLinks=${[...rechts.map((r) => '$r'), '?'].join('+')}';
}

/// Waage: Welches Gewicht fehlt, damit die Waage gerade hängt? 3 Aufgaben je
/// Rätsel (ux-spec 8.1.3).
class WaagePuzzle extends Puzzle {
  WaagePuzzle._(this.rang, this.tasks);

  static const aufgaben = 3;

  /// R0 bis 5 (Punkte, 1 links, nur „?“ rechts) · R1 bis 10 (Punkte, 2 / 1) ·
  /// R2 bis 10 (Zahlen) · R3 bis 20 (2–3 / 1–2, 4 Knöpfe) · R4 bis 50 (3 / 2) ·
  /// R5 bis 100 (3 / 2, ±10) · R6 bis 100 (3 / 3, Zehnerübergang).
  static const tabelle = [
    WaageRang(
      zahlenraum: 5,
      links: (1, 1),
      rechts: (0, 0),
      antworten: 3,
      punkte: true,
    ),
    WaageRang(
      zahlenraum: 10,
      links: (2, 2),
      rechts: (1, 1),
      antworten: 3,
      punkte: true,
    ),
    WaageRang(zahlenraum: 10, links: (2, 2), rechts: (1, 1), antworten: 3),
    WaageRang(zahlenraum: 20, links: (2, 3), rechts: (1, 2), antworten: 4),
    WaageRang(zahlenraum: 50, links: (3, 3), rechts: (2, 2), antworten: 4),
    WaageRang(
      zahlenraum: 100,
      links: (3, 3),
      rechts: (2, 2),
      antworten: 4,
      zehner: true,
    ),
    WaageRang(
      zahlenraum: 100,
      links: (3, 3),
      rechts: (3, 3),
      antworten: 4,
      zehner: true,
      uebergang: true,
    ),
  ];

  factory WaagePuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    final tasks = <WaageTask>[];
    while (tasks.length < aufgaben) {
      final t = _aufgabe(cfg, rang, rng);
      if (tasks.any((x) => x.gleichung == t.gleichung)) continue;
      tasks.add(t);
    }
    return WaagePuzzle._(rang, tasks);
  }

  static int _zwischen(Random rng, int von, int bis) =>
      von + rng.nextInt(bis - von + 1);

  /// Baut die Aufgabe aus der Gleichung: erst das fehlende Gewicht `x` und
  /// die rechte Seite, dann links `= rechts + x` (alle Zahlen > 0).
  static WaageTask _aufgabe(WaageRang cfg, int rang, Random rng) {
    while (true) {
      final nLinks = _zwischen(rng, cfg.links.$1, cfg.links.$2);
      final nRechts = _zwischen(rng, cfg.rechts.$1, cfg.rechts.$2);
      // Jedes Gewicht ≥ 1; links müssen mindestens nLinks Einheiten liegen.
      final minGesamt = max(nLinks, nRechts + 1);
      if (minGesamt > cfg.zahlenraum) continue;
      final gesamt = _zwischen(
        rng,
        max(minGesamt, rang >= 3 ? cfg.zahlenraum ~/ 3 : minGesamt),
        cfg.zahlenraum,
      );
      // x und die rechten Gewichte aufteilen (zusammen = gesamt).
      final rechtsTeile = _teilen(gesamt, nRechts + 1, rng);
      final fehlt = rechtsTeile.removeLast();
      final rechts = rechtsTeile;
      final links = _teilen(gesamt, nLinks, rng);
      if (cfg.uebergang) {
        final r = rechts.fold(0, (a, b) => a + b);
        if (r % 10 + fehlt % 10 < 10) continue;
      }
      return WaageTask(links, rechts, fehlt, _antworten(fehlt, cfg, rng));
    }
  }

  /// Teilt [summe] in [teile] positive Zahlen.
  static List<int> _teilen(int summe, int teile, Random rng) {
    if (teile == 1) return [summe];
    final schnitte = <int>{};
    while (schnitte.length < teile - 1) {
      schnitte.add(1 + rng.nextInt(summe - 1));
    }
    final s = [0, ...schnitte.toList()..sort(), summe];
    return [for (var i = 0; i < teile; i++) s[i + 1] - s[i]];
  }

  /// Falsche Werte nah am richtigen (±1, ±2, ab R5 auch ±10), nie ≤ 0, alle
  /// verschieden.
  static List<int> _antworten(int fehlt, WaageRang cfg, Random rng) {
    final opts = <int>{fehlt};
    final deltas = cfg.zehner
        ? ([1, -1, 2, -2, 10, -10]..shuffle(rng))
        : ([1, -1, 2, -2]..shuffle(rng));
    for (final d in deltas) {
      if (opts.length == cfg.antworten) break;
      final v = fehlt + d;
      if (v >= 1) opts.add(v);
    }
    for (var d = 1; opts.length < cfg.antworten; d++) {
      opts.add(fehlt + 2 + d);
    }
    return opts.toList()..shuffle(rng);
  }

  @override
  MinigameType get type => MinigameType.waage;
  @override
  final int rang;
  final List<WaageTask> tasks;
  int index = 0;

  /// Falsche Tipps in der aktuellen Aufgabe (grau) und ausgeblendete Knöpfe.
  final Set<int> wrong = {};
  final Set<int> hidden = {};
  int _wrongTask = 0;
  int _mistakes = 0;

  /// Falsche Tipps gesamt über alle Aufgaben (8.1.5).
  @override
  int get mistakes => _mistakes;

  /// Gewichte als Punkte statt Zahlen (R0–R1).
  bool get punkte => tabelle[rang].punkte;

  /// Die Gleichung in Zahlen zeigen (ab R2).
  bool get gleichungZeigen => rang >= 2;

  WaageTask get current => tasks[min(index, tasks.length - 1)];

  /// Falsche Tipps in Folge in dieser Aufgabe (für `fehler_waage`, ab 2).
  int get fehlerInAufgabe => _wrongTask;

  /// Tipp auf ein Gewicht. Richtig → nächste Aufgabe (true).
  bool answer(int value) {
    if (solved || wrong.contains(value) || hidden.contains(value)) return false;
    if (value == current.fehlt) {
      index++;
      wrong.clear();
      hidden.clear();
      _wrongTask = 0;
      return true;
    }
    wrong.add(value);
    _mistakes++;
    _wrongTask++;
    if (_wrongTask >= 2) {
      // Ab dem 2. Fehler in derselben Aufgabe wird der falscheste Knopf
      // ausgegraut (nimmt eine Auswahl weg).
      final frei = [
        for (final o in current.options)
          if (o != current.fehlt && !wrong.contains(o) && !hidden.contains(o))
            o,
      ]..sort((a, b) => (b - current.fehlt).abs().compareTo((a - current.fehlt).abs()));
      if (frei.length > 1) hidden.add(frei.first);
    }
    return false;
  }

  /// Knöpfe, die noch sichtbar sind.
  List<int> get sichtbar => [
    for (final o in current.options)
      if (!hidden.contains(o)) o,
  ];

  @override
  bool get solved => index >= tasks.length;

  /// Die Hilfe wählt für alle offenen Aufgaben die richtige Antwort.
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    index = tasks.length;
    wrong.clear();
    hidden.clear();
    _wrongTask = 0;
    return true;
  }
}
