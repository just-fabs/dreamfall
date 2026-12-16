import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Tippflächen aller Minigames in **dp** (B20 / R4a-02): jede antippbare
/// Fläche mindestens 48 × 48 dp, keine zwei Flächen überlappen.
///
/// Gemessen wird bei Handy-Größe: das Fenster ist w × h dp (dpr 1), der
/// Maßstab [s] ist der Spielzoom `floor(Breite_px / 168) / dpr` des Geräts.
/// Eine Tippfläche ist jeder `GestureDetector` mit `onTap`.
///
/// Zusätzlich (R4e): auf allen Größen, auch dem kurzen Handy 360 × 640 dp,
/// liegt das Pergament ganz im Bild, ohne die HUD-Schilder oben (Höhe
/// 32 Bühnen-px unter der Statusleiste) und die Atmen-/Hilfe-Knöpfe unten
/// (42 Bühnen-px über der Navigationsleiste) zu überdecken, und keine
/// Tippfläche ragt aus dem Bild.

typedef _Geraet = ({String name, double w, double h, double s});

final List<_Geraet> _geraete = [
  (name: '360x800 (s=2,0)', w: 360, h: 800, s: 2.0),
  (name: '412x915 (s=2,29)', w: 412, h: 915, s: 6 / 2.625),
  (name: '504x1100 (s=3,0)', w: 504, h: 1100, s: 3.0),
  (name: '360x640 (s=2,0)', w: 360, h: 640, s: 2.0),
];

const _mind = 48.0;

/// Bekannte Verstöße der **alten** Minigames gegen die 48 dp, die sich
/// beweisbar nicht beheben lassen: Schlüssel `Spiel|R<Rang>|<Gerät>` →
/// kleinste Tippfläche in dp (1 Nachkommastelle). Wird die Fläche kleiner
/// oder kommt ein Verstoß hinzu, schlägt der Test fehl; ist ein Eintrag
/// behoben, muss er hier gestrichen werden.
/// Sternbild R3–R6 bei 360 dp Breite (Maßstab 2,0): Zwei Sterne, deren Mitten
/// weniger als 24 px in einer Achse auseinander liegen, teilen sich die
/// Trefferfläche in der Mitte; eine Fläche ist dann 23 statt 24 Bühnen-px
/// (46 statt 48 dp) breit. Ab 412 dp (s = 2,29) gibt es das nicht. Kleine
/// Displays sind kein Zielfall (D28 Nachtrag 4, Regel 8). Die Werte hier sind
/// die der gezogenen Aufgaben (Seed 1: Ente/Schaf, 46 dp); den echten
/// Kleinstwert über alle 12 Vorlagen (Stern-Kumpel 44 dp bei 360 dp) hält
/// `sternbild_ui_test` („MS2-01“) fest.
const Map<String, double> _bekannt = {
  'sternbild|R3|360x640 (s=2,0)': 46.0,
  'sternbild|R3|360x800 (s=2,0)': 46.0,
  'sternbild|R4|360x640 (s=2,0)': 46.0,
  'sternbild|R4|360x800 (s=2,0)': 46.0,
  'sternbild|R5|360x640 (s=2,0)': 46.0,
  'sternbild|R5|360x800 (s=2,0)': 46.0,
  'sternbild|R6|360x640 (s=2,0)': 46.0,
  'sternbild|R6|360x800 (s=2,0)': 46.0,
};

/// Bekannte Pergament-Überläufe (HUD/Knöpfe überdeckt): Schlüssel wie oben →
/// Überlauf in dp (aufgerundet). Gleiche Regeln wie [_bekannt].
///
/// Code-Knacker R3–R6: 10 Zeilen (je 10 px) + Palette (24) + „Löschen“ (24)
/// brauchen 11 Bühnen-px mehr als frei sind. Rohre R4/R5: Brett 6 Zeilen
/// × 24 px = 144 px; R6 7 Zeilen = 168 px (7 × 48 dp = 336 dp von 444 dp
/// freier Höhe, dazu Banderole und Hilfe-Leiste). Spiegelbild R3–R6: zwei
/// Raster mit 4 Reihen je 24 px (48 dp bei s = 2,0) plus Ufer brauchen 44
/// Bühnen-px mehr Pergament als das Mockup; 360 × 640 hat nur 6 frei.
const Map<String, int> _kurzBekannt = {
  'codeKnacker|R3|360x640 (s=2,0)': 22,
  'codeKnacker|R4|360x640 (s=2,0)': 22,
  'codeKnacker|R5|360x640 (s=2,0)': 22,
  'codeKnacker|R6|360x640 (s=2,0)': 22,
  'rohre|R4|360x640 (s=2,0)': 24,
  'rohre|R5|360x640 (s=2,0)': 24,
  'rohre|R6|360x640 (s=2,0)': 72,
  'spiegel|R3|360x640 (s=2,0)': 68,
  'spiegel|R4|360x640 (s=2,0)': 68,
  'spiegel|R5|360x640 (s=2,0)': 68,
  'spiegel|R6|360x640 (s=2,0)': 68,
};

typedef _Messung = ({List<Rect> flaechen, Rect pergament});

