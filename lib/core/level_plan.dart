import 'dart:collection';
import 'dart:math';

import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/misch_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';

/// Ein fertig generiertes Level: Labyrinth, Rätsel-Kristalle, geplanter
/// Weg und Zeitlimit. Gleicher Seed ergibt gleiches Level.
class LevelPlan {
  LevelPlan._({
    required this.level,
    required this.seed,
    required this.maze,
    required this.crystals,
    required this.route,
    required this.timeLimit,
    required this.puzzleTypes,
    required this.puzzleSeconds,
    required this.versuche,
    required this.sternchen,
    required this.schaefchen,
    required this.versteck,
    required this.laternen,
  });

  final int level;
  final int seed;
  final Maze maze;

  /// Tor-Reihe (Stufe 3): die Grenze zwischen den Zellreihen [torReihe] und
  /// `torReihe + 1`. Unterer Raum = Reihen 0…[torReihe] (mit Start), oberer
  /// Raum = Reihen `torReihe + 1`…oben (mit Ausgang).
  int get torReihe => maze.torReihe!;

  /// Zelle in Reihe [torReihe], von der die einzige Verbindung über die
  /// Tor-Reihe nach oben führt (die Tor-Verbindung).
  Cell get torUnten => maze.torUnten!;

  /// Zelle in Reihe `torReihe + 1` am anderen Ende der Tor-Verbindung.
  Cell get torOben => maze.torOben!;

  /// Liegt [c] im unteren Raum (Reihen 0…[torReihe])?
  bool imUnterenRaum(Cell c) => c.y <= torReihe;

  /// Kristalle in der Reihenfolge, in der der geplante Weg sie besucht.
  final List<Cell> crystals;

  /// Geplanter Weg Start → Kristalle → Ausgang (Grundlage fürs Zeitlimit).
  final List<Cell> route;

  /// Sekunden, bis der Nebel die oberste Reihe erreicht.
  final double timeLimit;

  /// Minigame je Kristall (gleiche Reihenfolge wie [crystals]).
  final List<MinigameType> puzzleTypes;

  /// Eingeplante Lösezeit je Kristall (Mindestzeiten aus dem Konzept).
  final List<double> puzzleSeconds;

  /// Wie viele Kandidaten die Suche gebaut hat (nur zur Messung in Tests,
  /// ohne Einfluss aufs Spiel).
  final int versuche;

  /// Plätze der Sternchen (Stufe 2): höchstens [maxSternchen], je in einer
  /// Sackgasse. Allein aus dem Seed bestimmt, ändert Labyrinth, Kristalle und
  /// Weg nicht.
  final List<Cell> sternchen;

  /// Schlafplätze der Schäfchen (11.2), je am Ende eines Seitengangs.
  final List<Cell> schaefchen;

  /// Zelle, in der sich Grummel versteckt (11.4), oder `null`.
  final Cell? versteck;

  /// Laternen an Kreuzungen (11.3), von unten nach oben; die erste steht auf
  /// dem geplanten Weg.
  final List<Laterne> laternen;

  /// Wie viele Dinge der Tabelle in 11.0 in diesem Labyrinth keinen Platz
  /// fanden (Sternchen zählen nicht mit).
  int get fehlendeDinge =>
      schaefchenSoll(level) -
      schaefchen.length +
      laternenSoll(level) -
      laternen.length +
      versteckSoll(level) -
      (versteck == null ? 0 : 1);

  /// Kristall 1 liegt höchstens so viele Zellreihen unter der Tor-Reihe
  /// (`torReihe - y`), damit das Tor beim Lösen meist im Bild ist.
  static const maxKristallUnterTor = 4;

  /// Mehr als so viele Sternchen gibt es in keinem Level.
  static const maxSternchen = 2;

