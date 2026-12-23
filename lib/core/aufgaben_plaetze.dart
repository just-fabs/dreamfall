import 'dart:math';

import 'package:dreamfall/maze/maze.dart';

/// Plätze für die Aufgaben im Labyrinth (UX-Spec 11.1 bis 11.5): Schäfchen,
/// Versteck und Laternen. Reine Logik, gerufen am Ende von
/// `LevelPlan.generate`: Labyrinth, Weg, Zeitlimit und Sternchen stehen dann
/// schon fest und ändern sich nicht mehr.

/// Höchstzahl der Schäfchen in [level] (Tabelle in 11.0).
int schaefchenSoll(int level) => level <= 2 ? 0 : (level <= 6 ? 1 : 2);

/// Höchstzahl der Laternen in [level].
int laternenSoll(int level) => level == 1
    ? 0
    : level <= 3
    ? 1
    : level <= 12
    ? 2
    : 3;

/// Zahl der Verstecke in [level].
int versteckSoll(int level) => level >= 4 ? 1 : 0;

/// Laternen, die neben [andere] Dingen (Schäfchen im unteren Raum, Versteck)
/// noch erlaubt sind: Jedes Ding bringt eine halbe Reihe, zusammen höchstens
/// 15 % der [hoehe] (11.5).
int laternenErlaubt({
  required int level,
  required int hoehe,
  required int andere,
}) => (hoehe * 3 ~/ 10 - andere).clamp(0, laternenSoll(level));

/// Eine Laterne an einer Kreuzung.
class Laterne {
  const Laterne(this.kreuzung, this.wandkachel);

  /// Zelle, die die Figur zum Anzünden betritt.
  final Cell kreuzung;

  /// Wandkachel (Zeile, Spalte), auf der die Laterne steht, gezählt wie in
  /// `WorldLayout` (Zeile 0 oben). Schräg über der Kreuzung, damit das Licht
  /// nach unten auf die Nebelkante fällt.
  final (int, int) wandkachel;

  @override
  bool operator ==(Object other) =>
      other is Laterne &&
      other.kreuzung == kreuzung &&
      other.wandkachel == wandkachel;

  @override
  int get hashCode => Object.hash(kreuzung, wandkachel);

  @override
  String toString() => 'Laterne($kreuzung, $wandkachel)';
}

/// Die gewählten Plätze eines Levels.
typedef AufgabenPlaetze = ({
  List<Cell> schaefchen,
  Cell? versteck,
  List<Laterne> laternen,
});

/// Eigene Zufallsströme je Ding, wie bei den Sternchen.
const _salzSchaefchen = 0x3a7c15b9;
const _salzVersteck = 0x1f83d9ab;
const _salzLaternen = 0x6b2e90d5;

/// Größte Tiefe eines Seitengangs und größter Abstand seines Abzweigs (oder
/// einer Laterne) zum geplanten Weg, in Feldern.
const _maxTiefe = 3;
const _maxNebenWeg = 2;

/// Kleinster Abstand zweier Laternen in Zellreihen.
const _laternenAbstand = 3;

/// Die Zelle direkt über dem Schäfchen-Bett, `null` ohne Tor. Das Bett liegt
/// auf der Wandkachel darunter: links neben dem Tor, am linken Rand rechts.
Cell? zelleUeberDemBett(Maze maze) {
  final tor = maze.torOben;
  return tor == null ? null : Cell(tor.x == 0 ? 1 : tor.x - 1, tor.y);
}

