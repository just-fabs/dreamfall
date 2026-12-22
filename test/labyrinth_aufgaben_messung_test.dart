import 'dart:math';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/aufgaben_plaetze.dart';
import 'helpers/maze_lagen.dart' show messSeed;
import 'helpers/spiel_bot.dart';

/// Messung zu „Aufgaben im Labyrinth“ (UX-Spec Teil 11): Ist-Werte vor dem
/// Bau (11.10), Vorrat an Plätzen (LA-01, LA-02, LA-20, LA-40) und
/// Höchstgewinn (LA-61). Alter 7, 100 Seeds je Level. Die Tabellen stehen in
/// der Testausgabe; geprüft wird nur, was schon heute gelten muss.
///
/// Nach dem Bau: `dingeImPlan` in `helpers/spiel_bot.dart` ergänzen und
/// dieselbe Datei noch einmal laufen lassen.
///
/// Volle Messung (rund 3 Minuten am Pi):
/// `flutter test --dart-define=MESSUNG=true test/labyrinth_aufgaben_messung_test.dart`.
/// Ohne den Schalter laufen nur 5 Seeds je Level, damit der normale Testlauf
/// kurz bleibt; die Tabellen sind dann nicht aussagekräftig.

const seedsJeLevel = bool.fromEnvironment('MESSUNG') ? 100 : 5;

const _level = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];

final _plaene = <int, List<LevelPlan>>{};

List<LevelPlan> _planListe(int level) => _plaene.putIfAbsent(
  level,
  () => [
    for (var s = 0; s < seedsJeLevel; s++)
      LevelPlan.generate(level: level, seed: messSeed(s)),
  ],
);

double _mittel(Iterable<num> w) => w.fold(0.0, (a, b) => a + b) / w.length;
num _min(Iterable<num> w) => w.fold(w.first, (a, b) => a < b ? a : b);
num _max(Iterable<num> w) => w.fold(w.first, (a, b) => a > b ? a : b);
String _f(num v, [int n = 1]) => v.toStringAsFixed(n);
int _prozent<T>(List<T> l, bool Function(T) ok) =>
    (100 * l.where(ok).length / l.length).round();

// ignore: avoid_print
void _zeile(List<Object> z) => print('| ${z.join(' | ')} |');

void _kopf(String titel, List<String> spalten) {
  // ignore: avoid_print
  print('\n## $titel');
  _zeile(spalten);
  _zeile([for (final _ in spalten) '---']);
}

/// Verteilung, mit der die Vorhersage rechnet: Versteck nur, wo Grummel vor
/// Rätsel 2 zu finden ist.
bool _versteckBrauchbar(Seitengang g) => g.abstand == 0 && !g.hinterKristall2;

/// Dinge von heute plus die Plätze, die Teil 11 bekäme (ohne deren Wirkung
/// auf den Nebel).
List<Ding> _vorhersage(LevelPlan plan) {
  final p = AufgabenPlaetze(plan);
  final v = p.verteile(versteck: _versteckBrauchbar);
  return [
    ...dingeImPlan(plan),
    for (final s in v.schaefchen) Ding(DingArt.schaefchen, s.ende),
    if (v.versteck case final g?) Ding(DingArt.versteck, g.ende),
    for (final c in p.laternen(sollLaternen(plan.level)))
      Ding(DingArt.laterne, c),
  ];
}