  /// Zwei Minigames pro Level aus [mischPlan] (ux-spec 10.7): je Reise neu
  /// gemischt, ein wiederholtes Level zeigt dieselben zwei Spiele, nie
  /// dasselbe Spiel zweimal im Level, nie ein Spiel aus Level N in N + 1.
  /// „Lichter aus“ nur ab 8, „Wortraten“ nur ab 7 (der Topf kommt aus
  /// [minigamesFuerAlter]). Ohne Profil gelten [standardMischSeed], Durchlauf
  /// 0 und kein `neueSpieleAb`. `neuZuerst` ist fest A (Nachtrag 5).
  /// Mehr als zwei Rätsel je Level (nur in Tests): ab dem dritten im Kreis.
  static List<MinigameType> typesForLevel(
    int level,
    int count, {
    int alter = _standardAlter,
    int mischSeed = standardMischSeed,
    int durchlauf = 0,
    int? neueSpieleAb,
  }) {
    final topf = minigamesFuerAlter(alter);
    final paare = mischPlan<MinigameType>(
      mischSeed: mischSeed,
      durchlauf: durchlauf,
      topf: topf,
      neueSpiele: [
        for (final t in neueMinigames)
          if (topf.contains(t)) t,
      ],
      neueSpieleAb: neueSpieleAb,
      neuZuerst: NeuZuerst.a,
    );
    final (erstes, zweites) = paare[(level - 1).clamp(0, mischLevel - 1)];
    return [
      for (var i = 0; i < count; i++)
        i == 0
            ? erstes
            : i == 1
            ? zweites
            : topf[(count * (level - 1) + i) % topf.length],
    ];
  }

  /// Der alte feste Kreis (ohne neue Spiele). Nur noch für die Wahl des
  /// Labyrinths: Wände, Kristalle, Weg und Sternchen sollen sich durch das
  /// Mischen nicht ändern (Nachtrag 4, Regel 7).
  static List<MinigameType> _kreisTypes(int level, int count, int alter) {
    final all = [
      for (final t in planReihenfolge)
        if ((t != MinigameType.lichterAus || lichterAusErlaubt(alter)) &&
            (t != MinigameType.wortraten || wortratenErlaubt(alter)))
          t,
    ];
    return [
      for (var i = 0; i < count; i++)
        all[(count * (level - 1) + i) % all.length],
    ];
  }

  /// Mischwert, wenn kein Profil da ist (Tests).
  static const standardMischSeed = 0x2F6E2B1;

  /// Alter, wenn keines bekannt ist (Tests ohne Profil).
  static const _standardAlter = 7;

  /// Eingeplante Lösezeit je Minigame in [types] beim Rang aus [rangFor]
  /// (ohne Angabe: Startrang des Alters plus Level-Bonus).
  static List<double> raetselSekunden(
    List<MinigameType> types, {
    required int level,
    Balancing balancing = const Balancing(),
    int alter = _standardAlter,
    int Function(MinigameType)? rangFor,
  }) => [
    for (final t in types)
      balancing.puzzleSecondsFor(
        t,
        rangFor?.call(t) ?? effektiverRang(startRang(t, alter), level, alter),
      ),
  ];

  /// Neustart nach „eingeholt“ (9.3): dasselbe Labyrinth mit denselben
  /// Kristallen, demselben Weg und denselben Plätzen für Sternchen,
  /// Schäfchen, Versteck und Laternen wie [alt]. Nur die
  /// Rätselzeiten gelten für den aktuellen Rang ([puzzleSeconds]); das
  /// Zeitlimit wird daraus über [_minimumTime] neu gerechnet, damit es auch
  /// für längere Rätsel reicht.
  factory LevelPlan.mitRaetselzeiten(
    LevelPlan alt, {
    required List<double> puzzleSeconds,
    Gruselstufe gruselstufe = Gruselstufe.kuscheltier,
    Balancing balancing = const Balancing(),
  }) {
    final (minTime, _) = _minimumTime(
      alt.maze,
      alt.route,
      alt.crystals,
      puzzleSeconds,
      balancing,
    );
    return LevelPlan._(
      level: alt.level,
      seed: alt.seed,
      maze: alt.maze,
      crystals: alt.crystals,
      route: alt.route,
      timeLimit:
          minTime *
          balancing.bufferFor(alt.level) /
          balancing.fogSpeedFor(gruselstufe),
      puzzleTypes: alt.puzzleTypes,
      puzzleSeconds: List.unmodifiable(puzzleSeconds),
      versuche: alt.versuche,
      sternchen: alt.sternchen,
      schaefchen: alt.schaefchen,
      versteck: alt.versteck,
      laternen: alt.laternen,
    );
  }

