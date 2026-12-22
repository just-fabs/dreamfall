@Tags(['screenshot'])
library;

// Bilder von Grummel im Versteck (UX-Spec 11.4, Design-Spec 1.7 und 1.9).
// Ausgabe nach `build/screenshots/la-b7-*.png`, je ein Ausschnitt und das
// ganze Handy-Bild.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';
import 'helpers/versteck.dart';

final _mund = hex('#5b2a3a');
final _weiss = {hex('#ffffff'), hex('#fbf7ee')};

class _Szene {
  _Szene(this.tester, this.g, this.key);

  final WidgetTester tester;
  final DreamfallGame g;
  final GlobalKey key;

  VersteckComponent get grummel => g.world.children
      .whereType<VersteckComponent>()
      .firstWhere((v) => !v.oben);

  Offset get mitte {
    final v = g.session.plan.versteck!;
    return g.layout.cellCenter(v.x + 0.0, v.y + 0.0);
  }

  Rect get ausschnitt => Rect.fromCenter(center: mitte, width: 80, height: 64);

  Future<void> frames(int n, [int ms = 16]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  /// Läuft vom dritten auf das zweite Feld vor dem Versteck, der Nebel ist
  /// weit unten. Grummel sitzt [ms] lang da.
  Future<void> amVersteck({double ms = 1000}) async {
    final s = g.session, m = s.plan.maze, v = s.plan.versteck!;
    loeseRaetsel1(s);
    while (!s.torOffen) {
      s.update(0.016);
    }
    s
      ..started = true
      ..fog.elapsed = 0;
    final weg = m.shortestPath(v, m.torOben!);
    stelle(s, weg[3]);
    s.versteck.beginne(abtauchen: false);
    s.steer(richtung(weg[3], weg[2]));
    while (s.mover.cell != weg[2]) {
      await frames(1);
    }
    stelle(s, weg[2]);
    s.paused = true;
    await frames(60, 100);
    s.versteck.weiter(ms - s.versteck.ms);
    await frames(1);
  }

  /// Sein Bild ohne alles davor.
  Future<Pixel> allein() async {
    late Pixel p;
    await tester.runAsync(
      () async => p = await Pixel.von(ausschnitt, grummel.render),
    );
    return p;
  }

  /// Lächeln und Augen-Weiß liegen frei im Spielbild. [rand]: so viele
  /// Spalten am Rand darf die Wand verdecken.
  Future<void> pruefeGesicht(SpielBild b, {int rand = 0}) async {
    final a = await allein();
    final (cx, _) = versteckOrt(
      g.layout,
      g.session.plan.versteck!,
      grummel.radius,
    );
    final gesicht = [
      ...a.mit(_mund),
      for (final w in _weiss) ...a.mit(w),
    ].where((o) => (o.$1 - cx).abs() <= 9 - rand).toList();
    expect(gesicht.length, greaterThan(20));
    final frei = gesicht
        .where((o) => b.farbe(o.$1, o.$2) == a.farbe(o.$1, o.$2))
        .length;
    // Ein Glühwürmchen darf davor fliegen.
    expect(frei / gesicht.length, greaterThan(0.95));

    // Der Bauch liegt hinter der Wand unter der Zelle.
    final unten = unterkante(g.layout, g.session.plan.versteck!);
    final bauch = a.orte.where(
      (o) => o.$2 >= unten && a.farbe(o.$1, o.$2) != null,
    );
    expect(bauch, isNotEmpty);
    for (final (x, y) in bauch) {
      expect(b.farbe(x, y), isNot(a.farbe(x, y)), reason: 'Bauch $x $y');
    }
  }
}

/// Liegt das Schäfchen-Bett auf der Wand direkt unter dem Versteck?
bool _ueberDemBett(DreamfallGame g) {
  final l = g.layout, v = l.cellTile(g.session.plan.versteck!);
  final (r, c) = l.torKachel!;
  return v == (r - 1, c + (l.bettRechts ? 2 : -2));
}

Future<_Szene> _starte(
  WidgetTester tester,
  int level, {
  bool vonOben = false,
  bool ueberDemBett = false,
  Gruselstufe gruselstufe = Gruselstufe.kuscheltier,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 120; seed++) {
    final key = GlobalKey();
    final g = await starteSpiel(
      tester,
      level: level,
      seed: seed,
      key: key,
      gruselstufe: gruselstufe,
    );
    final p = g.session.plan, v = p.versteck;
    if (v == null || (seiteVon(p) == Seite.beide) != vonOben) continue;
    if (_ueberDemBett(g) != ueberDemBett) continue;
    final weg = p.maze.shortestPath(v, p.maze.torOben!);
    if (ueberDemBett) {
      if (!freieSchafe(p, 1)) continue;
      return _Szene(tester, g, key);
    }
    if (weg.length < 5 || weg.take(4).any(p.crystals.contains)) continue;
    return _Szene(tester, g, key);
  }
  throw StateError('kein Seed für Level $level');
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  for (final level in [4, 7, 13, 15]) {
    testWidgets('LA-53, LA-54: Grummel lugt, Level $level', (tester) async {
      final z = await _starte(tester, level);
      await z.amVersteck();
      final b = await z.bild();
      await b.speichere(tester, 'la-b7-lugt-level$level', z.ausschnitt);
      await z.pruefeGesicht(b);
    });
  }

  for (final level in [4, 7]) {
    testWidgets('Gang von oben: Die Wand schneidet nur den Augenrand an, '
        'Level $level', (tester) async {
      final z = await _starte(tester, level, vonOben: true);
      await z.amVersteck();
      final b = await z.bild();
      await b.speichere(tester, 'la-b7-von-oben-level$level', z.ausschnitt);
      await z.pruefeGesicht(b, rand: 2);
    });
  }

  testWidgets('Versteck über dem Schäfchen-Bett: so liegt beides '
      'übereinander', (tester) async {
    final z = await _starte(tester, 4, ueberDemBett: true);
    final s = z.g.session;
    kommVorsTor(s);
    insTor(s);
    while (s.herde.abgaben.isEmpty || s.herde.abgaben.single.ms < 1800) {
      await z.frames(1);
    }
    expect(s.versteck.lugt, isTrue);
    s.paused = true;
    await z.frames(60, 100);
    final b = await z.bild();
    await b.speichere(tester, 'la-b7-ueber-dem-bett', z.ausschnitt);
  });

  testWidgets('Ohren-Bild und Blinzeln', (tester) async {
    final z = await _starte(tester, 4);
    await z.amVersteck(ms: 2300);
    await (await z.bild()).speichere(tester, 'la-b7-ohren', z.ausschnitt);
    z.g.session.versteck.weiter(1175);
    await z.frames(1);
    await (await z.bild()).speichere(tester, 'la-b7-blinzelt', z.ausschnitt);
  });

  testWidgets('LA-47: In allen drei Gruselstufen dasselbe Bild', (
    tester,
  ) async {
    List<Color>? erstes;
    for (final stufe in Gruselstufe.values) {
      final z = await _starte(tester, 4, gruselstufe: stufe);
      await z.amVersteck();
      final b = await z.bild();
      await b.speichere(tester, 'la-b7-grusel-${stufe.name}', z.ausschnitt);
      await z.pruefeGesicht(b);
      final a = await z.allein();
      final hier = [
        for (final (x, y) in a.orte)
          if (a.farbe(x, y) != null) b.farbe(x, y),
      ];
      expect(hier, erstes ??= hier);
    }
  });

  testWidgets('LA-41: Abtauchen bei 200 ms, nach 400 ms ist nur Nebel da', (
    tester,
  ) async {
    final z = await _starte(tester, 4);
    final s = z.g.session, m = s.plan.maze;
    kommVorsTor(s, anzahl: 0);
    nebelAuf(s, m.torUnten!.y - 2.0);
    s.paused = true;
    await z.frames(60, 100);
    s.paused = false;
    insTor(s);
    while (!s.versteck.aktiv) {
      await z.frames(1, 10);
    }
    Rect kante() => Rect.fromLTWH(
      z.g.layout.mazeLeft,
      z.g.layout.cellCenter(0, s.fog.edge).dy - 24,
      z.g.layout.mazeRight - z.g.layout.mazeLeft,
      48,
    );
    int koerper(SpielBild b) {
      final r = kante();
      var n = 0;
      for (var y = r.top.round(); y < r.bottom.round(); y++) {
        for (var x = r.left.round(); x < r.right.round(); x++) {
          if (b.farbe(x, y) == grummelKoerper) n++;
        }
      }
      return n;
    }

    final voll = koerper(await z.bild());
    expect(voll, greaterThan(20));
    while (s.versteck.ms < 200) {
      await z.frames(1, 10);
    }
    var b = await z.bild();
    expect(s.versteck.tauchtAb, isTrue);
    expect(koerper(b), inExclusiveRange(0, voll));
    await b.speichere(tester, 'la-b7-abtauchen-200', kante());
    while (s.versteck.tauchtAb) {
      await z.frames(1, 10);
    }
    b = await z.bild();
    expect(koerper(b), 0);
    await b.speichere(tester, 'la-b7-abtauchen-danach', kante());
  });
}