void main() {
  test('Kennzahlen K1, K2, K3, K5 mit dem Spiel-Bot (11.10)', () {
    final ist = <List<Object>>[];
    final vor = <List<Object>>[];
    final nebel = <List<Object>>[];
    for (final level in _level) {
      final plaene = _planListe(level);
      final kurz = [for (final p in plaene) spiele(p)];
      final dinge = [for (final p in plaene) dingeImPlan(p)];
      final alles = [
        for (final (i, p) in plaene.indexed)
          spiele(p, weg: wegMitAllem(p, dinge[i])),
      ];
      for (final (i, e) in alles.indexed) {
        expect(kurz[i].eingeholt, isFalse, reason: 'Level $level, Seed $i');
        expect(e.eingeholt, isFalse, reason: 'Level $level, Seed $i');
        expect(
          e.sternchen,
          plaene[i].sternchen.length,
          reason: 'Level $level, Seed $i: Bot holt alle Sternchen',
        );
      }
      final hoehe = plaene.first.maze.height;
      double wische(List<BotErgebnis> l) => _mittel(l.map((e) => e.wische));
      String k1(List<BotErgebnis> l) =>
          '${_f(100 * _mittel(l.map((e) => e.anteilLabyrinth)))} %';
      String plus(List<BotErgebnis> l) =>
          '+${_f(100 * (wische(l) / wische(kurz) - 1), 0)} %';
      final k2 = [
        for (final (i, p) in plaene.indexed) entscheidungen(p, dinge[i]),
      ];
      final limits = [for (final p in plaene) p.timeLimit];
      ist.add([
        level,
        hoehe,
        '${_f(_mittel(limits), 0)} (${_f(_min(limits), 0)}–${_f(_max(limits), 0)})',
        _f(_mittel(limits) / hoehe),
        _f(_mittel(kurz.map((e) => e.laufzeit))),
        _f(_mittel(alles.map((e) => e.laufzeit))),
        _f(_mittel(alles.map((e) => e.warten))),
        _f(_mittel(kurz.map((e) => e.raetselzeit)), 0),
        k1(kurz),
        k1(alles),
        '${_f(_mittel(k2))} (${_min(k2)}–${_max(k2)})',
        _f(wische(kurz)),
        _f(wische(alles)),
        plus(alles),
        '${kurz.where((e) => e.eingeholt).length} / '
            '${alles.where((e) => e.eingeholt).length}',
        _f(_min(alles.map((e) => e.kleinsterAbstand)), 2),
      ]);

      // Vorhersage: gleicher Bot, zusätzlich die Plätze aus Teil 11.
      final neu = [for (final p in plaene) _vorhersage(p)];
      final wege = [
        for (final (i, p) in plaene.indexed) wegMitAllem(p, neu[i]),
      ];
      final teil11 = [
        for (final (i, p) in plaene.indexed) spiele(p, weg: wege[i]),
      ];
      final k2neu = [
        for (final (i, p) in plaene.indexed) entscheidungen(p, neu[i]),
      ];
      final ziel = level == 1 ? 0 : (level <= 3 ? 2 : (level <= 6 ? 4 : 5));
      vor.add([
        level,
        _f(_mittel(teil11.map((e) => e.laufzeit))),
        k1(alles),
        k1(teil11),
        '×${_f(_mittel(teil11.map((e) => e.anteilLabyrinth)) / _mittel(alles.map((e) => e.anteilLabyrinth)), 2)}',
        '${_f(_mittel(k2neu))} (${_min(k2neu)}–${_max(k2neu)})',
        ziel,
        '${_prozent(k2neu, (n) => n >= ziel)} %',
        _f(wische(teil11)),
        plus(teil11),
        teil11.where((e) => e.eingeholt).length,
      ]);

      // Wie oft kommt der Nebel überhaupt bis zu einer Laterne? Haltelinie
      // eine halbe Reihe unter der Zelle.
      var laternen = 0;
      var gehalten = 0;
      var levelMitHalt = 0;
      var sichtbar = 0;
      var levelSichtbar = 0;
      for (final (i, p) in plaene.indexed) {
        final l = AufgabenPlaetze(p).laternen(sollLaternen(level));
        final h = l.where((c) => teil11[i].nebelMax >= c.y - 0.5).length;
        laternen += l.length;
        gehalten += h;
        if (h > 0) levelMitHalt++;
        final s = l.where((c) => teil11[i].haltZuSehen(c.y)).length;
        sichtbar += s;
        if (s > 0) levelSichtbar++;
      }
      // Fairness: K5 in den schnelleren Gruselstufen.
      int eingeholt(Gruselstufe stufe, List<List<Ding>> d) {
        var n = 0;
        for (final (i, p) in plaene.indexed) {
          final q = LevelPlan.mitRaetselzeiten(
            p,
            puzzleSeconds: p.puzzleSeconds,
            gruselstufe: stufe,
          );
          if (spiele(q, weg: wegMitAllem(q, d[i])).eingeholt) n++;
        }
        return n;
      }

      nebel.add([
        level,
        '${_f(_mittel(teil11.map((e) => e.nebelMax)))} von $hoehe',
        laternen == 0 ? '–' : '$gehalten von $laternen',
        laternen == 0 ? '–' : '${(100 * levelMitHalt / plaene.length).round()} %',
        laternen == 0 ? '–' : '$sichtbar',
        laternen == 0 ? '–' : '${(100 * levelSichtbar / plaene.length).round()} %',
        '${eingeholt(Gruselstufe.abenteuer, dinge)} / '
            '${eingeholt(Gruselstufe.spooky, dinge)}',
        '${eingeholt(Gruselstufe.abenteuer, neu)} / '
            '${eingeholt(Gruselstufe.spooky, neu)}',
      ]);
    }
    _kopf('Ist-Messung', [
      'Level', 'Höhe', 'Zeitlimit s (min–max)', 'Reihenzeit s', //
      'Laufzeit kurz s', 'Laufzeit alles s', 'davon Warten am Tor s',
      'Rätselzeit s', 'K1 kurz', 'K1 alles', 'K2 (min–max)', 'Wische kurz',
      'Wische alles', 'K3', 'K5 kurz / alles', 'kleinster Abstand (Reihen)',
    ]);
    ist.forEach(_zeile);
    _kopf('Vorhersage mit den Plätzen aus Teil 11', [
      'Level', 'Laufzeit s', 'K1 ist', 'K1 neu', 'Faktor', 'K2 (min–max)', //
      'K2-Ziel', 'Seeds mit K2-Ziel', 'Wische', 'K3', 'K5',
    ]);
    vor.forEach(_zeile);
    _kopf('Nebel und Laternen, K5 in Abenteuer / spooky', [
      'Level', 'Nebel höchstens (Mittel, Reihen)', 'Laternen erreicht', //
      'Seeds mit mind. 1 Halt', 'davon beim Laufen im Bild',
      'Seeds mit sichtbarem Halt', 'eingeholt heute', 'eingeholt mit Plätzen',
    ]);
    nebel.forEach(_zeile);
  }, timeout: const Timeout(Duration(minutes: 14)));

  test('Vorrat an Plätzen (LA-01, LA-02, LA-20, LA-40)', () {
    final gaenge = <List<Object>>[];
    final quote = <List<Object>>[];
    final varianten = <List<Object>>[];
    final lampen = <List<Object>>[];
    for (final level in _level) {
      final p = [for (final q in _planListe(level)) AufgabenPlaetze(q)];
      final schafe = sollSchaefchen(level);
      final licht = sollLaternen(level);
      final versteck = sollVersteck(level) == 1;
      String m(int Function(AufgabenPlaetze) f) =>
          '${_f(_mittel(p.map(f)))} (${_min(p.map(f))})';
      gaenge.add([
        level,
        m((a) => a.raum(a.alleSeitengaenge, unten: true).length),
        m((a) => a.freiUnten.length),
        m((a) => a.raum(a.alleSeitengaenge, unten: false).length),
        m((a) => a.freiOben.length),
        m((a) => a.versteckWoertlich.length),
        m((a) => a.kreuzungen.length),
      ]);

      String pr(bool gilt, bool Function(AufgabenPlaetze) ok) =>
          gilt ? '${_prozent(p, ok)} %' : '–';
      bool woertlich(Seitengang g) => g.abstand == 0;
      bool hatVersteck(
        AufgabenPlaetze a,
        bool Function(Seitengang) gut, {
        bool schonen = true,
      }) =>
          a.verteile(versteck: gut, versteckSchonen: schonen).versteck != null;
      int zahl(AufgabenPlaetze a, {bool untenNoetig = true}) => a
          .verteile(versteck: woertlich, untenNoetig: untenNoetig)
          .schaefchen
          .length;
      quote.add([
        level,
        schafe,
        pr(schafe > 0, (a) => zahl(a) >= schafe),
        pr(schafe > 0, (a) => zahl(a) >= 1),
        pr(schafe == 2, (a) => a.freiUnten.length >= 2),
        licht,
        pr(licht > 0, (a) => a.laternen(licht).length >= licht),
        pr(licht > 0, (a) => a.laternen(licht).isNotEmpty),
        pr(versteck, (a) => hatVersteck(a, woertlich)),
        pr(versteck, (a) => hatVersteck(a, _versteckBrauchbar)),
        pr(
          versteck,
          (a) =>
              hatVersteck(a, _versteckBrauchbar) &&
              zahl(a) >= schafe &&
              a.laternen(licht).length >= licht,
        ),
      ]);

      varianten.add([
        level,
        pr(schafe > 0, (a) => zahl(a, untenNoetig: false) >= schafe),
        pr(
          schafe > 0,
          (a) => a.freiUnten.where((g) => g.tiefe >= 2).isNotEmpty,
        ),
        pr(versteck, (a) => hatVersteck(a, _versteckBrauchbar, schonen: false)),
        pr(versteck, (a) => hatVersteck(a, (g) => !g.hinterKristall2)),
        pr(
          versteck,
          (a) => hatVersteck(a, (g) => _versteckBrauchbar(g) && g.wandUnten),
        ),
        pr(
          versteck,
          (a) => hatVersteck(a, (g) => !g.hinterKristall2 && g.wandUnten),
        ),
        pr(
          versteck,
          (a) => hatVersteck(a, (g) => _versteckBrauchbar(g) && g.tiefe >= 2),
        ),
        pr(
          versteck,
          (a) => a
              .raum(a.alleSeitengaenge, unten: false)
              .any((g) => _versteckBrauchbar(g) && g.wandUnten),
        ),
      ]);

      lampen.add([
        level,
        licht,
        for (var n = licht; n >= 0; n--)
          pr(licht > 0, (a) => a.laternen(licht).length == n),
        for (var n = licht; n < 3; n++) '–',
        pr(
          licht > 0,
          (a) => a.laternen(licht, ersteAufWeg: false).length >= licht,
        ),
      ]);

      // Was schon heute gelten muss: Jeder Platz hält die Regeln aus 11.1.
      for (final a in p) {
        final v = a.verteile(versteck: woertlich);
        final enden = {
          for (final s in v.schaefchen) s.ende,
          if (v.versteck case final g?) g.ende,
        };
        expect(
          enden.length,
          v.schaefchen.length + (v.versteck == null ? 0 : 1),
        );
        expect(enden.intersection(a.plan.sternchen.toSet()), isEmpty);
        final l = a.laternen(licht);
        for (var i = 1; i < l.length; i++) {
          expect(l[i].y - l[i - 1].y, greaterThanOrEqualTo(3));
        }
      }
    }
    _kopf('Plätze je Level, Mittel (Minimum)', [
      'Level', 'Seitengänge unten', 'davon frei', 'Seitengänge oben', //
      'davon frei', 'frei oben, Abzweig auf dem Weg', 'Kreuzungen für Laternen',
    ]);
    gaenge.forEach(_zeile);
    _kopf('Anteil der Seeds mit voller Zahl', [
      'Level', 'Schäfchen Soll', 'Schäfchen voll', 'mind. 1 Schäfchen', //
      'LA-02: beide unten', 'Laternen Soll', 'Laternen voll',
      'mind. 1 Laterne', 'Versteck (LA-40 wörtlich)',
      'Versteck vor Rätsel 2 erreichbar', 'alles voll',
    ]);
    quote.forEach(_zeile);
    _kopf('Varianten', [
      'Level', 'Schäfchen voll, auch oben', 'Schäfchen unten mit Tiefe ≥ 2', //
      'Versteck ohne Schonen', 'Versteck, Abzweig ≤ 2 daneben',
      'Versteck mit Wand unten (W2 a)', 'W2 a und Abzweig ≤ 2 daneben',
      'Versteck mit Tiefe ≥ 2 (W1 c)', 'W2 a, wenn Versteck vor Sternchen käme',
    ]);
    varianten.forEach(_zeile);
    _kopf('Laternen: Verteilung der erreichten Zahl', [
      'Level', 'Soll', 'Soll erreicht', 'eine weniger', 'zwei weniger', //
      'drei weniger', 'voll, wenn irgendeine auf dem Weg steht',
    ]);
    lampen.forEach(_zeile);
  });

  test('Vorschlag: anderen Level-Seed ziehen, bis alle Plätze da sind', () {
    const versuche = 8;
    _kopf('Seed neu ziehen (Versteck mit Wand unten, alles voll)', [
      'Level', '1 Versuch', 'bis 3', 'bis 5', 'bis $versuche', //
      'Zeitlimit alle s', 'Zeitlimit gewählte s', 'ms je Plan (Pi, JIT)',
    ]);
    for (final level in [4, 5, 6, 7, 13, 14, 15, 16]) {
      final gebraucht = <int>[];
      final alle = <double>[];
      final gewaehlt = <double>[];
      final uhr = Stopwatch()..start();
      for (var s = 0; s < seedsJeLevel; s++) {
        // Wie im Spiel: Jeder Level-Seed kommt aus demselben Zufallsstrom.
        final rng = Random(messSeed(s));
        var n = 1;
        for (; n <= versuche; n++) {
          final plan = LevelPlan.generate(
            level: level,
            seed: rng.nextInt(1 << 31),
          );
          alle.add(plan.timeLimit);
          final a = AufgabenPlaetze(plan);
          final v = a.verteile(
            versteck: (g) => _versteckBrauchbar(g) && g.wandUnten,
          );
          if (v.versteck != null &&
              v.schaefchen.length >= sollSchaefchen(level) &&
              a.laternen(sollLaternen(level)).length >= sollLaternen(level)) {
            gewaehlt.add(plan.timeLimit);
            break;
          }
        }
        gebraucht.add(n);
      }
      uhr.stop();
      _zeile([
        level,
        for (final k in [1, 3, 5, versuche])
          '${_prozent(gebraucht, (n) => n <= k)} %',
        _f(_mittel(alle), 0),
        _f(_mittel(gewaehlt), 0),
        _f(uhr.elapsedMilliseconds / alle.length),
      ]);
    }
  });

  test('LA-61: Höchstgewinn höchstens 15 % des Zeitlimits', () {
    _kopf('Höchstgewinn', [
      'Level', 'Höhe', 'Zeitlimit s', 'Reihenzeit s', 'Gewinn Reihen (Soll)', //
      'Gewinn s', 'Anteil', 'größter Anteil je Seed (gezählt)',
      'mit 2 Rätsel-Lichtstößen (Mittel)',
    ]);
    for (final level in _level) {
      final plaene = _planListe(level);
      final hoehe = plaene.first.maze.height;
      final limit = _mittel(plaene.map((p) => p.timeLimit));
      final reihen = gewinnReihen(
        laternen: sollLaternen(level),
        schaefchenAmTor: sollSchaefchen(level),
        verstecke: sollVersteck(level),
      );
      final anteile = [
        for (final q in plaene)
          () {
            final a = AufgabenPlaetze(q);
            final v = a.verteile(versteck: _versteckBrauchbar);
            return gewinnReihen(
                  laternen: a.laternen(sollLaternen(level)).length,
                  schaefchenAmTor: v.schaefchen
                      .where((s) => q.imUnterenRaum(s.ende))
                      .length,
                  verstecke: v.versteck == null ? 0 : 1,
                ) /
                hoehe;
          }(),
      ];
      final stoss = _mittel([
        for (final q in plaene)
          2 * const Balancing().flashlightPushSeconds / q.timeLimit,
      ]);
      expect(reihen / hoehe, lessThanOrEqualTo(0.15), reason: 'Level $level');
      _zeile([
        level,
        hoehe,
        _f(limit, 0),
        _f(limit / hoehe),
        _f(reihen),
        _f(reihen * limit / hoehe),
        '${_f(100 * reihen / hoehe)} %',
        '${_f(100 * _max(anteile))} %',
        '${_f(100 * (reihen / hoehe + stoss))} %',
      ]);
    }
  });
}
