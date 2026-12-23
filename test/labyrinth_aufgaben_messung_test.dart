import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart' show LevelStatus;
import 'package:dreamfall/core/level_wahl.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/aufgaben_plaetze.dart' show gewinnReihen;
import 'helpers/maze_lagen.dart' show messSeed;
import 'helpers/spiel_bot.dart';

/// Kennzahlen K1 bis K5 zu „Aufgaben im Labyrinth“ (UX-Spec 11.10) und
/// Höchstgewinn (LA-61) mit den echten Plätzen. Alter 7, 100 Seeds je Level,
/// der Level-Seed wird gewählt wie im Spiel. Die Tabellen stehen in der
/// Testausgabe.
///
/// Volle Messung (rund 20 Minuten am Pi):
/// `flutter test --dart-define=MESSUNG=true test/labyrinth_aufgaben_messung_test.dart`.
/// Ohne den Schalter laufen nur 5 Seeds je Level, damit der normale Testlauf
/// kurz bleibt; Mittelwerte sind dann nicht aussagekräftig.
///
/// K5: Der Bot läuft den kürzesten Weg. Wird er mit „alles“ in „Kuscheltier“
/// eingeholt, spielt er denselben Plan noch einmal auf dem sicheren Weg
/// ([dingeSicher]) und muss dann gewinnen.

const _voll = bool.fromEnvironment('MESSUNG');
const _seedsJeLevel = _voll ? 100 : 5;

/// So oft darf der Bot auf dem kürzesten Weg höchstens eingeholt werden.
const _k5Hoechstens = _voll ? 1 : 0;

final _plaene = <int, List<LevelPlan>>{
  for (var level = 1; level <= 16; level++)
    level: [
      for (var s = 0; s < _seedsJeLevel; s++)
        waehleLevelPlan(
          ersterSeed: messSeed(s),
          erzeuge: (seed) => LevelPlan.generate(level: level, seed: seed),
        ),
    ],
};

double _mittel(Iterable<num> w) => w.fold(0.0, (a, b) => a + b) / w.length;
num _min(Iterable<num> w) => w.fold(w.first, (a, b) => a < b ? a : b);
num _max(Iterable<num> w) => w.fold(w.first, (a, b) => a > b ? a : b);
String _f(num v, [int n = 1]) => v.toStringAsFixed(n);

// ignore: avoid_print
void _zeile(List<Object> z) => print('| ${z.join(' | ')} |');

void _tabelle(String titel, List<String> spalten, List<List<Object>> zeilen) {
  // ignore: avoid_print
  print('\n## $titel');
  _zeile(spalten);
  _zeile([for (final _ in spalten) '---']);
  zeilen.forEach(_zeile);
}