Future<_Messung> _flaechen(
  WidgetTester tester,
  MinigameType type,
  int rang,
  _Geraet g,
) async {
  tester.view.physicalSize = Size(g.w, g.h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final p = createPuzzle(type, rang, Random(1));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(
          p,
          scale: g.s,
          topInset: 24,
          bottomInset: 24,
          onSolved: () {},
          onFailed: () {},
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  await tester.pump(const Duration(milliseconds: 50));
  return (
    flaechen: [
      for (final w in tester.widgetList<GestureDetector>(
        find.byType(GestureDetector),
      ))
        if (w.onTap != null) tester.getRect(find.byWidget(w)),
      // D18: Spieluhr-Tasten werten beim Aufsetzen (Listener statt onTap).
      for (final w in tester.widgetList<AufsetzFlaeche>(
        find.byType(AufsetzFlaeche),
      ))
        tester.getRect(find.byWidget(w)),
    ],
    pergament: tester.getRect(find.byKey(const ValueKey('pergament'))),
  );
}

String _fmt(Rect r) =>
    '${r.width.toStringAsFixed(1)}x${r.height.toStringAsFixed(1)}@'
    '${r.left.toStringAsFixed(0)},${r.top.toStringAsFixed(0)}';

void main() {
  setUp(() => Sfx.out = SilentAudio());

  final gesehen = <String>{};
  final gesehenKurz = <String>{};

  group('Tippflächen in dp (alle Minigames, alle Ränge)', () {
    for (final type in topfMinigames) {
      for (final g in _geraete) {
        for (var rang = 0; rang < rangAnzahl; rang++) {
          testWidgets('${type.name} R$rang, ${g.name}', (tester) async {
            final schluessel = '${type.name}|R$rang|${g.name}';
            final m = await _flaechen(tester, type, rang, g);
            final flaechen = m.flaechen;
            expect(flaechen, isNotEmpty);
            final klein = [
              for (final r in flaechen)
                if (r.width < _mind - 0.01 || r.height < _mind - 0.01) r,
            ];
            var ueberlappt = 0;
            for (var i = 0; i < flaechen.length; i++) {
              for (var j = i + 1; j < flaechen.length; j++) {
                final a = flaechen[i].intersect(flaechen[j]);
                if (a.width > 0.01 && a.height > 0.01) ueberlappt++;
              }
            }
            // Spiel-Flächen ohne den Hilfe-Knopf (der hat eigene Zeile).
            final hilfe = tester.getRect(find.byKey(const ValueKey('hilfe')));
            final kleinste = flaechen
                .where((r) => r != hilfe)
                .map((r) => min(r.width, r.height))
                .reduce(min);
            final hilfeMin = min(hilfe.width, hilfe.height);
            // ignore: avoid_print
            print(
              'DPTABELLE|${type.name}|R$rang|${g.name}|'
              'min=${kleinste.toStringAsFixed(1)}|hilfe=${hilfeMin.toStringAsFixed(1)}|n=${flaechen.length}|'
              'klein=${klein.length}|ueberlappt=$ueberlappt',
            );
            if (klein.isNotEmpty || _bekannt.containsKey(schluessel)) {
              gesehen.add(schluessel);
              final erwartet = _bekannt[schluessel];
              expect(
                erwartet,
                isNotNull,
                reason: '$schluessel: unter 48 dp ${klein.map(_fmt).toList()}',
              );
              expect(
                double.parse(kleinste.toStringAsFixed(1)),
                erwartet,
                reason: '$schluessel: kleinste Tippfläche weicht ab',
              );
            }
            expect(ueberlappt, 0, reason: 'Tippflächen überlappen');

            // Pergament im Bild, frei von HUD und unteren Knöpfen.
            final p = m.pergament;
            final obenFrei = 24 + 32 * g.s - g.s; // 1 Bühnen-px Rundung
            final untenFrei = g.h - 24 - 42 * g.s;
            final ueberlauf =
                max(0.0, obenFrei - p.top) +
                max(0.0, p.bottom - untenFrei) +
                max(0.0, -p.left) +
                max(0.0, p.right - g.w);
            final ueberlaufDp = ueberlauf <= 0.01 ? 0 : ueberlauf.ceil();
            final draussen = [
              for (final r in flaechen)
                if (r.left < -0.01 ||
                    r.right > g.w + 0.01 ||
                    r.top < -0.01 ||
                    r.bottom > g.h + 0.01)
                  r,
            ];
            // ignore: avoid_print
            print(
              'DPKURZ|${type.name}|R$rang|${g.name}|'
              'perg=${p.left.toStringAsFixed(1)},${p.top.toStringAsFixed(1)},'
              '${p.right.toStringAsFixed(1)},${p.bottom.toStringAsFixed(1)}|'
              'frei=${obenFrei.toStringAsFixed(1)}..${untenFrei.toStringAsFixed(1)}|'
              'ueberlauf=$ueberlaufDp|draussen=${draussen.length}',
            );
            if (ueberlaufDp > 0 || _kurzBekannt.containsKey(schluessel)) {
              gesehenKurz.add(schluessel);
              expect(
                ueberlaufDp,
                _kurzBekannt[schluessel] ?? 0,
                reason: '$schluessel: Pergament-Überlauf (dp)',
              );
            }
            expect(draussen, isEmpty, reason: 'Tippfläche außerhalb des Bilds');
          });
        }
      }
    }
  });

  test('Bekannte Ausnahmen stimmen mit der Messung', () {
    // Läuft nach den Messungen (gleiche Datei, Reihenfolge der Registrierung).
    expect(gesehen, _bekannt.keys.toSet());
    expect(gesehenKurz, _kurzBekannt.keys.toSet());
    // ignore: avoid_print
    print('DPBEKANNT|${gesehen.length}|${gesehenKurz.length}');
  });
}
