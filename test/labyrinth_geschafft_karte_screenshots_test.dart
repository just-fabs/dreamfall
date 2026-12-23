@Tags(['screenshot'])
library;

// Bilder von Geschafft-Karte, Mut-Buch-Plättchen und der Summe 120
// (UX-Spec 11.6). Ausgabe nach `build/screenshots/la-b10-*.png`.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/geschafft_karte.dart';
import 'helpers/profile_rig.dart';
import 'helpers/schaefchen.dart';

const _gold = Color(0xffffd25e);
const _weiss = Color(0xffffffff);

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  setUpAll(ladeSchrift);
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });

  for (final (r, f, schafe, hilfe) in [
    (4, 2, 2, true),
    (3, 0, 1, false),
    (2, 0, 0, false),
  ]) {
    testWidgets('LA-65, LA-66, LA-75: Karte im Spiel mit $r + $f + $schafe', (
      tester,
    ) async {
      setzeBildschirm(tester, 360, 800, 3);
      final key = GlobalKey();
      late DreamfallGame g;
      for (var seed = 1; ; seed++) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: DreamfallApp(
              key: UniqueKey(),
              seed: seed,
              startLevel: 7,
              setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
            ),
          ),
        );
        await frames(tester, 40);
        g = _spiel(tester);
        if (freieSchafe(g.session.plan, 2)) break;
      }
      final s = g.session, m = s.plan.maze;
      s.plan.sternchen.take(f).forEach(s.sammleSternchen);
      if (schafe > 0) {
        kommVorsTor(s, anzahl: schafe);
        s.steer(richtung(m.torUnten!, m.torOben!));
        while (s.herde.abgaben.isEmpty) {
          await frames(tester, 1);
        }
      }
      // Unterwegs aufgesammelte Sternchen dürfen das Bild nicht verfälschen.
      expect(s.sternchenGefunden, f);
      expect(s.schaefchenAbgegeben, schafe);
      g
        ..mutSterneLevel = r
        ..hilfeErstattet = hilfe
        ..overlays.add(Overlays.won);
      await frames(tester, 130);

      final k = g.pixelScale.value, karte = kartenRect(tester);
      expect(karte.size, Size(140 * k, 205 * k));
      expect(find.text('+${r + f + schafe} Mut-Sterne'), findsOneWidget);
      final a = await Aufnahme.von(tester, key);
      for (final (i, p) in sternZeile(r, f, 140, s: schafe).indexed) {
        expect(a.farbe(karte.topLeft, k, p.x + 5, p.y + 4), _gold);
        // Das Kreuz tragen nur die gefundenen Sterne, der Schäfchen-Stern ist
        // in jedem Pixel gleich dem Rätsel-Stern.
        expect(
          a.farbe(karte.topLeft, k, p.x + 8, p.y) == _weiss,
          i >= r && i < r + f,
          reason: 'Kreuz an Stern $i',
        );
      }
      if (schafe > 0) {
        final z = sternZeile(r, f, 140, s: schafe);
        for (var y = 0; y < 9; y++) {
          for (var x = 0; x < 9; x++) {
            if (sternPixelLeer(x, y)) continue;
            expect(
              a.farbe(karte.topLeft, k, z.last.x + x, 84 + y),
              a.farbe(karte.topLeft, k, z.first.x + x, 84 + y),
              reason: 'Stern-Pixel $x, $y',
            );
          }
        }
      }
      final name = 'la-b10-karte-$r-$f-$schafe${hilfe ? '-hilfe' : ''}';
      await a.speichere(tester, '$name-phone');
      await a.speichere(tester, name, rect: karte);
    });
  }

  for (final (n, raetsel, funde, schafe) in [
    (0, 0, 0, 0),
    (5, 3, 1, 1),
    (8, 4, 2, 2),
  ]) {
    testWidgets('LA-69: Plättchen mit $n Sternen', (tester) async {
      setzeBildschirm(tester, 360, 300, 1);
      const s = 10.0;
      List<int> level7(int v) => [for (var i = 0; i < 16; i++) i == 6 ? v : 0];
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Material(
              color: const Color(0xffcfae7a),
              child: Center(
                child: MutBuchPlaettchen(
                  s: s,
                  level: 7,
                  profil:
                      testProfil(
                        naechstesLevel: 8,
                        sterne: level7(raetsel),
                        geschafft: [for (var i = 0; i < 16; i++) i < 7],
                      ).copyWith(
                        fundeLevel: level7(funde),
                        schaefchenLevel: level7(schafe),
                      ),
                ),
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(MutBuchPlaettchen));
      final a = await Aufnahme.von(tester, key);
      Color pix(int x, int y) => a.farbe(rect.topLeft, s, x, y);
      const bild = ['.##.', '####', '####', '.##.'];
      for (var i = 0; i < 8; i++) {
        for (var y = 0; y < 4; y++) {
          for (var x = 0; x < 4; x++) {
            expect(
              pix(3 + 5 * (i % 4) + x, 8 + 5 * (i ~/ 4) + y) == _gold,
              i < n && bild[y][x] == '#',
              reason: 'Stern $i, Pixel $x, $y',
            );
          }
        }
      }
      // Die Zahl steht über den Sternen und berührt sie nicht.
      final zahl = gezeichneteTexte(tester).single;
      expect(zahl.text, '7');
      expect((zahl.rect.bottom - rect.top) / s, lessThanOrEqualTo(8));
      await a.speichere(tester, 'la-b10-plaettchen-$n', rect: rect.inflate(20));
    });
  }

  /// Nichts läuft über: Kein Text ragt aus dem Bild, keiner überlappt einen
  /// anderen. [ohneSchrumpfen] steht in voller Größe da.
  void pruefeTexte(WidgetTester tester, Set<String> ohneSchrumpfen) {
    expect(tester.takeException(), isNull);
    final texte = gezeichneteTexte(tester);
    final schirm = Offset.zero & (tester.view.physicalSize / 3);
    for (final (i, t) in texte.indexed) {
      expect(schirm.expandToInclude(t.rect), schirm, reason: t.text);
      if (ohneSchrumpfen.contains(t.text)) {
        expect(t.faktor, closeTo(1, 0.001), reason: t.text);
      }
      for (final u in texte.skip(i + 1)) {
        expect(
          t.rect.deflate(0.01).overlaps(u.rect),
          isFalse,
          reason: '„${t.text}“ über „${u.text}“',
        );
      }
    }
    expect({for (final t in texte) t.text}, containsAll(ohneSchrumpfen));
  }

  Future<GlobalKey> app(WidgetTester tester, Profil p) async {
    setzeBildschirm(tester, 360, 800, 3);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DreamfallApp(seed: 3, repository: repoMit([p])),
      ),
    );
    await frames(tester, 20);
    return key;
  }

  /// Der Text [t] liegt ganz in der engsten [PixelKarte] um ihn herum.
  void pruefeInKarte(WidgetTester tester, String t) {
    final karte = tester.getRect(
      find.ancestor(of: find.text(t), matching: find.byType(PixelKarte)).first,
    );
    expect(karte.expandToInclude(tester.getRect(find.text(t))), karte);
  }

  testWidgets('LA-70: A1, A2 und A8 mit 120 und WWWWWWWWWW', (tester) async {
    final p = profil120(fertig: true);
    expect(p.mutSterne, 120);
    final key = await app(tester, p);
    pruefeTexte(tester, {'WWWWWWWWWW', '120'});
    pruefeInKarte(tester, 'WWWWWWWWWW');
    pruefeInKarte(tester, '120');
    await (await Aufnahme.von(tester, key)).speichere(tester, 'la-b10-a1-120');

    await tapText(tester, 'WWWWWWWWWW', nach: 20);
    pruefeTexte(tester, {'WWWWWWWWWW'});
    expect(find.text('120'), findsNothing, reason: 'A2 zeigt keine Summe');
    await (await Aufnahme.von(tester, key)).speichere(tester, 'la-b10-a2');

    await tapKey(tester, 'mutbuch', nach: 30);
    pruefeTexte(tester, {'120', 'Mut-Sterne'});
    // Die Summe bleibt links vom Zurück-Knopf.
    expect(
      tester
          .getRect(find.text('120'))
          .overlaps(tester.getRect(find.bySemanticsLabel('Zurück'))),
      isFalse,
    );
    await (await Aufnahme.von(tester, key)).speichere(tester, 'la-b10-a8-120');
  });

  testWidgets('LA-70: Abspann mit 120', (tester) async {
    final key = await app(tester, profil120());
    await tapText(tester, 'WWWWWWWWWW', nach: 20);
    await tapText(tester, 'Weiter träumen', nach: 25);
    final g = _spiel(tester)
      ..mutSterneLevel = 4
      ..session.status = LevelStatus.won;
    await frames(tester, 20);
    for (var i = 0; i < 6; i++) {
      g.finaleWeiter();
      await frames(tester, 2);
    }
    for (var i = 0; i < 5; i++) {
      g.abspannWeiter();
    }
    // Neu aufbauen: Die Schlusskarte liest das Bild aus dem Spiel.
    g.overlays.remove(Overlays.abspann);
    await frames(tester, 2);
    g.overlays.add(Overlays.abspann);
    await frames(tester, 20);
    expect(find.byType(AbspannScreen), findsOneWidget);
    pruefeTexte(tester, {'120', 'Ende'});
    pruefeInKarte(tester, '120');
    final zahl = tester.getRect(find.text('120'));
    for (final n in [
      find.byType(VorleseKnopf),
      find.byKey(const ValueKey('abspann-mutbuch')),
      find.byType(MutStern),
    ]) {
      expect(zahl.overlaps(tester.getRect(n)), isFalse, reason: '$n');
    }
    await (await Aufnahme.von(
      tester,
      key,
    )).speichere(tester, 'la-b10-abspann-120');
  });
}

/// Leere Pixel im 9 × 9 Raster des Sterns (dort liegt das Pergament).
bool sternPixelLeer(int x, int y) => sternchenRaster[y][x] == '.';