/// Wählt die Plätze, in der Reihenfolge Schäfchen, Versteck, Laternen.
/// [sackgassen] sind die geeigneten Sackgassen, [sternchen] die davon schon
/// belegten, [vorDerTuer] alle Zellen, die ohne die Tür zu erreichen sind.
/// Gleicher [seed] ergibt gleiche Plätze.
AufgabenPlaetze platziereAufgaben({
  required int level,
  required int seed,
  required Maze maze,
  required List<Cell> crystals,
  required List<Cell> route,
  required List<Cell> sackgassen,
  required List<Cell> sternchen,
  required Set<Cell> vorDerTuer,
}) {
  final abstand = _abstaendeZumWeg(maze, route);
  // Schäfchen im Bett verdeckten, was direkt darüber liegt.
  final ueberDemBett = zelleUeberDemBett(maze);
  final gaenge = [
    for (final ende in sackgassen)
      if (!sternchen.contains(ende) && ende != ueberDemBett)
        ?_seitengang(maze, ende, abstand),
  ];
  // Direkt hinter einem Kristall wachte ein Schäfchen ohne Umweg auf, in dem
  // Bild, in dem das Rätsel aufgeht.
  final schlafgaenge = [
    for (final g in gaenge)
      if (!crystals.contains(g.nachbar)) g,
  ];
  bool unten(Cell c) => c.y <= maze.torReihe!;
  // Grummel muss vor Rätsel 2 zu finden sein und braucht eine Wand unter
  // sich, die seinen Bauch verdeckt.
  bool taugtAlsVersteck(_Seitengang g) =>
      !unten(g.ende) &&
      abstand[g.abzweig] == 0 &&
      !maze.isOpen(g.ende, Direction.down) &&
      (crystals.isEmpty ||
          !maze.shortestPath(maze.start, g.ende).contains(crystals.last));

  final schaefchen = _waehleSchaefchen(
    schaefchenSoll(level),
    unten: [
      for (final g in schlafgaenge)
        if (unten(g.ende)) g.ende,
    ],
    // In Breite 3 liegt das Schäfchen nur im unteren Raum.
    obenOhneVersteck: [
      if (maze.width >= 4)
        for (final g in schlafgaenge)
          if (!unten(g.ende) && !taugtAlsVersteck(g)) g.ende,
    ],
    obenVersteck: [
      if (maze.width >= 4)
        for (final g in schlafgaenge)
          if (taugtAlsVersteck(g)) g.ende,
    ],
    rng: Random(seed ^ _salzSchaefchen),
  );

  Cell? versteck;
  if (versteckSoll(level) > 0) {
    final frei = [
      for (final g in gaenge)
        if (taugtAlsVersteck(g) && !schaefchen.contains(g.ende)) g,
    ]..shuffle(Random(seed ^ _salzVersteck));
    // Am liebsten hinter einer Ecke.
    versteck =
        (frei.where((g) => g.knick).firstOrNull ?? frei.firstOrNull)?.ende;
  }

  return (
    schaefchen: List.unmodifiable(schaefchen),
    versteck: versteck,
    laternen: List.unmodifiable(
      _waehleLaternen(
        maze,
        abstand,
        crystals,
        vorDerTuer,
        laternenErlaubt(
          level: level,
          hoehe: maze.height,
          andere: schaefchen.where(unten).length + (versteck == null ? 0 : 1),
        ),
        Random(seed ^ _salzLaternen),
      ),
    ),
  );
}

/// Der untere Raum zuerst (nur am Tor bringt die Abgabe auch Licht), oben
/// zuerst Plätze, die kein Versteck sein können.
List<Cell> _waehleSchaefchen(
  int soll, {
  required List<Cell> unten,
  required List<Cell> obenOhneVersteck,
  required List<Cell> obenVersteck,
  required Random rng,
}) => [
  ...unten..shuffle(rng),
  ...obenOhneVersteck..shuffle(rng),
  ...obenVersteck..shuffle(rng),
].take(soll).toList();