  factory LevelPlan.generate({
    required int level,
    required int seed,
    Gruselstufe gruselstufe = Gruselstufe.kuscheltier,
    Balancing balancing = const Balancing(),
    int alter = _standardAlter,
    int mischSeed = standardMischSeed,
    int durchlauf = 0,
    int? neueSpieleAb,

    /// Rang je Minigame, mit dem die Aufgabe erzeugt wird (für die
    /// Mindestzeit, bereits mit Level-Bonus). Ohne Angabe: Startrang des
    /// Alters plus Level-Bonus.
    int Function(MinigameType)? rangFor,
  }) {
    final types = typesForLevel(
      level,
      balancing.crystalsPerLevel,
      alter: alter,
      mischSeed: mischSeed,
      durchlauf: durchlauf,
      neueSpieleAb: neueSpieleAb,
    );
    final secs = raetselSekunden(
      types,
      level: level,
      balancing: balancing,
      alter: alter,
      rangFor: rangFor,
    );
    // Das Labyrinth wird mit den Zeiten des alten Kreises gewählt (siehe
    // [_kreisTypes]); das Zeitlimit rechnet danach mit den echten Rätseln.
    final labSecs = raetselSekunden(
      _kreisTypes(level, balancing.crystalsPerLevel, alter),
      level: level,
      balancing: balancing,
      alter: alter,
      rangFor: rangFor,
    );
    // Wie im Mockup: schmal und hoch (3 Zellen breit, Level 3 = 3×12).
    // Ab Level 7 und 13 eine Spalte mehr, die Kamera scrollt dann seitlich.
    final width = level <= 6 ? 3 : (level <= 12 ? 4 : 5);
    final height = 11 + level;

    // Labyrinthe, deren Weg spät weit nach unten führt, brauchen ein
    // riesiges Zeitlimit (der Nebel steigt linear). Solche Varianten
    // verwerfen wir und nehmen die mit dem kleinsten Verhältnis
    // Zeitlimit : reine Wegzeit. Bleibt deterministisch pro Seed.
    _Candidate? best;
    var brauchbar = 0;
    var versuche = 0;
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final variant = seed + attempt * 104729;
      final c = _build(width, height, variant, balancing, labSecs);
      versuche = attempt + 1;
      if (c.ok) brauchbar++;
      if (best == null ||
          (c.ok && !best.ok) ||
          (c.ok == best.ok && c.ratio < best.ratio)) {
        best = c;
      }
      // Nicht alle Versuche ausreizen: nach [_minAttempts] genügt der beste
      // brauchbare Kandidat, wenn sein Verhältnis unter [_maxRatio] liegt
      // oder schon [_genugVerglichen] brauchbare Kandidaten verglichen
      // wurden. Das Verhältnis hängt von der Rätselzeit ab (Alter, Rang) und
      // ist in manchen Lagen nie erreichbar; die Zahl der Vergleiche nicht.
      if (c.ok && c.ratio <= _goodRatio) break;
      if (attempt >= _minAttempts &&
          best.ok &&
          (best.ratio <= _maxRatio || brauchbar >= _genugVerglichen)) {
        break;
      }
    }
    assert(
      best!.ok,
      'LevelPlan: kein brauchbarer Kandidat (Level $level, Seed $seed)',
    );
    final chosen = best!;
    final (minTime, _) = _minimumTime(
      chosen.maze,
      chosen.route,
      chosen.order,
      secs,
      balancing,
    );
    final timeLimit =
        minTime *
        balancing.bufferFor(level) /
        balancing.fogSpeedFor(gruselstufe);

    final sternchen = _platziereSternchen(chosen.maze, chosen.order, seed);
    final aufgaben = platziereAufgaben(
      level: level,
      seed: seed,
      maze: chosen.maze,
      crystals: chosen.order,
      route: chosen.route,
      sackgassen: geeigneteSackgassen(chosen.maze, chosen.order),
      sternchen: sternchen,
      vorDerTuer: _erreichbarOhneAusgang(chosen.maze),
    );