void main() {
  test('K5: Der sichere Weg geht in jedem Plan auf und holt die Schäfchen '
      'unten vor Rätsel 1', () {
    var vorRaetsel = 0, dahinter = 0;
    for (final p in _plaene.values.expand((l) => l)) {
      final wo = 'Level ${p.level}, Seed ${p.seed}';
      final dinge = dingeSicher(p);
      final weg = wegMitAllem(p, dinge);
      for (final d in dinge.where((d) => d.erreichbar)) {
        expect(weg, contains(d.zelle), reason: wo);
      }
      final kristall = weg.indexOf(p.crystals.first);
      for (final c in p.schaefchen.where(p.imUnterenRaum)) {
        final hinterKristall = p.maze
            .shortestPath(p.maze.start, c)
            .contains(p.crystals.first);
        expect(weg.indexOf(c) > kristall, hinterKristall, reason: wo);
        hinterKristall ? dahinter++ : vorRaetsel++;
      }
    }
    expect(vorRaetsel, greaterThan(0));
    expect(dahinter, greaterThan(0));
  });

  test('K5: Level 3, Seed 712723: auf dem kürzesten Weg eingeholt, auf dem '
      'sicheren gewonnen', () {
    final p = LevelPlan.generate(level: 3, seed: 712723);
    expect(spiele(p, dinge: dingeImPlan(p)).eingeholt, isTrue);
    final sicher = spiele(p, dinge: dingeSicher(p));
    expect(sicher.status, LevelStatus.won);
    expect(sicher.schaefchen, p.schaefchen.length);
    expect(sicher.kleinsterAbstand, greaterThan(0.5));
  });

  test('Kennzahlen K1, K2, K3, K5 mit dem Spiel-Bot (11.10)', () {
    final kennzahlen = <List<Object>>[];
    final nebel = <List<Object>>[];
    final summe = List.filled(5, 0);
    var hinterTuer = 0, unerreichbar = 0;
    final faelle = <String>[];
    for (final MapEntry(key: level, value: plaene) in _plaene.entries) {
      final kurz = [for (final p in plaene) spiele(p)];
      final sterne = [
        for (final p in plaene) spiele(p, dinge: nurSternchen(p)),
      ];
      final alles = [for (final p in plaene) spiele(p, dinge: dingeImPlan(p))];
      // K5 auf dem kürzesten Weg. In die Mittelwerte geht für diese Seeds der
      // sichere Durchgang ein.
      var k5Kuscheltier = 0;
      for (final (i, p) in plaene.indexed) {
        final kuerzester = alles[i];
        if (!kuerzester.eingeholt) continue;
        k5Kuscheltier++;
        final sicher = alles[i] = spiele(p, dinge: dingeSicher(p));
        faelle.add(
          'Level $level, Seed ${p.seed}: kürzester Weg eingeholt (kleinster '
          'Abstand ${_f(kuerzester.kleinsterAbstand, 2)} Reihen), sicherer Weg '
          '${sicher.status == LevelStatus.won ? 'gewonnen' : 'NICHT gewonnen'} '
          '(${_f(sicher.kleinsterAbstand, 2)} Reihen)',
        );
        // ignore: avoid_print
        print(faelle.last);
      }
      for (final (i, p) in plaene.indexed) {
        final wo = 'Level $level, Seed ${p.seed}';
        // K5: In „Kuscheltier“ wird der Bot nie eingeholt, mit allen Dingen
        // spätestens auf dem sicheren Weg nicht.
        expect(kurz[i].eingeholt, isFalse, reason: wo);
        expect(sterne[i].eingeholt, isFalse, reason: wo);
        expect(alles[i].status, LevelStatus.won, reason: wo);
        // „Nimmt alles mit“ stimmt wörtlich.
        expect(sterne[i].sternchen, p.sternchen.length, reason: wo);
        expect(alles[i].sternchen, p.sternchen.length, reason: wo);
        expect(alles[i].schaefchen, p.schaefchen.length, reason: wo);
        final laternen = dingeImPlan(p).where((d) => d.art == DingArt.laterne);
        expect(
          alles[i].laternen,
          laternen.where((d) => d.erreichbar).length,
          reason: wo,
        );
        if (laternen.any((d) => d.vorKristall2)) hinterTuer++;
        if (laternen.any((d) => !d.erreichbar)) unerreichbar++;
        expect(alles[i].grummelGefunden, p.versteck != null, reason: wo);
      }
      double lauf(List<BotErgebnis> l) => _mittel(l.map((e) => e.laufzeit));
      double wische(List<BotErgebnis> l) => _mittel(l.map((e) => e.wische));
      String k1(List<BotErgebnis> l) =>
          '${_f(100 * _mittel(l.map((e) => e.anteilLabyrinth)))} %';
      String plus(double neu, double alt) =>
          '+${_f(100 * (neu / alt - 1), 0)} %';
      final k2 = [for (final p in plaene) entscheidungen(p, dingeImPlan(p))];
      if (_voll && level >= 4) {
        expect(
          _mittel(k2),
          greaterThanOrEqualTo(level <= 6 ? 3.7 : 4.8),
          reason: 'K2, Level $level',
        );
      }
      kennzahlen.add([
        level,
        _f(lauf(kurz)),
        _f(lauf(sterne)),
        _f(lauf(alles)),
        plus(lauf(alles), lauf(sterne)),
        k1(sterne),
        k1(alles),
        '${_f(_mittel(k2), 2)} (${_min(k2)}–${_max(k2)})',
        _f(wische(kurz)),
        _f(wische(alles)),
        plus(wische(alles), wische(kurz)),
        k5Kuscheltier,
        _f(_min(alles.map((e) => e.kleinsterAbstand)), 2),
      ]);

      // Fairness: K5 in den schnelleren Gruselstufen.
      int eingeholt(Gruselstufe stufe, List<Ding> Function(LevelPlan) dinge) {
        var n = 0;
        for (final p in plaene) {
          final q = LevelPlan.mitRaetselzeiten(
            p,
            puzzleSeconds: p.puzzleSeconds,
            gruselstufe: stufe,
          );
          if (spiele(q, dinge: dinge(q)).eingeholt) n++;
        }
        return n;
      }

      final k5 = [
        eingeholt(Gruselstufe.abenteuer, nurSternchen),
        eingeholt(Gruselstufe.spooky, nurSternchen),
        k5Kuscheltier,
        eingeholt(Gruselstufe.abenteuer, dingeImPlan),
        eingeholt(Gruselstufe.spooky, dingeImPlan),
      ];
      for (final (i, n) in k5.indexed) {
        summe[i] += n;
      }
      String anteil(bool Function(BotErgebnis) ok) =>
          '${_f(100 * alles.where(ok).length / alles.length, 0)} %';
      final laternen = _mittel(plaene.map((p) => p.laternen.length));
      nebel.add([
        level,
        '${_f(_mittel(alles.map((e) => e.nebelMax)))} von ${plaene.first.maze.height}',
        if (laternen == 0) ...[
          '–',
          '–',
          '–',
        ] else ...[
          '${_f(_mittel(alles.map((e) => e.halte.length)), 2)} von ${_f(laternen)}',
          anteil((e) => e.halte.isNotEmpty),
          anteil((e) => e.halteImBild.isNotEmpty),
        ],
        '${k5[0]} / ${k5[1]}',
        '${k5[3]} / ${k5[4]}',
      ]);
    }
    _tabelle('Kennzahlen', [
      'Level', 'Laufzeit kurz s', 'nur Sternchen s', 'alles s', //
      'K1 Laufzeit', 'Anteil nur Sternchen', 'Anteil alles', 'K2 (min–max)',
      'Wische kurz', 'Wische alles', 'K3', 'K5 Kuscheltier',
      'kleinster Abstand (Reihen)',
    ], kennzahlen);
    _tabelle('Nebel, Laternen, K5 in Abenteuer / spooky', [
      'Level', 'Nebel höchstens (Mittel, Reihen)', 'Halte je Level', //
      'Seeds mit Halt', 'Seeds mit sichtbarem Halt', 'K5 nur Sternchen',
      'K5 alles',
    ], nebel);
    // ignore: avoid_print
    print(
      'K5 von ${16 * _seedsJeLevel}, kürzester Weg: Kuscheltier ${summe[2]}, '
      'Abenteuer ${summe[3]}, spooky ${summe[4]} '
      '(nur Sternchen: Abenteuer ${summe[0]}, spooky ${summe[1]})\n'
      'Level mit einer Laterne hinter der Tür: $hinterTuer, davon nie zu '
      'erreichen (auch hinter Kristall 2): $unerreichbar\n'
      'Kuscheltier, auf dem kürzesten Weg eingeholt: '
      '${faelle.isEmpty ? 'kein Fall' : faelle.join('; ')}\n'
      'Für diese Seeds zählt in Mittelwerten und kleinstem Abstand der '
      'sichere Durchgang, die Spalten K5 zählen den kürzesten Weg.',
    );
    expect(summe[2], lessThanOrEqualTo(_k5Hoechstens), reason: '$faelle');
  }, timeout: const Timeout(Duration(minutes: 60)));

  test('LA-61, K4: Höchstgewinn höchstens 15 % des Zeitlimits', () {
    final zeilen = <List<Object>>[];
    for (final MapEntry(key: level, value: plaene) in _plaene.entries) {
      final anteile = [
        for (final p in plaene)
          gewinnReihen(
                laternen: p.laternen.length,
                schaefchenAmTor: p.schaefchen.where(p.imUnterenRaum).length,
                verstecke: p.versteck == null ? 0 : 1,
              ) /
              p.maze.height,
      ];
      expect(_max(anteile), lessThanOrEqualTo(0.15), reason: 'Level $level');
      if (level >= 4) {
        expect(_min(anteile), greaterThanOrEqualTo(0.08), reason: '$level');
      }
      final limit = _mittel(plaene.map((p) => p.timeLimit));
      zeilen.add([
        level,
        _f(limit, 0),
        '${_f(100 * _mittel(anteile))} %',
        '${_f(100 * _max(anteile))} %',
        _f(limit * _mittel(anteile)),
      ]);
    }
    _tabelle('Höchstgewinn', [
      'Level', 'Zeitlimit s', 'K4 Mittel', 'K4 größter Wert', 'Gewinn s', //
    ], zeilen);
  });
}