/// So viele Laternen wie möglich, höchstens [soll], von unten nach oben:
/// mindestens [_laternenAbstand] Zellreihen auseinander, ab zwei Stück in
/// jedem Raum eine, die unterste auf dem geplanten Weg. Unter den größten
/// Mengen gewinnen die mit den meisten Laternen neben dem Weg, sonst der
/// Zufall.
List<Laterne> _waehleLaternen(
  Maze maze,
  Map<Cell, int> abstand,
  List<Cell> crystals,
  Set<Cell> vorDerTuer,
  int soll,
  Random rng,
) {
  final kreuzungen = [
    // Nie in den untersten 2 Zellreihen (dort liegt auch der Start), nie in
    // der Tor-Reihe und nie hinter der Tür: Dort endet das Level, die Laterne
    // wäre nicht oder nur vor Rätsel 2 anzuzünden.
    for (var y = 2; y < maze.height; y++)
      if (y != maze.torReihe)
        for (var x = 0; x < maze.width; x++)
          if (vorDerTuer.contains(Cell(x, y)) &&
              _istLaternenKreuzung(maze, Cell(x, y), abstand, crystals))
            Cell(x, y),
  ];
  for (var n = soll; n > 0; n--) {
    var beste = <List<Cell>>[];
    var meisteNeben = -1;
    void suche(int ab, List<Cell> bisher) {
      if (bisher.length == n) {
        final unten = bisher.where((c) => c.y <= maze.torReihe!).length;
        if (n >= 2 && (unten == 0 || unten == n)) return;
        final neben = bisher.where((c) => abstand[c]! > 0).length;
        if (neben < meisteNeben) return;
        if (neben > meisteNeben) beste = [];
        meisteNeben = neben;
        beste.add(bisher);
        return;
      }
      for (var i = ab; i < kreuzungen.length; i++) {
        final c = kreuzungen[i];
        if (bisher.isEmpty
            ? abstand[c] != 0
            : c.y - bisher.last.y < _laternenAbstand) {
          continue;
        }
        suche(i + 1, [...bisher, c]);
      }
    }

    suche(0, const []);
    if (beste.isEmpty) continue;
    return [
      for (final c in beste[rng.nextInt(beste.length)])
        // Die Kacheln schräg über einer Zelle sind immer Wand. Tor-Pfosten
        // lägen nur über der Tor-Reihe, und dort steht keine Laterne.
        Laterne(c, (
          2 * (maze.height - 1 - c.y),
          2 * c.x + (rng.nextBool() ? 2 : 0),
        )),
    ];
  }
  return const [];
}

bool _istLaternenKreuzung(
  Maze maze,
  Cell c,
  Map<Cell, int> abstand,
  List<Cell> crystals,
) =>
    _offen(maze, c).length >= 3 &&
    abstand[c]! <= _maxNebenWeg &&
    !crystals.contains(c);

class _Seitengang {
  const _Seitengang(
    this.ende,
    this.abzweig, {
    required this.nachbar,
    required this.knick,
  });

  final Cell ende;

  /// Das einzige offene Nachbarfeld des Endes.
  final Cell nachbar;

  /// Erste Kreuzung vom Ende aus.
  final Cell abzweig;

  /// Der Gang biegt zwischen Abzweig und Ende ab.
  final bool knick;
}

/// Der Seitengang mit der Sackgasse [ende], oder `null`, wenn er zu tief ist
/// oder zu weit neben dem geplanten Weg beginnt.
_Seitengang? _seitengang(Maze maze, Cell ende, Map<Cell, int> abstand) {
  var richtung = _offen(maze, ende).single;
  final nachbar = maze.neighbor(ende, richtung);
  var jetzt = nachbar;
  var knick = false;
  for (var tiefe = 1; tiefe <= _maxTiefe; tiefe++) {
    final weiter = [
      for (final d in _offen(maze, jetzt))
        if (d != richtung.opposite) d,
    ];
    if (weiter.isEmpty) return null;
    if (weiter.length >= 2) {
      return abstand[jetzt]! <= _maxNebenWeg
          ? _Seitengang(ende, jetzt, nachbar: nachbar, knick: knick)
          : null;
    }
    knick = knick || weiter.single != richtung;
    richtung = weiter.single;
    jetzt = maze.neighbor(jetzt, richtung);
  }
  return null;
}

List<Direction> _offen(Maze maze, Cell c) => [
  for (final d in Direction.values)
    if (maze.isOpen(c, d)) d,
];

/// Felder von jeder Zelle bis zum geplanten Weg (0 = auf dem Weg).
Map<Cell, int> _abstaendeZumWeg(Maze maze, List<Cell> route) {
  final abstand = {for (final c in route) c: 0};
  final offen = [...abstand.keys];
  for (var i = 0; i < offen.length; i++) {
    final c = offen[i];
    for (final d in _offen(maze, c)) {
      final n = maze.neighbor(c, d);
      if (abstand.containsKey(n)) continue;
      abstand[n] = abstand[c]! + 1;
      offen.add(n);
    }
  }
  return abstand;
}