    return LevelPlan._(
      level: level,
      seed: seed,
      maze: chosen.maze,
      crystals: chosen.order,
      route: chosen.route,
      timeLimit: timeLimit,
      puzzleTypes: types,
      puzzleSeconds: secs,
      versuche: versuche,
      sternchen: sternchen,
      schaefchen: aufgaben.schaefchen,
      versteck: aufgaben.versteck,
      laternen: aufgaben.laternen,
    );
  }

  /// Sackgassen, die ein Sternchen aufnehmen dürfen: genau ein offener
  /// Nachbar, weder Start noch Kristall noch Tür, mindestens 2 Zellen
  /// Abstand zum Start (Manhattan, in Zellen), und der Weg vom Start dorthin
  /// führt nicht über die Ausgangszelle (dort endet das Level, das Sternchen
  /// wäre nach dem letzten Rätsel nicht mehr zu holen). Reihenfolge: Zeile für
  /// Zeile.
  static List<Cell> geeigneteSackgassen(Maze maze, List<Cell> crystals) {
    final start = maze.start;
    final ohneAusgang = _erreichbarOhneAusgang(maze);
    return [
      for (var y = 0; y < maze.height; y++)
        for (var x = 0; x < maze.width; x++)
          if (ohneAusgang.contains(Cell(x, y)) &&
              _istGeeignet(maze, Cell(x, y), start, crystals))
            Cell(x, y),
    ];
  }

  /// Zellen, die vom Start aus zu erreichen sind, ohne die Ausgangszelle zu
  /// betreten.
  static Set<Cell> _erreichbarOhneAusgang(Maze maze) {
    final gesehen = <Cell>{maze.start};
    final offen = Queue<Cell>()..add(maze.start);
    while (offen.isNotEmpty) {
      final c = offen.removeFirst();
      for (final d in Direction.values) {
        if (!maze.isOpen(c, d)) continue;
        final n = maze.neighbor(c, d);
        if (n != maze.exit && gesehen.add(n)) offen.add(n);
      }
    }
    return gesehen;
  }

  static bool _istGeeignet(
    Maze maze,
    Cell c,
    Cell start,
    List<Cell> crystals,
  ) =>
      // Die Tor-Zellen liegen auf dem Hauptweg und haben immer mindestens
      // zwei Öffnungen; der Ausschluss ist nur eine Absicherung (RG-08).
      _oeffnungen(maze, c) == 1 &&
      c != maze.torUnten &&
      c != maze.torOben &&
      c != start &&
      c != maze.exit &&
      !crystals.contains(c) &&
      (c.x - start.x).abs() + (c.y - start.y).abs() >= 2;

  /// Felder von der Sackgasse [ende] bis zur nächsten Kreuzung (Zelle mit
  /// mindestens 3 Öffnungen); die Zelle neben der Kreuzung hat Tiefe 1.
  static int _sackgassenTiefe(Maze maze, Cell ende) {
    var vorher = ende;
    var jetzt = ende;
    for (var tiefe = 1; ; tiefe++) {
      final weiter = Direction.values
          .where((d) => maze.isOpen(jetzt, d))
          .map((d) => maze.neighbor(jetzt, d))
          .where((n) => n != vorher)
          .toList();
      if (weiter.isEmpty) return tiefe;
      vorher = jetzt;
      jetzt = weiter.first;
      if (_oeffnungen(maze, jetzt) >= 3) return tiefe;
    }
  }

  /// Haben beide Räume geeignete Sackgassen: je Raum eines (Tiefe ≥ 2
  /// zuerst). Sonst Anzahl `min(2, ⌈K/2⌉)` bei K geeigneten Sackgassen,
  /// Sackgassen mit Tiefe ≥ 2 zuerst. Eigener Zufallsstrom aus dem Seed: der
  /// Strom der Kandidatensuche bleibt unberührt.
  static List<Cell> _platziereSternchen(
    Maze maze,
    List<Cell> crystals,
    int seed,
  ) {
    final alle = geeigneteSackgassen(maze, crystals);
    if (alle.isEmpty) return const [];
    final rng = Random(seed ^ 0x57e2c4e1);
    List<Cell> geordnet(List<Cell> zellen) {
      final tief = [
        for (final c in zellen)
          if (_sackgassenTiefe(maze, c) >= 2) c,
      ]..shuffle(rng);
      final flach = [
        for (final c in zellen)
          if (!tief.contains(c)) c,
      ]..shuffle(rng);
      return [...tief, ...flach];
    }

    final g = maze.torReihe;
    if (g != null) {
      final unten = [
        for (final c in alle)
          if (c.y <= g) c,
      ];
      final oben = [
        for (final c in alle)
          if (c.y > g) c,
      ];
      if (unten.isNotEmpty && oben.isNotEmpty) {
        return List.unmodifiable([geordnet(unten).first, geordnet(oben).first]);
      }
    }
    final anzahl = min(maxSternchen, (alle.length + 1) ~/ 2);
    return List.unmodifiable(geordnet(alle).take(anzahl));
  }

  /// Salz des Zufallsstroms der Tor-Lage. Beliebig: Es hat keinen messbaren
  /// Einfluss auf N3 und N6 (Review RG-01). Der Wert bleibt, damit sich kein
  /// Level ändert (Fingerabdruck-Test).
  static const _torSalz = 1;

  static const _maxAttempts = 40;
  static const _minAttempts = 9;
  static const _goodRatio = 1.25;

  /// Obergrenze Zeitlimit : Wegzeit für den vorzeitigen Abbruch nach
  /// [_minAttempts] Versuchen.
  static const _maxRatio = 1.5;

  /// Anzahl brauchbarer Kandidaten, ab der nach [_minAttempts] Versuchen
  /// abgebrochen wird, auch wenn [_maxRatio] nicht erreicht ist.
  static const _genugVerglichen = 3;

  static _Candidate _build(
    int width,
    int height,
    int variant,
    Balancing balancing,
    List<double> secs,
  ) {
    // Lage der Tor-Reihe: eine oder zwei Reihen über der Mitte, aus eigenem
    // Zufallsstrom (Kristall 1 liegt unter der Mitte, so bleibt er höchstens
    // 4 Reihen unter dem Tor). So sind beide Räume mindestens 3 Reihen hoch
    // (g ≥ 2, g ≤ Höhe − 4).
    final mitte = height ~/ 2;
    final g = (mitte + 1 + Random(variant ^ _torSalz).nextInt(2)).clamp(
      2,
      height - 4,
    );
    final maze = Maze.generate(
      width: width,
      height: height,
      seed: variant,
      torReihe: g,
    );
    final rng = Random(variant ^ 0x5eed);
    final branches = _placeCrystalsOnBranches(
      maze,
      balancing.crystalsPerLevel,
      rng,
      balancing,
      secs,
    );
    final placed =
        branches ?? _placeCrystals(maze, balancing.crystalsPerLevel, rng);
    final (route, order) = _planRoute(maze, placed);
    final (minTime, routeTime) = _minimumTime(
      maze,
      route,
      order,
      secs,
      balancing,
    );
    return _Candidate(
      maze,
      order,
      route,
      minTime,
      minTime / routeTime,
      branches != null && _routeOk(maze, route),
    );
  }

  /// Der Weg führt höchstens [_maxAbwaertsAmStueck] Schritte am Stück nach
  /// unten (Richtung Nebel).
  static const _maxAbwaertsAmStueck = 2;

  /// Längste erlaubte Folge gleicher Richtung auf dem Weg.
  static const _maxGerade = 6;

  static final _gabelzellen = Expando<int>();

  static int _oeffnungen(Maze maze, Cell c) =>
      Direction.values.where((d) => maze.isOpen(c, d)).length;

  static int _zaehleGabeln(Maze maze) {
    var n = 0;
    for (var y = 0; y < maze.height; y++) {
      for (var x = 0; x < maze.width; x++) {
        if (_oeffnungen(maze, Cell(x, y)) >= 3) n++;
      }
    }
    return n;
  }

  static bool _routeOk(Maze maze, List<Cell> route) {
    var serie = 0;
    for (var i = 1; i < route.length; i++) {
      serie = route[i].y < route[i - 1].y ? serie + 1 : 0;
      if (serie > _maxAbwaertsAmStueck) return false;
    }
    // Keine lange Gerade (Kind soll Kurven laufen).
    var gerade = 0;
    var letzte = -1;
    for (var i = 1; i < route.length; i++) {
      final r =
          (route[i].x - route[i - 1].x + 1) * 3 + (route[i].y - route[i - 1].y);
      gerade = r == letzte ? gerade + 1 : 1;
      letzte = r;
      if (gerade > _maxGerade) return false;
    }
    // Ab Level 7 (Höhe 18): mindestens ein Abzweig, der sich noch teilt
    // (Zelle abseits des Wegs mit mindestens 3 Öffnungen).
    if (maze.height >= 18) {
      var gabeln = _gabelzellen[maze] ??= _zaehleGabeln(maze);
      for (final c in route.toSet()) {
        if (_oeffnungen(maze, c) >= 3) gabeln--;
      }
      if (gabeln < 1) return false;
    }
    // Keine Sackgasse tiefer als [Maze.maxAbseitsFor] neben dem Weg
    // (Mehrquellen-Suche auf einem flachen Feld, ohne Karten und Mengen).
    final w = maze.width;
    final dist = List<int>.filled(w * maze.height, -1);
    final queue = <int>[];
    for (final c in route) {
      final i = c.y * w + c.x;
      if (dist[i] < 0) {
        dist[i] = 0;
        queue.add(i);
      }
    }
    final grenze = Maze.maxAbseitsFor(w);
    for (var q = 0; q < queue.length; q++) {
      final i = queue[q];
      final c = Cell(i % w, i ~/ w);
      for (final d in Direction.values) {
        if (!maze.isOpen(c, d)) continue;
        final n = (c.y + d.dy) * w + c.x + d.dx;
        if (dist[n] >= 0) continue;
        dist[n] = dist[i] + 1;
        if (dist[n] > grenze) return false;
        queue.add(n);
      }
    }
    return true;
  }

  /// Kristall 1 in der unteren, Kristall 2 in der oberen Hälfte, je 1 bis 3
  /// Felder neben dem direkten Weg (am liebsten am Ende einer Sackgasse).
  /// Nur für zwei Kristalle; sonst oder wenn nichts passt: `null`.
  static List<Cell>? _placeCrystalsOnBranches(
    Maze maze,
    int count,
    Random rng,
    Balancing balancing,
    List<double> secs,
  ) {
    if (count != 2) return null;
    final fromStart = maze.distancesFrom(maze.start);
    final abseits = maze.distancesFromMainPath();
    final half = maze.height / 2;
    final g = maze.torReihe;

    List<Cell> candidates(bool lower) {
      final list =
          fromStart.entries
              .where((e) {
                final c = e.key;
                final off = abseits[c]!;
                return off >= 1 &&
                    off <= 3 &&
                    e.value >= 4 &&
                    c != maze.exit &&
                    (lower ? c.y < half : c.y >= half) &&
                    // Stufe 3: Kristall 1 im unteren Raum, höchstens
                    // [maxKristallUnterTor] Reihen unter der Tor-Reihe;
                    // Kristall 2 im oberen Raum.
                    (g == null ||
                        (lower
                            ? c.y <= g && g - c.y <= maxKristallUnterTor
                            : c.y > g));
              })
              .map((e) => e.key)
              .toList()
            ..shuffle(rng);
      // Sackgassen zuerst, kurze Äste, und weit oben in der jeweiligen
      // Hälfte: Der Nebel steigt linear, ein hoher Kristall braucht weniger
      // Zeitlimit als ein tiefer.
      final jitter = {for (final c in list) c: rng.nextDouble()};
      double rank(Cell c) {
        final enden = Direction.values.where((d) => maze.isOpen(c, d)).length;
        final hoehe = lower ? half - c.y : maze.height - 1 - c.y;
        return (enden == 1 ? 0 : 4) + abseits[c]! + hoehe + 3 * jitter[c]!;
      }

      list.sort((a, b) => rank(a).compareTo(rank(b)));
      return list;
    }

    final lower = candidates(true);
    final upper = candidates(false);
    // Eine Suche je Startzelle liefert die Wege zu allen anderen Zellen
    // (gleiche Wege wie [Maze.shortestPath]: gleiche Reihenfolge der BFS).
    final parents = <Cell, Map<Cell, Cell?>>{};
    List<Cell> pathBetween(Cell a, Cell b) {
      final parent = parents.putIfAbsent(a, () {
        final p = <Cell, Cell?>{a: null};
        final queue = Queue<Cell>()..add(a);
        while (queue.isNotEmpty) {
          final c = queue.removeFirst();
          for (final d in Direction.values) {
            if (!maze.isOpen(c, d)) continue;
            final n = maze.neighbor(c, d);
            if (p.containsKey(n)) continue;
            p[n] = c;
            queue.add(n);
          }
        }
        return p;
      });
      final path = <Cell>[];
      for (Cell? c = b; c != null; c = parent[c]) {
        path.add(c);
      }
      return path.reversed.toList();
    }

    // Unter den brauchbaren Paaren das mit dem kleinsten Mindest-Zeitlimit.
    List<Cell>? best;
    var bestTime = double.infinity;
    final schritt = 1 / balancing.playerCellsPerSecond;
    for (final a in lower.take(10)) {
      // Zeit und Nebel-Grenze bis einschließlich Rätsel 1: untere Schranke
      // für jedes Paar mit diesem Kristall 1.
      final bis = pathBetween(maze.start, a);
      final (minBis, tBis) = _minimumTime(maze, bis, [a], secs, balancing);
      if (minBis >= bestTime) continue;
      for (final b in upper.take(10)) {
        // Untere Schranke: bis Kristall 2 samt Rätsel 2 (nur Wege, keine
        // Umwege). Reicht sie nicht für ein besseres Ergebnis, entfällt die
        // Wegplanung.
        final bis2 =
            maze.height *
            (tBis + (pathBetween(a, b).length - 1) * schritt + secs[1]) /
            (b.y + 1);
        if (max(minBis, bis2) - 1e-6 >= bestTime) continue;
        final (route, order) = _planRoute(maze, [a, b], pathBetween);
        // Erst die billige Zeit prüfen, die teure Wegprüfung nur für Paare,
        // die das bisher beste Ergebnis schlagen würden.
        final (minTime, _) = _minimumTime(maze, route, order, secs, balancing);
        if (minTime >= bestTime || !_routeOk(maze, route)) continue;
        bestTime = minTime;
        best = order;
      }
    }
    if (best != null) return best;
    return null;
  }

  /// Notfall (z. B. sehr kleine Labyrinthe): irgendwelche Zellen mit
  /// Abstand zum Start und zueinander.
  static List<Cell> _placeCrystals(Maze maze, int count, Random rng) {
    final fromStart = maze.distancesFrom(maze.start);
    final candidates =
        fromStart.entries
            .where((e) => e.value >= 4 && e.key != maze.exit)
            .map((e) => e.key)
            .toList()
          ..shuffle(rng);

    final result = <Cell>[];
    for (final c in candidates) {
      if (result.length == count) break;
      final farEnough = result.every((o) => maze.distancesFrom(o)[c]! >= 4);
      if (farEnough) result.add(c);
    }
    for (final c in candidates) {
      if (result.length == count) break;
      if (!result.contains(c)) result.add(c);
    }
    return result;
  }

  /// Weg: Start → Kristalle in der gegebenen Reihenfolge (unterer zuerst)
  /// → Ausgang. Gibt (Weg, Kristallreihenfolge) zurück.
  static (List<Cell>, List<Cell>) _planRoute(
    Maze maze,
    List<Cell> crystals, [
    List<Cell> Function(Cell, Cell)? pathBetween,
  ]) {
    final pfad = pathBetween ?? maze.shortestPath;
    final order = [...crystals]..sort((a, b) => a.y.compareTo(b.y));
    final route = <Cell>[maze.start];
    var current = maze.start;
    for (final next in order) {
      route.addAll(pfad(current, next).skip(1));
      current = next;
    }
    route.addAll(pfad(current, maze.exit).skip(1));
    return (route, order);
  }

  /// Kleinstes Zeitlimit, bei dem der Nebel eine Figur auf dem geplanten
  /// Weg mit Nenngeschwindigkeit nie einholt.
  ///
  /// Nebelkante: `edge(t) = height * t / T - 1`. Eingeholt, sobald
  /// `edge >= y`. Also muss für jede Zelle gelten: `T > height * t / (y + 1)`.
  /// Liefert (Mindest-Zeitlimit, reine Weg- und Rätselzeit).
  static (double, double) _minimumTime(
    Maze maze,
    List<Cell> route,
    List<Cell> crystals,
    List<double> secs,
    Balancing balancing,
  ) {
    final secondsPerCell = 1 / balancing.playerCellsPerSecond;
    final visited = <Cell>{};
    var t = 0.0;
    var minT = 0.0;
    for (var i = 0; i < route.length; i++) {
      final c = route[i];
      if (i > 0) t += secondsPerCell;
      minT = max(minT, maze.height * t / (c.y + 1));
      final k = crystals.indexOf(c);
      if (k >= 0 && visited.add(c)) {
        // Während des Rätsels läuft der Nebel weiter.
        t += k < secs.length ? secs[k] : balancing.puzzleSeconds;
        minT = max(minT, maze.height * t / (c.y + 1));
      }
    }
    return (minT, t);
  }
}

class _Candidate {
  _Candidate(
    this.maze,
    this.order,
    this.route,
    this.minTime,
    this.ratio,
    this.ok,
  );

  final bool ok;
  final Maze maze;
  final List<Cell> order;
  final List<Cell> route;
  final double minTime;
  final double ratio;
}
