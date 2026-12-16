@Tags(['screenshot'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/ui/minigames/schatten_zeichnen.dart';
import 'package:dreamfall/ui/minigames/spiegel_zeichnen.dart';
import 'package:dreamfall/ui/minigames/sternbild_zeichnen.dart';
import 'package:dreamfall/ui/minigames/views_f.dart';
import 'package:dreamfall/ui/minigames/views_g.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart' as rig;
import 'helpers/messflaechen.dart';
import 'helpers/puzzle_tapper.dart';

/// Screenshot-Harness: lädt die echte Pixel-Schrift, rendert die wichtigsten
/// Screens in zwei Gerätegrößen und schreibt PNGs nach `build/screenshots/`
/// (CI lädt den Ordner als Artefakt `screenshots` hoch). Dieselben Szenen
/// prüfen zwei Dinge (ux-spec 2.4: „Kein Text unter Stufe 0,8“):
/// 1. die **Sollgröße** jedes [buehnenText] gegen Stufe 0,8 (absolut, R3-04),
/// 2. dass kein Text per FittedBox unter 80 % seiner Sollgröße schrumpft.
///
/// Lokal/CI: `flutter test --tags screenshot`. Der normale `flutter test`-Lauf
/// schließt diesen Test über `--exclude-tags screenshot` aus (B8, R1-17).

const _outDir = 'build/screenshots';
/// B8: Die Spec verbietet Text unter Stufe 0,8 (ux-spec 2.4).
const _minScale = 0.8;

class _Device {
  const _Device(this.name, this.w, this.h);
  final String name;
  final double w;
  final double h;
}

const _devices = [_Device('phone', 1080, 2400), _Device('fold', 1812, 2176)];

Future<void> _loadFont() async {
  final bytes = File('assets/fonts/PressStart2P-Regular.ttf').readAsBytesSync();
  final loader = FontLoader('PressStart2P')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

String? _textOf(RenderObject o) {
  if (o is RenderParagraph) return o.text.toPlainText();
  String? r;
  o.visitChildren((c) => r ??= _textOf(c));
  return r;
}

/// Sollgrößen, die absolut zu klein sind (R3-04 / R2b-10(f)).
///
/// Geprüft wird die **angeforderte Stufe** aus [BuehnenTextStufe] gegen den
/// absoluten Mindestwert [minStufe] (ux-spec 2.4: keine Stufe unter 0,8).
/// Vorher wurde nur relativ gemessen, wie stark ein Text innerhalb seiner
/// FittedBox schrumpft — ein Text mit `size: 0.6`, der gar nicht schrumpfte,
/// bestand den Test.
///
/// Texte ohne Marker (HUD, Minigames) haben eine eigene Skala; sie werden
/// weiter über [_geschrumpfteTexte] geprüft.
List<String> _zuKleineSollgroessen(WidgetTester tester, {double minStufe = _minScale}) {
  final bad = <String>[];
  for (final element in tester.allElements) {
    if (element.widget is! FittedBox) continue;
    final stufe = _stufeVon(element);
    if (stufe == null) continue;
    if (stufe < minStufe - 1e-9) {
      final text = _textOf(
        element.findRenderObject() ?? tester.binding.renderViews.first,
      );
      bad.add(
        'Stufe ${stufe.toStringAsFixed(2)} < ${minStufe.toStringAsFixed(2)} '
        '„${text?.replaceAll('\n', ' / ')}“',
      );
    }
  }
  return bad;
}

/// Stufe des umgebenden [BuehnenTextStufe], falls der Text so gebaut wurde.
double? _stufeVon(Element element) {
  double? stufe;
  element.visitAncestorElements((a) {
    final w = a.widget;
    if (w is BuehnenTextStufe) {
      stufe = w.stufe;
      return false;
    }
    return true;
  });
  return stufe;
}

/// Alle FittedBox-Texte, die stärker als [_minScale] schrumpfen.
List<String> _geschrumpfteTexte(WidgetTester tester, [double minScale = _minScale]) {
  final bad = <String>[];
  void visit(RenderObject o) {
    if (o is RenderFittedBox) {
      final c = o.child;
      if (c != null && c.hasSize && c.size.width > 0 && c.size.height > 0) {
        final k = min(
          o.size.width / c.size.width,
          o.size.height / c.size.height,
        );
        if (k < minScale - 0.002) {
          bad.add('${(k * 100).round()} % „${_textOf(c)?.replaceAll('\n', ' / ')}“');
        }
      }
    }
    o.visitChildren(visit);
  }

  visit(tester.binding.renderViews.first);
  return bad;
}


/// Pixel-Probe (Minispiele 2, Karte 5/7): rohe RGBA-Bytes des Bildes.
class _Bild {
  _Bild(this.w, this.h, this.rgba);
  final int w;
  final int h;
  final Uint8List rgba;

  bool liegtDrin(Rect r) =>
      r.left >= 0 && r.top >= 0 && r.right <= w && r.bottom <= h;

  /// Anzahl der Pixel genau der Farbe [farbe] (`#rrggbb`) in [r] (Bildpixel).
  int zaehle(Rect r, String farbe) {
    final c = int.parse(farbe.substring(1), radix: 16);
    var n = 0;
    for (var y = r.top.floor(); y < r.bottom.ceil() && y < h; y++) {
      for (var x = r.left.floor(); x < r.right.ceil() && x < w; x++) {
        final i = (y * w + x) * 4;
        if (((rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2]) == c) n++;
      }
    }
    return n;
  }
}

class _Rig {
  _Rig(this.tester, this.device);

  final WidgetTester tester;
  final _Device device;
  final key = GlobalKey();

  void setUpView() {
    tester.view.physicalSize = Size(device.w, device.h);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpApp(Widget app) async {
    await tester.pumpWidget(RepaintBoundary(key: key, child: app));
    await run(20);
  }

  Future<void> run(int frames) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> tapText(String t) async {
    await tester.tap(find.text(t), warnIfMissed: false);
    await run(10);
  }

  /// PNG schreiben und danach die Schrumpf-Prüfung.
  Future<void> shot(String name, {double minScale = _minScale}) async {
    await tester.runAsync(() async {
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: tester.view.devicePixelRatio);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      Directory(_outDir).createSync(recursive: true);
      File('$_outDir/${device.name}-$name.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    });
    expect(
      _zuKleineSollgroessen(tester),
      isEmpty,
      reason: '${device.name}/$name: Text mit Sollgröße unter Stufe 0,8',
    );
    expect(
      _geschrumpfteTexte(tester, minScale),
      isEmpty,
      reason:
          '${device.name}/$name: Text unter ${minScale * 100} % geschrumpft',
    );
  }

  /// Rohes Bild des Wurzel-Rahmens für die Pixel-Probe.
  Future<_Bild> rgba() async {
    final b = (await tester.runAsync(() async {
      final rb =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await rb.toImage(pixelRatio: tester.view.devicePixelRatio);
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      return _Bild(img.width, img.height, data!.buffer.asUint8List());
    }))!;
    return b;
  }

  /// Rechteck eines Elements in Bildpixeln.
  Rect pixelRect(Finder f) {
    final r = tester.getRect(f);
    final d = tester.view.devicePixelRatio;
    return Rect.fromLTRB(r.left * d, r.top * d, r.right * d, r.bottom * d);
  }

  /// Bühnen-Rechteck [b] in Bildpixeln.
  Rect pixelRectVon(Rect b) => buehnenRect(b.left, b.top, b.width, b.height);

  /// Bühnen-Rechteck (x, y, w, h) in Bildpixeln, aus dem Pergament-Marker.
  Rect buehnenRect(double x, double y, double w, double h) {
    final pg = tester.getRect(find.byKey(const ValueKey('pergament')));
    final s = game.pixelScale.value;
    final d = tester.view.devicePixelRatio;
    final ox = pg.left - 6 * s, oy = pg.top - 33 * s;
    return Rect.fromLTWH((ox + x * s) * d, (oy + y * s) * d, w * s * d, h * s * d);
  }

  /// Name muss vollständig ins Eingabefeld passen.
  void expectFieldFits() {
    final ed = tester.widget<EditableText>(find.byType(EditableText));
    final tp = TextPainter(
      text: TextSpan(text: ed.controller.text, style: ed.style),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(
      tp.width,
      lessThanOrEqualTo(tester.getSize(find.byType(EditableText)).width),
      reason: 'Name „${ed.controller.text}“ passt nicht ins Feld',
    );
  }

  DreamfallGame get game => tester
      .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
      .game!;
}

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

void main() {
  setUpAll(_loadFont);
  setUp(() => Sfx.out = SilentAudio());

  for (final d in _devices) {
    testWidgets('${d.name}: Auswahl (Schritt 1, 2, Intro, Albtraum taufen)', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(
        DreamfallApp(seed: 3, repository: InMemoryProfilRepository()),
      );
      await r.shot('a1-willkommen');
      await r.tapText('Einrichten');
      await r.shot('a3-sperre');
      await rig.loeseSperre(tester);
      await r.shot('a4a-alter');
      await r.tapText('8');
      await r.shot('a4a-alter-gewaehlt');
      await r.tapText('Weiter');
      await r.shot('a4b-gruselstufe');
      await r.tapText('Weiter');
      await r.shot('a4c-uebergabe');
      await r.tapText('Los!');

      await r.tapText('Mädchen');
      await tester.enterText(find.byType(TextField), 'Maximilian');
      await r.run(10);
      r.expectFieldFits();
      await r.shot('setup1-name');
      await r.tapText('Weiter');

      expect(find.text('Wer kommt mit?'), findsOneWidget);
      await r.tapText('Schnuffi');
      await r.shot('setup2-begleiter');
      await r.tapText('Weiter');

      await r.run(30);
      await r.shot('intro1');
      await r.tapText('Weiter');
      await r.tapText('Weiter');
      await r.tapText('Weiter');

      expect(find.text('Dein Monsterchen'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Grummelmax');
      await r.run(10);
      r.expectFieldFits();
      await r.shot('setup3-albtraum');
    });

    testWidgets('${d.name}: Profile (A1 mit 4 Profilen, A2, A5, A8, A9)', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      final repo = rig.repoMit([
        rig.testProfil(
          slot: 1,
          name: 'WWWWWWWWWW',
          albtraum: 'Grummelmax',
          naechstesLevel: 11,
          sterne: [4, 4, 3, 4, 2, 4, 3, 4, 4, 2, ...List.filled(6, 0)],
          geschafft: [for (var i = 0; i < 16; i++) i < 10],
        ),
        rig.testProfil(slot: 2, name: 'MMMMMMMMMM', alter: 8),
        rig.testProfil(slot: 3, name: 'Emma', alter: 4),
        rig.testProfil(slot: 4, name: 'Jonathan', alter: 9),
      ]);
      await r.pumpApp(DreamfallApp(seed: 3, repository: repo));
      await r.shot('a1-profilauswahl-4');

      await r.tapText('WWWWWWWWWW');
      await r.shot('a2-weiterspielen');
      await rig.tapKey(tester, 'mutbuch');
      await r.run(20);
      await r.shot('a8-mutbuch');
      await rig.tapKey(tester, 'zahnrad');
      await rig.loeseSperre(tester);
      await r.shot('a5-eltern-menue');

      await rig.tapText(tester, 'Zur Profilauswahl');
      await r.tapText('WWWWWWWWWW');
      await r.tapText('Weiter träumen');
      await r.run(30);
      await tester.binding.handlePopRoute();
      await r.run(10);
      expect(find.text('Pause'), findsOneWidget);
      await r.shot('a9-pause');
    });

    testWidgets('${d.name}: Mut-Buch leer, Profil bearbeiten', (tester) async {
      final r = _Rig(tester, d)..setUpView();
      final repo = rig.repoMit([rig.testProfil(name: 'Mira')]);
      await r.pumpApp(DreamfallApp(seed: 3, repository: repo));
      await r.tapText('Mira');
      await rig.tapKey(tester, 'mutbuch');
      await r.run(20);
      await r.shot('a8-mutbuch-leer');
      await rig.tapKey(tester, 'zahnrad');
      await rig.loeseSperre(tester);
      await rig.tapKey(tester, 'aendern-1');
      await r.run(10);
      await r.shot('a6-profil-aendern');
    });

    testWidgets('${d.name}: Level 1 mit HUD', (tester) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      expect(find.text('Level 1'), findsOneWidget);
      await r.shot('level1-hud');
    });

    // Welten 3 und 4: Start und mit Nebel/Grummel im Bild.
    for (final (level, tag) in [(9, 'unterwasser'), (13, 'suesswald')]) {
      testWidgets('${d.name}: Level $level ($tag) Start und Nebel', (
        tester,
      ) async {
        final r = _Rig(tester, d)..setUpView();
        await r.pumpApp(DreamfallApp(seed: 3, startLevel: level, setup: _kid));
        await r.run(30);
        expect(find.text('Level $level'), findsOneWidget);
        await r.shot('level$level-$tag-start');
        final fog = r.game.session.fog;
        fog.elapsed = fog.timeLimit * 0.12;
        await r.run(30);
        await r.shot('level$level-$tag-nebel');
        // Figur an die Tür: Himmel/Hintergrund und obere Wand im Bild
        fog.elapsed = 0;
        final sess = r.game.session;
        sess.mover.cell = sess.plan.maze.exit;
        await r.run(90);
        await r.shot('level$level-$tag-himmel');
      });
    }

    testWidgets('${d.name}: Minigame-Pergament mit Erklärung', (tester) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.currentPuzzle = createPuzzle(MinigameType.sudoku, 1, Random(1));
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      await r.shot('minigame-sudoku-erklaerung');
      await dismissIntro(tester);
      await r.run(10);
      await r.shot('minigame-sudoku-spiel');
    });

    // Die vier neuen Minigames: Anfang und schwerster Rang der Gruppe.
    for (final (type, rang, tag) in [
      (MinigameType.schiebepuzzle, 0, 'schiebepuzzle-r0'),
      (MinigameType.schiebepuzzle, 4, 'schiebepuzzle-r4'),
      (MinigameType.schiebepuzzle, 6, 'schiebepuzzle-r6'),
      (MinigameType.rohre, 0, 'rohre-r0'),
      (MinigameType.rohre, 6, 'rohre-r6'),
      (MinigameType.waage, 0, 'waage-r0'),
      (MinigameType.waage, 5, 'waage-r5'),
      (MinigameType.memory, 0, 'memory-r0'),
      (MinigameType.memory, 6, 'memory-r6'),
      // Minispiele 2, Karte 5/7: Schattenbilder R0 (3 Karten), R5 (5 Karten).
      (MinigameType.schatten, 0, 'schatten-r0'),
      (MinigameType.schatten, 5, 'schatten-r5'),
      // Minispiele 2, Karte 7/7: Was passt nicht? R0 (4 Karten), R5 (6 Karten).
      (MinigameType.wasPasstNicht, 0, 'wasPasstNicht-r0'),
      (MinigameType.wasPasstNicht, 5, 'wasPasstNicht-r5'),
      // Minispiele 2, Teil 2, Karte 2/4: Spiegelbild R0 (3 × 3), R5 (5 × 4).
      (MinigameType.spiegel, 0, 'spiegel-r0'),
      (MinigameType.spiegel, 5, 'spiegel-r5'),
      // Minispiele 2, Teil 2, Karte 4/4: Sternbild R0 (Würfelschilder), R5
      // (Zahlen).
      (MinigameType.sternbild, 0, 'sternbild-r0'),
      (MinigameType.sternbild, 5, 'sternbild-r5'),
      // R4e: die alten Spiele mit 48-dp-Tippflächen, leichtester/schwerster Rang.
      (MinigameType.wortraten, 0, 'wortraten-r0'),
      (MinigameType.wortraten, 6, 'wortraten-r6'),
      (MinigameType.sudoku, 0, 'sudoku-r0'),
      (MinigameType.sudoku, 6, 'sudoku-r6'),
      (MinigameType.logik, 0, 'logik-r0'),
      (MinigameType.logik, 6, 'logik-r6'),
    ]) {
      testWidgets('${d.name}: Minigame $tag', (tester) async {
        final r = _Rig(tester, d)..setUpView();
        await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
        await r.run(30);
        final g = r.game;
        g.currentPuzzle = createPuzzle(type, rang, Random(1));
        g.overlays.add(Overlays.puzzle);
        await r.run(20);
        await dismissIntro(tester);
        await r.run(10);
        // Die Banderole „Was passt nicht?“ darf bis 75 % schrumpfen (D28
        // Nachtrag 4, Regel 6, Hinweis 8), alle anderen bis 80 %.
        await r.shot(
          'minigame-$tag',
          minScale: type == MinigameType.wasPasstNicht ? 0.75 : _minScale,
        );
        if (type == MinigameType.memory) {
          final m = g.currentPuzzle! as MemoryPuzzle;
          final a = m.matched.indexOf(false);
          final b = [
            for (var i = 0; i < m.cards.length; i++)
              if (i != a && m.cards[i] == m.cards[a]) i,
          ].single;
          await tapKey(tester, 'memory-$a');
          await tapKey(tester, 'memory-$b');
          await r.run(10);
          await r.shot('minigame-$tag-paar');
        }
      });
    }


    // Minispiele 2, Karte 5/7: Schattenbilder. Jede Aufnahme nennt ihren
    // Zeitpunkt und prüft per Pixel-Probe, dass das Element im Bild liegt.
    Future<_Rig> schattenStart(
      WidgetTester tester,
      int rang,
      int seed, {
      bool los = true,
      SchattenPuzzle? puzzle,
    }) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.currentPuzzle = puzzle ?? SchattenPuzzle.generate(rang, Random(seed));
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      if (los) {
        await dismissIntro(tester);
        await r.run(10);
      }
      return r;
    }

    Future<void> schattenLoese(_Rig r, SchattenPuzzle p) async {
      for (final i in p.aufgabe.richtigeKarten) {
        await tapKey(r.tester, 'schatten-karte-$i');
      }
    }

    void probeKartenImBild(_Rig r, _Bild b, SchattenPuzzle p) {
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        final k = r.pixelRect(find.byKey(ValueKey('schatten-karte-$i')));
        expect(b.liegtDrin(k), isTrue, reason: 'Karte $i im Bild');
        // Kartenrand (Tinte #5b3b20) oder weggelegt/gedrückt-Rand sichtbar.
        expect(b.zaehle(k, '#5b3b20'), greaterThan(0), reason: 'Karte $i Rand');
      }
    }

    testWidgets('${d.name}: ms2-schatten-r0 (500 ms nach „Los!“, Aufgabe 1)', (
      tester,
    ) async {
      final r = await schattenStart(tester, 0, 1);
      final p = r.game.currentPuzzle! as SchattenPuzzle;
      await r.shot('ms2-schatten-r0');
      final b = await r.rgba();
      final bild = r.pixelRectVon(schattenBildBuehne(p));
      expect(b.liegtDrin(bild), isTrue);
      expect(b.zaehle(bild, '#4a3f38'), greaterThan(bild.width * bild.height ~/ 5),
          reason: 'Schatten in Schattenfarbe im Bild');
      expect(p.aufgabe.karten.length, 3);
      probeKartenImBild(r, b, p);
      final wand = r.pixelRect(find.byKey(const ValueKey('schatten-wand')));
      expect(b.zaehle(wand, '#d9c08e'), greaterThan(0), reason: 'Wand');
      expect(b.zaehle(r.buehnenRect(19, 108, 8, 18), '#fff6ea'), greaterThan(0),
          reason: 'Nachtlicht (Kerzenwachs) im Bild');
    });

    testWidgets('${d.name}: ms2-schatten-r3 (5 Karten, 500 ms nach „Los!“)', (
      tester,
    ) async {
      final r = await schattenStart(tester, 3, 2);
      final p = r.game.currentPuzzle! as SchattenPuzzle;
      expect(p.aufgabe.karten.length, 5);
      await r.shot('ms2-schatten-r3');
      final b = await r.rgba();
      probeKartenImBild(r, b, p);
      final bild = r.pixelRectVon(schattenBildBuehne(p));
      expect(b.liegtDrin(bild), isTrue);
      expect(b.zaehle(bild, '#4a3f38'), greaterThan(0));
    });

    testWidgets('${d.name}: ms2-schatten-r5 (R5, Aufgabe 2, eine Karte '
        'weggelegt, 500 ms nach dem Tipp)', (tester) async {
      final r = await schattenStart(tester, 5, 3);
      final p = r.game.currentPuzzle! as SchattenPuzzle;
      await schattenLoese(r, p);
      await r.run(60); // > 800 ms: Aufgabe 2
      expect(p.aufgabeNr, 1);
      var f = 0;
      while (p.aufgabe.istRichtig(f)) {
        f++;
      }
      await tapKey(tester, 'schatten-karte-$f');
      await r.run(30); // 480 ms nach dem Tipp, Wackeln vorbei
      expect(p.karte(f), SchattenKarte.weggelegt);
      await r.shot('ms2-schatten-r5');
      final b = await r.rgba();
      probeKartenImBild(r, b, p);
      final k = r.pixelRect(find.byKey(ValueKey('schatten-karte-$f')));
      expect(b.zaehle(k, '#d8cfc4'), greaterThan(100), reason: 'graue Fläche');
      final bild = r.pixelRectVon(schattenBildBuehne(p));
      expect(b.liegtDrin(bild), isTrue);
      expect(b.zaehle(bild, '#4a3f38'), greaterThan(0));
      // Fortschritt: ein Quadrat gold (x 54–58, y 57–61).
      expect(b.zaehle(r.buehnenRect(54, 57, 5, 5), '#ffd25e'), greaterThan(0));
    });

    testWidgets('${d.name}: ms2-schatten-geloest (R0, 3. Aufgabe, 600 ms nach '
        'dem Tipp: Bild fertig, Wölkchen, Goldrahmen)', (tester) async {
      final r = await schattenStart(tester, 0, 4);
      final p = r.game.currentPuzzle! as SchattenPuzzle;
      for (var a = 0; a < 2; a++) {
        await schattenLoese(r, p);
        await r.run(60);
      }
      expect(p.aufgabeNr, 2);
      await schattenLoese(r, p);
      await r.run(36); // 576 ms nach dem Tipp
      expect(p.solved, isTrue);
      expect(find.byKey(const ValueKey('schatten-wolke')), findsOneWidget);
      await r.shot('ms2-schatten-geloest');
      final b = await r.rgba();
      final wolke = r.pixelRect(find.byKey(const ValueKey('schatten-wolke')));
      expect(b.liegtDrin(wolke), isTrue);
      expect(b.zaehle(wolke, '#fff6df'), greaterThan(wolke.width * 4));
      final bild = r.pixelRectVon(schattenBildBuehne(p));
      expect(b.liegtDrin(bild), isTrue);
      expect(b.zaehle(bild, '#4a3f38'), 0, reason: 'Schatten ganz zum Bild');
      final i = p.aufgabe.richtigeKarten.single;
      final k = r.pixelRect(find.byKey(ValueKey('schatten-karte-$i')));
      expect(b.zaehle(k.inflate(2 * r.game.pixelScale.value * 3), '#ffd25e'),
          greaterThan(0), reason: 'Goldrahmen');
      probeKartenImBild(r, b, p);
    });

    testWidgets('${d.name}: ms2-schatten-r6-halb (R6, zwei Dinge, erste '
        'Karte richtig, 600 ms danach)', (tester) async {
      SchattenPuzzle? doppel;
      for (var seed = 0; seed < 500 && doppel == null; seed++) {
        final c = SchattenPuzzle.generate(6, Random(seed));
        if (c.aufgaben[0].doppel) doppel = c;
      }
      final r = await schattenStart(tester, 6, 0, puzzle: doppel);
      final p = doppel!;
      final i = p.aufgabe.richtigeKarten.first;
      await tapKey(tester, 'schatten-karte-$i');
      await r.run(36);
      expect(p.aufgabeGeloest, isFalse);
      await r.shot('ms2-schatten-r6-halb');
      final b = await r.rgba();
      final bild = r.pixelRectVon(schattenBildBuehne(p));
      expect(b.liegtDrin(bild), isTrue);
      expect(b.zaehle(bild, '#4a3f38'), greaterThan(0), reason: 'zweiter Teil');
      final z = p.aufgabe.ziele.indexOf(p.aufgabe.karten[i]);
      final farbe = SchattenRaster.von(p.aufgabe.ziele[z], p.aufgabe.lage);
      final cs = <String>{
        for (var y = 0; y < farbe.hoehe; y++)
          for (var x = 0; x < farbe.breite; x++)
            if (farbe.farbe(x, y) != null)
              '#${(farbe.farbe(x, y)!.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
      };
      var farbig = 0;
      for (final c in cs) {
        farbig += b.zaehle(bild, c);
      }
      expect(farbig, greaterThan(0), reason: 'erster Teil farbig');
      probeKartenImBild(r, b, p);
    });

    testWidgets('${d.name}: ms2-schatten-erklaerung (300 ms nach dem Öffnen, '
        'Schatten-Phase)', (tester) async {
      final r = await schattenStart(tester, 0, 5, los: false);
      await r.run(10);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      await r.shot('ms2-schatten-erklaerung');
      final b = await r.rgba();
      final bildRect = r.buehnenRect(30, 60, 32, 32);
      expect(b.liegtDrin(bildRect), isTrue);
      expect(b.zaehle(bildRect, '#4a3f38'), greaterThan(50),
          reason: 'Teddy-Schatten 2-fach im Erklärbild');
      final teddy = r.buehnenRect(80, 68, 16, 16);
      expect(b.liegtDrin(teddy), isTrue);
      expect(b.zaehle(teddy, '#c8864e'), greaterThan(20),
          reason: 'farbiger Teddy 1-fach');
    });

    // Minispiele 2, Teil 2, Karte 2/4: Spiegelbild. Jede Aufnahme nennt ihren
    // Zeitpunkt und prüft per Pixel-Probe, dass das Element im Bild liegt.
    SpiegelPuzzle spiegelAus(int rang, List<String> zeilen, {int farben = 1}) =>
        SpiegelPuzzle.ausAufgabe(
          rang,
          SpiegelAufgabe(
            spalten: zeilen.first.length,
            reihen: zeilen.length,
            farben: farben,
            vorlage: [
              for (final z in zeilen)
                for (final c in z.split(''))
                  switch (c) {
                    'S' => SpiegelFeld.stern,
                    'M' => SpiegelFeld.mond,
                    _ => SpiegelFeld.leer,
                  },
            ],
          ),
        );

    /// Die Lage der Felder, wie die Ansicht sie gerade benutzt (wächst bei
    /// kleinem Maßstab für 48 dp, siehe `SpiegelLayout`).
    SpiegelLayout layoutVon(_Rig r) => r.tester
        .state<SpiegelViewState>(find.byType(SpiegelView))
        .layout;

    /// Bühnen-Rechteck im Bild. `buehnenRect` rechnet vom Pergament-Marker;
    /// ist das Pergament je Seite [SpiegelLayout.breiteExtra] breiter,
    /// rückt dessen Ursprung um genau so viel.
    Rect sr(_Rig r, SpiegelLayout l, double x, double y, double w, double h) =>
        r.buehnenRect(x + l.breiteExtra, y, w, h);

    Future<_Rig> spiegelStart(
      WidgetTester tester,
      SpiegelPuzzle p, {
      bool los = true,
    }) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.currentPuzzle = p;
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      if (los) {
        await dismissIntro(tester);
        await r.run(10);
      }
      return r;
    }

    /// Prüft: Vorlage, Ufer und Teich liegen im Bild, Stern-Felder (Gold)
    /// und Glyphen (Tinte) sind da.
    void probeSpiegel(
      _Rig r,
      _Bild b,
      SpiegelPuzzle p, {
      bool teichFelder = true,
      bool wasserkante = true,
    }) {
      final l = layoutVon(r);
      final vor = sr(r, l, l.x0 - 1, l.oben, l.breite + 2, l.hoehe + 2);
      expect(b.liegtDrin(vor), isTrue, reason: 'Vorlage im Bild');
      final ufer = sr(r, l, l.teichX, l.uferY, l.teichBreite, 6);
      expect(b.liegtDrin(ufer), isTrue);
      expect(b.zaehle(ufer, '#5fa872'), greaterThan(100), reason: 'Gras');
      // Der Goldrahmen der Hilfe deckt die Wasserkante (2 px) ab.
      if (wasserkante) {
        expect(b.zaehle(ufer, '#3f7fa8'), greaterThan(50), reason: 'Kante');
      }
      final teich = sr(r, l, l.teichX, l.teichY, l.teichBreite, l.hoehe + 2);
      expect(b.liegtDrin(teich), isTrue, reason: 'Teich im Bild');
      expect(b.zaehle(teich, '#7fc8f0'), greaterThan(100), reason: 'Wasser');
      // Vorlage: je Feld an ein Stern-/Mond-Feld mit Tinte-Glyphe.
      for (var i = 0; i < p.aufgabe.felder; i++) {
        final f = l.vorlageFeld(i);
        final rect = sr(r, l, f.left, f.top, l.feld, l.feld);
        expect(b.liegtDrin(rect), isTrue);
        switch (p.aufgabe.vorlage[i]) {
          case SpiegelFeld.stern:
            expect(
              b.zaehle(rect, '#ffd25e'),
              greaterThan(0),
              reason: 'Gold $i',
            );
            expect(
              b.zaehle(rect, '#2b1c12'),
              greaterThan(0),
              reason: 'Stern $i',
            );
          case SpiegelFeld.mond:
            expect(
              b.zaehle(rect, '#ff9a5c'),
              greaterThan(0),
              reason: 'Orange $i',
            );
            expect(
              b.zaehle(rect, '#2b1c12'),
              greaterThan(0),
              reason: 'Mond $i',
            );
          case SpiegelFeld.leer:
            expect(
              b.zaehle(rect, '#efdcb1'),
              greaterThan(0),
              reason: 'leer $i',
            );
            expect(b.zaehle(rect, '#2b1c12'), 0);
        }
      }
      // Jedes Teich-Feld an der Stelle seiner Trefferfläche (halbe Fuge).
      for (var i = 0; i < p.aufgabe.felder; i++) {
        final t = r.pixelRect(find.byKey(ValueKey('spiegel-feld-$i')));
        final f = l.teichFeld(i);
        final feld = sr(r, l, f.left, f.top, l.feld, l.feld);
        expect(t.contains(feld.center), isTrue, reason: 'Treffer $i');
        expect(
          t.width,
          closeTo(
            feld.width +
                2 * r.game.pixelScale.value * r.tester.view.devicePixelRatio,
            1.5,
          ),
        );
        if (!teichFelder) continue;
        switch (p.feld(i)) {
          case SpiegelFeld.stern:
            expect(
              b.zaehle(feld, '#ffd25e'),
              greaterThan(0),
              reason: 'Teich Gold $i',
            );
            expect(b.zaehle(feld, '#2b1c12'), greaterThan(0));
          case SpiegelFeld.mond:
            expect(
              b.zaehle(feld, '#ff9a5c'),
              greaterThan(0),
              reason: 'Teich Orange $i',
            );
          case SpiegelFeld.leer:
            expect(
              b.zaehle(feld, '#b7e3fa'),
              greaterThan(0),
              reason: 'Teich leer $i',
            );
        }
      }
    }

    testWidgets('${d.name}: ms2-spiegel-r0 (500 ms nach „Los!“, R0, ein Stern '
        'im Teich gesetzt wie im Mockup)', (tester) async {
      final p = spiegelAus(0, ['S..', '..S', '...']);
      final r = await spiegelStart(tester, p);
      await tapKey(tester, 'spiegel-feld-5'); // Mitte rechts
      await r.run(31); // Tipp liegt 500 ms zurück, Wackeln ruht
      expect(p.feld(5), SpiegelFeld.stern);
      await r.shot('ms2-spiegel-r0');
      final b = await r.rgba();
      probeSpiegel(r, b, p);
    });

    testWidgets('${d.name}: ms2-spiegel-r5 (R5, 5 × 4, Stern und Mond, ein '
        'Feld falsch wie im Mockup)', (tester) async {
      final p = spiegelAus(5, ['S..S.', '.S.M.', '....S', '..M..'], farben: 2);
      final r = await spiegelStart(tester, p);
      for (final (i, n) in [(15, 1), (18, 1), (13, 2), (12, 1)]) {
        for (var k = 0; k < n; k++) {
          await tapKey(tester, 'spiegel-feld-$i');
        }
      }
      await r.run(31);
      expect(p.feld(15), SpiegelFeld.stern);
      expect(p.feld(13), SpiegelFeld.mond);
      expect(p.feld(12), SpiegelFeld.stern, reason: 'ein falsches Feld');
      expect(p.solved, isFalse);
      await r.shot('ms2-spiegel-r5');
      final b = await r.rgba();
      probeSpiegel(r, b, p);
      final l = layoutVon(r);
      // Beide Farben im Teich: Gold und Orange.
      final teich = sr(r, l, l.teichX, l.teichY, l.teichBreite, l.hoehe + 2);
      expect(b.zaehle(teich, '#ff9a5c'), greaterThan(0), reason: 'Mond-Feld');
      expect(b.zaehle(teich, '#fff6c2'), greaterThan(0), reason: 'Wellenlinie');
    });

    testWidgets('${d.name}: ms2-spiegel-r3 (4 × 4, Felder 17, 500 ms nach '
        '„Los!“, Teich leer)', (tester) async {
      final p = SpiegelPuzzle.generate(3, Random(7));
      final r = await spiegelStart(tester, p);
      await r.run(31);
      await r.shot('ms2-spiegel-r3');
      final b = await r.rgba();
      probeSpiegel(r, b, p);
    });

    testWidgets('${d.name}: ms2-spiegel-welle (R0, gelöst, 250 ms nach dem '
        'Tipp: Welle läuft)', (tester) async {
      final p = spiegelAus(0, ['S..', '..S', '...']);
      final r = await spiegelStart(tester, p);
      await tapKey(tester, 'spiegel-feld-5');
      await tapKey(tester, 'spiegel-feld-6');
      expect(p.solved, isTrue);
      await r.run(14); // ≈ 250 ms nach dem Tipp
      await r.shot('ms2-spiegel-welle');
      final b = await r.rgba();
      probeSpiegel(r, b, p, teichFelder: false);
      final l = layoutVon(r);
      // Mitte der Welle: die mittlere Reihe blitzt (#fff6c2 über das Feld).
      final mitte = l.teichFeld(3);
      expect(
        b.zaehle(
          sr(r, l, mitte.left, mitte.top, l.feld, l.feld),
          '#fff6c2',
        ),
        greaterThan(100),
        reason: 'Welle: mittlere Reihe blitzt',
      );
    });

    testWidgets('${d.name}: ms2-spiegel-hilfe (R0, Hilfe: Felder gesetzt, '
        'Goldrahmen um den Teich)', (tester) async {
      final p = spiegelAus(0, ['S..', '..S', '...']);
      final r = await spiegelStart(tester, p);
      await tapKey(tester, 'hilfe');
      await r.run(3);
      for (var i = 0; i < 2; i++) {
        final flaeche = find.byKey(const ValueKey('atem-flaeche'));
        final geste = await tester.startGesture(tester.getCenter(flaeche));
        await tester.pump(const Duration(milliseconds: 2600));
        await geste.up();
        if (i == 0) await tester.pump(const Duration(milliseconds: 2300));
      }
      for (var i = 0; i < 400 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(p.solved, isTrue);
      await r.run(40); // 640 ms: alle Felder da (3 · 120 ms), Rahmen steht
      await r.shot('ms2-spiegel-hilfe');
      final b = await r.rgba();
      probeSpiegel(r, b, p, wasserkante: false);
      final l = layoutVon(r);
      final rahmen = sr(r, l, l.teichX - 2, l.teichY - 2, l.teichBreite + 4, l.hoehe + 6);
      expect(b.liegtDrin(rahmen), isTrue);
      // Der Goldrahmen: 2 px breite Gold-Streifen links und rechts vom Teich.
      expect(
        b.zaehle(sr(r, l, l.teichX - 2, l.teichY, 2, l.hoehe + 2), '#ffd25e'),
        greaterThan(50),
        reason: 'Goldrahmen links',
      );
      expect(
        b.zaehle(sr(r, l, l.teichX + l.teichBreite, l.teichY, 2, l.hoehe + 2), '#ffd25e'),
        greaterThan(50),
        reason: 'Goldrahmen rechts',
      );
    });

    testWidgets('${d.name}: ms2-spiegel-erklaerung (300 ms nach dem Öffnen)', (
      tester,
    ) async {
      final p = spiegelAus(0, ['S..', '..S', '...']);
      final r = await spiegelStart(tester, p, los: false);
      await r.run(10);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      await r.shot('ms2-spiegel-erklaerung');
      final b = await r.rgba();
      final l = layoutVon(r);
      final vorlage = sr(r, l, 52, 60, 24, 24);
      expect(b.liegtDrin(vorlage), isTrue);
      expect(
        b.zaehle(vorlage, '#ffd25e'),
        greaterThan(20),
        reason: 'Stern-Feld in der Vorlage 2 × 2',
      );
      final teich = sr(r, l, 52, 88, 24, 24);
      expect(b.liegtDrin(teich), isTrue);
      expect(b.zaehle(teich, '#7fc8f0'), greaterThan(20), reason: 'Teich');
    });

    // Minispiele 2, Teil 2, Karte 4/4: Sternbild. Jede Aufnahme nennt ihren
    // Zeitpunkt und prüft per Pixel-Probe, dass das Element im Bild liegt.
    SternbildPuzzle sternAus(
      int rang,
      SternbildVorlage v, {
      SternbildRegel regel = SternbildRegel.wuerfel,
      List<int>? zahlen,
      bool ring = true,
    }) => SternbildPuzzle.ausAufgabe(
      rang,
      SternbildAufgabe(
        vorlage: v,
        gespiegelt: false,
        dx: 0,
        dy: 0,
        regel: regel,
        beschriftungen: zahlen ?? [for (var i = 1; i <= v.sterne; i++) i],
        startRing: ring,
      ),
    );

    Future<_Rig> sternStart(
      WidgetTester tester,
      SternbildPuzzle p, {
      bool los = true,
    }) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.currentPuzzle = p;
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      if (los) {
        await dismissIntro(tester);
        await r.run(10);
      }
      return r;
    }

    Rect stern12(_Rig r, SternPunkt s) =>
        r.buehnenRect(s.x - 6.0, s.y - 6.0, 12, 12);

    /// Der Himmel liegt im Bild, jeder Stern ist wach (Goldkörper) oder
    /// schläft (Blaukörper), jedes Schild liegt im Bild und trägt seine
    /// Pergamentfläche (solange es nicht ausgeblendet ist).
    void probeSternbild(
      _Rig r,
      _Bild b,
      SternbildPuzzle p, {
      required int wach,
      bool schilder = true,
    }) {
      final a = p.aufgabe;
      final himmel = r.buehnenRect(12, 56, 104, 158);
      expect(b.liegtDrin(himmel), isTrue, reason: 'Himmel im Bild');
      expect(b.zaehle(himmel, '#1a2d45'), greaterThan(5000), reason: 'Nacht');
      for (var i = 0; i < a.anzahl; i++) {
        final st = stern12(r, a.sterne[i]);
        expect(b.liegtDrin(st), isTrue, reason: 'Stern $i im Bild');
        expect(
          b.zaehle(st, i < wach ? '#ffe07a' : '#3d5a80'),
          greaterThan(10),
          reason: 'Stern $i ${i < wach ? 'wach' : 'schläft'}',
        );
        final sf = a.schildFlaeche(i);
        final sr = r.buehnenRect(
          sf.links,
          sf.oben,
          sf.rechts - sf.links,
          sf.unten - sf.oben,
        );
        expect(b.liegtDrin(sr), isTrue, reason: 'Schild $i im Bild');
        final pergament = b.zaehle(sr, '#f7e9c6');
        if (schilder) {
          expect(pergament, greaterThan(10), reason: 'Schild $i da');
        } else {
          expect(pergament, 0, reason: 'Schild $i ausgeblendet');
        }
      }
    }

    /// Hilfe-Knopf, zwei Atemzüge, dann löst die Hilfe das Rätsel (der
    /// Begleiter verbindet den Rest).
    Future<void> loeseDurchHilfe(WidgetTester tester, SternbildPuzzle p) async {
      await tapKey(tester, 'hilfe');
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 2; i++) {
        final flaeche = find.byKey(const ValueKey('atem-flaeche'));
        final geste = await tester.startGesture(tester.getCenter(flaeche));
        await tester.pump(const Duration(milliseconds: 2600));
        await geste.up();
        if (i == 0) await tester.pump(const Duration(milliseconds: 2300));
      }
      for (var i = 0; i < 400 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(p.solved, isTrue);
    }

    /// Läuft in 16-ms-Schritten, bis die Schilder ganz ausgeblendet sind
    /// (`schildAlpha` 0), und hält dort an. Nach der Hilfe steht das Bild
    /// danach noch 1 s ohne „Geschafft!“ da (MS2-02: Aufnahme als Beleg
    /// „kein Schild auf dem Bild“ nur, wenn beides stimmt). Nach dem Tippen
    /// kommt die Banderole im selben Bild, in dem die Schilder weg sind; dort
    /// gibt es keine solche Aufnahme.
    Future<void> bisSchilderWeg(WidgetTester tester) async {
      final st = tester.state<SternbildViewState>(find.byType(SternbildView));
      for (var i = 0; i < 200 && st.ansicht.schildAlpha > 0; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(st.ansicht.schildAlpha, 0, reason: 'Schilder ganz weg');
      expect(st.ansicht.bildAlpha, 1, reason: 'Bild ganz da');
      expect(st.banner, isNull, reason: 'Banderole noch nicht über dem Bild');
    }

    testWidgets('${d.name}: ms2-sternbild-r0 (R0, Kreisel, Stern 1 und 2 '
        'verbunden, 500 ms nach dem Tipp, Ring auf Stern 1)', (tester) async {
      final p = sternAus(0, SternbildVorlage.kreisel);
      final r = await sternStart(tester, p);
      await tapKey(tester, 'stern-0');
      await tapKey(tester, 'stern-1');
      await r.run(31);
      expect(p.naechster, 2);
      await r.shot('ms2-sternbild-r0');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 2);
      // Goldlinie von Stern 1 zu 2 (Mitte zwischen den beiden).
      final s0 = p.aufgabe.sterne[0], s1 = p.aufgabe.sterne[1];
      final mitte = r.buehnenRect(
        (s0.x + s1.x) / 2 - 3,
        (s0.y + s1.y) / 2 - 3,
        6,
        6,
      );
      expect(b.zaehle(mitte, '#ffd25e'), greaterThan(10), reason: 'Linie');
      // Ring auf Stern 1: Pixel oben über dem Stern.
      // (Der Ring pulsiert: die Farbe ist Gold in 60–100 % Deckkraft, also
      // nie die Himmelsfarbe.)
      final ringStelle = r.buehnenRect(s0.x - 1.0, s0.y - 9.0, 2, 1);
      expect(
        b.zaehle(ringStelle, '#1a2d45'),
        lessThan(ringStelle.width * ringStelle.height),
        reason: 'Startring',
      );
    });

    testWidgets('${d.name}: ms2-sternbild-r2 (R2, Pilz, Zahlen 1–6, '
        '500 ms nach „Los!“, nichts verbunden; Rang 2 nach Spec 10.5: '
        '6 Sterne, Mond oder Pilz)', (tester) async {
      final p = sternAus(
        2,
        SternbildVorlage.pilz,
        regel: SternbildRegel.aufsteigend,
      );
      expect(p.aufgabe.anzahl, 6);
      expect(sternbildRaenge[2].vorlagen, contains(SternbildVorlage.pilz));
      final r = await sternStart(tester, p);
      await r.run(31);
      await r.shot('ms2-sternbild-r2');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 0);
      // Die Ziffern (Tinte) liegen auf den Schildern.
      for (var i = 0; i < 6; i++) {
        final sf = p.aufgabe.schildFlaeche(i);
        final sr = r.buehnenRect(
          sf.links + 1,
          sf.oben + 1,
          sf.rechts - sf.links - 2,
          sf.unten - sf.oben - 2,
        );
        expect(
          b.zaehle(sr, '#4a2f1b') + b.zaehle(sr, '#2b1c12'),
          greaterThan(3),
          reason: 'Ziffer $i',
        );
      }
    });

    testWidgets('${d.name}: ms2-sternbild-r4-kumpel (R4, Stern-Kumpel, '
        'Zahlen 1–10, Stern 1 bis 4 verbunden, Ring auf Stern 1)', (
      tester,
    ) async {
      final p = sternAus(
        4,
        SternbildVorlage.sternKumpel,
        regel: SternbildRegel.aufsteigend,
      );
      expect(p.aufgabe.anzahl, 10);
      expect(sternbildRaenge[4].vorlagen, contains(SternbildVorlage.sternKumpel));
      final r = await sternStart(tester, p);
      for (var i = 0; i < 4; i++) {
        await tapKey(tester, 'stern-$i');
      }
      await r.run(31);
      await r.shot('ms2-sternbild-r4-kumpel');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 4);
      final s0 = p.aufgabe.sterne[0];
      final ringStelle = r.buehnenRect(s0.x - 1.0, s0.y - 9.0, 2, 1);
      expect(
        b.zaehle(ringStelle, '#1a2d45'),
        lessThan(ringStelle.width * ringStelle.height),
        reason: 'Startring',
      );
    });

    testWidgets('${d.name}: ms2-sternbild-r1-wuerfel5 (R1, Haus, Würfel 1–5, '
        'Stern 1 und 2 verbunden: das Schild mit 5 Punkten ist zu sehen)', (
      tester,
    ) async {
      final p = sternAus(1, SternbildVorlage.haus);
      expect(p.aufgabe.anzahl, 5);
      expect(p.aufgabe.beschriftungen, [1, 2, 3, 4, 5]);
      final r = await sternStart(tester, p);
      await tapKey(tester, 'stern-0');
      await tapKey(tester, 'stern-1');
      await r.run(31);
      await r.shot('ms2-sternbild-r1-wuerfel5');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 2);
      // Schild 5: fünf Punkte (2 × 2, Tinte) auf dem Pergament.
      final sf = p.aufgabe.schildFlaeche(4);
      final sr = r.buehnenRect(
        sf.links + 1,
        sf.oben + 1,
        sf.rechts - sf.links - 2,
        sf.unten - sf.oben - 2,
      );
      final s3 = p.aufgabe.schildFlaeche(2);
      final sr3 = r.buehnenRect(
        s3.links + 1,
        s3.oben + 1,
        s3.rechts - s3.links - 2,
        s3.unten - s3.oben - 2,
      );
      expect(
        b.zaehle(sr, '#2b1c12'),
        greaterThan(b.zaehle(sr3, '#2b1c12')),
        reason: 'Schild 5 trägt mehr Punkte als Schild 3',
      );
    });

    testWidgets('${d.name}: ms2-sternbild-r5 (R5, Schaf, Zahlen 2–16, '
        'Stern 1 bis 3 verbunden, kein Ring)', (tester) async {
      final p = sternAus(
        5,
        SternbildVorlage.schaf,
        regel: SternbildRegel.zweierschritte,
        zahlen: [2, 4, 6, 8, 10, 12, 14, 16],
        ring: false,
      );
      final r = await sternStart(tester, p);
      for (var i = 0; i < 3; i++) {
        await tapKey(tester, 'stern-$i');
      }
      await r.run(31);
      await r.shot('ms2-sternbild-r5');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 3);
      final s0 = p.aufgabe.sterne[0];
      final ringStelle = r.buehnenRect(s0.x - 1.0, s0.y - 9.0, 2, 1);
      expect(
        b.zaehle(ringStelle, '#1a2d45'),
        greaterThanOrEqualTo(ringStelle.width * ringStelle.height * 0.9),
        reason: 'kein Ring ab R5 (dort ist nur Himmel)',
      );
    });

    testWidgets('${d.name}: ms2-sternbild-geloest (R5, Schaf, 2 Sterne getippt, '
        'die Hilfe löst den Rest: Bild ganz da, Schilder ganz weg, Funkeln, '
        'noch ohne „Geschafft!“)', (
      tester,
    ) async {
      final p = sternAus(
        5,
        SternbildVorlage.schaf,
        regel: SternbildRegel.zweierschritte,
        zahlen: [2, 4, 6, 8, 10, 12, 14, 16],
        ring: false,
      );
      final r = await sternStart(tester, p);
      for (var i = 0; i < 2; i++) {
        await tapKey(tester, 'stern-$i');
      }
      // MS2-02: Bei 850 ms nach dem letzten Tipp waren die Schilder noch zu
      // 6 % sichtbar, bei 900 ms sind sie weg, aber dann liegt „Geschafft!“
      // schon über dem Bild. Nach der Hilfe steht das Bild 1 s ohne
      // Banderole da: dort gilt „Schilder ganz weg, Bild ganz da“.
      await loeseDurchHilfe(tester, p);
      await bisSchilderWeg(tester);
      await r.shot('ms2-sternbild-geloest');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 8, schilder: false);
      final himmel = r.buehnenRect(12, 56, 104, 158);
      expect(b.liegtDrin(himmel), isTrue);
      // Das Schaf liegt im Himmel; sein Rechteck ist kein reiner Himmel mehr.
      final (x, y) = sternbildBildEcke(p.aufgabe);
      final bild = r.buehnenRect(
        x.toDouble(),
        y.toDouble(),
        p.aufgabe.bildBreite.toDouble(),
        p.aufgabe.bildHoehe.toDouble(),
      );
      expect(b.liegtDrin(bild), isTrue);
      expect(
        b.zaehle(bild, '#1a2d45'),
        lessThan(bild.width * bild.height * 0.7),
        reason: 'Schaf gezeichnet',
      );
      // Alle Sterne wach.
      for (var i = 0; i < 8; i++) {
        expect(
          b.zaehle(stern12(r, p.aufgabe.sterne[i]), '#ffe07a'),
          greaterThan(10),
          reason: 'Stern $i wach',
        );
      }
      // Funkel-Kreuz: weißer Punkt im Himmel.
      expect(
        b.zaehle(r.buehnenRect(14, 58, 100, 154), '#ffffff'),
        greaterThan(0),
      );
    });

    testWidgets('${d.name}: ms2-sternbild-mond-geloest (R2, Mond, offenes '
        'Bild: keine Schlusslinie, Hilfe hat gelöst, Schilder ganz weg)', (
      tester,
    ) async {
      final p = sternAus(
        2,
        SternbildVorlage.mond,
        regel: SternbildRegel.aufsteigend,
      );
      expect(p.aufgabe.geschlossen, isFalse);
      final r = await sternStart(tester, p);
      for (var i = 0; i < 2; i++) {
        await tapKey(tester, 'stern-$i');
      }
      await loeseDurchHilfe(tester, p);
      await bisSchilderWeg(tester);
      await r.shot('ms2-sternbild-mond-geloest');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 6, schilder: false);
      // Keine Linie vom letzten zum ersten Stern (Mitte der Strecke, ein
      // Stück neben dem Bild: nur Himmel).
      final s0 = p.aufgabe.sterne[0], s5 = p.aufgabe.sterne[5];
      final mitte = r.buehnenRect(
        (s0.x + s5.x) / 2 - 1,
        (s0.y + s5.y) / 2 - 1,
        2,
        2,
      );
      expect(b.zaehle(mitte, '#ffd25e'), 0, reason: 'keine Schlusslinie');
    });

    // Lösungsbilder aller 12 Vorlagen (Phone): Bild ganz da, Schilder weg.
    // Das Bild darf keine Verbindungslinie überdecken (Abstand wird in
    // `sternbild_test.dart` gemessen; hier sieht man es).
    if (d.name == 'phone') {
      for (final v in SternbildVorlage.values) {
        testWidgets('${d.name}: ms2-sternbild-geloest-${v.name} (Lösungsbild '
            '${v.bild.label}, Hilfe hat gelöst, Schilder ganz weg)', (
          tester,
        ) async {
          final p = sternAus(
            2,
            v,
            regel: SternbildRegel.aufsteigend,
            ring: false,
          );
          final r = await sternStart(tester, p);
          await tapKey(tester, 'stern-0');
          await loeseDurchHilfe(tester, p);
          await bisSchilderWeg(tester);
          await r.shot('ms2-sternbild-geloest-${v.name}');
          final b = await r.rgba();
          probeSternbild(r, b, p, wach: v.sterne, schilder: false);
          final (x, y) = sternbildBildEcke(p.aufgabe);
          final bild = r.buehnenRect(
            x.toDouble(),
            y.toDouble(),
            p.aufgabe.bildBreite.toDouble(),
            p.aufgabe.bildHoehe.toDouble(),
          );
          expect(b.liegtDrin(bild), isTrue, reason: 'Bild im Himmel');
          expect(
            b.zaehle(bild, '#1a2d45'),
            lessThan(bild.width * bild.height * 0.8),
            reason: '${v.bild.label} gezeichnet',
          );
        });
      }
    }

    testWidgets('${d.name}: ms2-sternbild-hilfe (R0, Hilfe: alles '
        'verbunden, Bild steht, Schilder weg)', (tester) async {
      final p = sternAus(0, SternbildVorlage.kreisel);
      final r = await sternStart(tester, p);
      await tapKey(tester, 'hilfe');
      await r.run(3);
      for (var i = 0; i < 2; i++) {
        final flaeche = find.byKey(const ValueKey('atem-flaeche'));
        final geste = await tester.startGesture(tester.getCenter(flaeche));
        await tester.pump(const Duration(milliseconds: 2600));
        await geste.up();
        if (i == 0) await tester.pump(const Duration(milliseconds: 2300));
      }
      for (var i = 0; i < 400 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(p.solved, isTrue);
      await r.run(88); // ≈ 1,4 s: 4 Sterne · 150 ms + Schlusslinie + Bild
      await r.shot('ms2-sternbild-hilfe');
      final b = await r.rgba();
      probeSternbild(r, b, p, wach: 4, schilder: false);
    });

    testWidgets('${d.name}: ms2-sternbild-erklaerung (300 ms nach dem '
        'Öffnen)', (tester) async {
      final p = sternAus(0, SternbildVorlage.kreisel);
      final r = await sternStart(tester, p, los: false);
      await r.run(10);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      await r.shot('ms2-sternbild-erklaerung');
      final b = await r.rgba();
      // Drei Sterne mit Würfelschild bei x 34 / 58 / 82, y 66.
      for (final x in [34.0, 58.0, 82.0]) {
        final st = r.buehnenRect(x, 66, 12, 12);
        expect(b.liegtDrin(st), isTrue);
        final sch = r.buehnenRect(x, 80, 12, 12);
        expect(b.liegtDrin(sch), isTrue);
        expect(b.zaehle(sch, '#f7e9c6'), greaterThan(40), reason: 'Schild $x');
      }
    });

    // Minispiele 2, Karte 7/7: Was passt nicht?. Jede Aufnahme nennt ihren
    // Zeitpunkt und prüft per Pixel-Probe, dass das Element im Bild liegt.
    Future<_Rig> passtStart(
      WidgetTester tester,
      WasPasstNichtPuzzle p, {
      bool los = true,
    }) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.currentPuzzle = p;
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      if (los) {
        await dismissIntro(tester);
        await r.run(10);
      }
      return r;
    }

    Set<String> farbenVon(WpnBild b) => {
      for (final c in b.sprite.pal.values)
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
    };

    /// Jede Karte liegt im Bild und zeigt ihren Rand; jedes Bild liegt im
    /// Bild, in seiner Karte und hat Pixel seiner Farben (außer weggelegt:
    /// dort blass, nur im Rechteck der Karte geprüft).
    void probeWpnImBild(_Rig r, _Bild b, WasPasstNichtPuzzle p) {
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        final k = r.pixelRect(find.byKey(ValueKey('passt-karte-$i')));
        expect(b.liegtDrin(k), isTrue, reason: 'Karte $i im Bild');
        expect(b.zaehle(k, '#5b3b20'), greaterThan(0), reason: 'Karte $i Rand');
        final karte = p.aufgabe.karten[i];
        final weg = p.karte(i) == WpnKartenZustand.weggelegt;
        for (var j = 0; j < karte.anzahl; j++) {
          final bild = r.pixelRectVon(wpnBildBuehne(p, i, j));
          expect(b.liegtDrin(bild), isTrue, reason: 'Bild $i-$j im Bild');
          expect(
            k.inflate(0.5).contains(bild.topLeft) &&
                k.inflate(0.5).contains(bild.bottomRight),
            isTrue,
            reason: 'Bild $i-$j ganz in Karte $i',
          );
          if (!weg) {
            var n = 0;
            for (final c in farbenVon(karte.bild)) {
              n += b.zaehle(bild, c);
            }
            expect(n, greaterThan(0), reason: 'Bild $i-$j hat Pixel');
          }
        }
      }
    }

    /// Verkleinerung der Banderole mit der echten Schrift (Messwert).
    double banderole(WidgetTester tester) {
      double? k;
      void visit(RenderObject o) {
        if (o is RenderFittedBox) {
          final c = o.child;
          if (c != null &&
              c.hasSize &&
              _textOf(c) == 'Was passt nicht?') {
            k = min(
              o.size.width / c.size.width,
              o.size.height / c.size.height,
            );
          }
        }
        o.visitChildren(visit);
      }

      visit(tester.binding.renderViews.first);
      expect(k, isNotNull, reason: 'Banderole gefunden');
      return k!;
    }

    testWidgets('${d.name}: ms2-passtnicht-r0 (500 ms nach „Los!“, R0, 4 '
        'Karten)', (tester) async {
      final p = WasPasstNichtPuzzle.generate(0, Random(1));
      final r = await passtStart(tester, p);
      expect(p.aufgabe.karten.length, 4);
      final k = banderole(tester);
      // ignore: avoid_print
      print('MESSWERT ${d.name}: Banderole „Was passt nicht?“ mit der echten '
          'Schrift: Faktor ${k.toStringAsFixed(3)} (über 1 = passt ohne '
          'Verkleinerung)');
      expect(k, greaterThanOrEqualTo(0.75));
      await r.shot('ms2-passtnicht-r0', minScale: 0.75);
      final b = await r.rgba();
      probeWpnImBild(r, b, p);
      final fort = r.buehnenRect(54, 57, 19, 5);
      expect(b.liegtDrin(fort), isTrue);
      expect(b.zaehle(fort, '#2b1c12'), greaterThan(0),
          reason: 'Fortschritt: Rand des laufenden Quadrats');
    });

    testWidgets('${d.name}: ms2-passtnicht-r2 (500 ms nach „Los!“, R2, 5 '
        'Karten)', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await passtStart(tester, p);
      expect(p.aufgabe.karten.length, 5);
      await r.shot('ms2-passtnicht-r2', minScale: 0.75);
      final b = await r.rgba();
      probeWpnImBild(r, b, p);
      final letzte = r.pixelRect(find.byKey(const ValueKey('passt-karte-4')));
      final erste = r.pixelRect(find.byKey(const ValueKey('passt-karte-0')));
      expect(letzte.center.dx, closeTo(b.w / 2, 40),
          reason: 'die fünfte Karte liegt mittig');
      expect(letzte.top, greaterThan(erste.top));
    });

    testWidgets('${d.name}: ms2-passtnicht-r5 (R5, 6 Karten mit Ablenkung, '
        'Aufgabe 1, 500 ms nach „Los!“)', (tester) async {
      WasPasstNichtPuzzle? p;
      for (var seed = 0; seed < 200 && p == null; seed++) {
        final c = WasPasstNichtPuzzle.generate(5, Random(seed));
        if (c.aufgabe.ablenkung.isNotEmpty) p = c;
      }
      final r = await passtStart(tester, p!);
      expect(p.aufgabe.karten.length, 6);
      expect(p.aufgabe.ablenkung, isNotEmpty);
      await r.shot('ms2-passtnicht-r5', minScale: 0.75);
      final b = await r.rgba();
      probeWpnImBild(r, b, p);
      final unten = r.pixelRect(find.byKey(const ValueKey('passt-karte-5')));
      expect(b.liegtDrin(unten), isTrue);
      // Untere Kante der letzten Karte (y 208) über der Trennlinie (y 216).
      final trenn = r.buehnenRect(12, 216, 104, 1);
      expect(unten.bottom, lessThan(trenn.top));
    });

    testWidgets('${d.name}: ms2-passtnicht-anzahl (R2, Karte mit 3 Bildern im '
        'Dreieck, 500 ms nach „Los!“)', (tester) async {
      WasPasstNichtPuzzle? p;
      for (var seed = 0; seed < 500 && p == null; seed++) {
        final c = WasPasstNichtPuzzle.generate(2, Random(seed));
        if (c.aufgabe.ziel == WpnMerkmal.anzahl &&
            c.aufgabe.karten.any((k) => k.anzahl == 3)) {
          p = c;
        }
      }
      final r = await passtStart(tester, p!);
      final i = p.aufgabe.karten.indexWhere((k) => k.anzahl == 3);
      await r.shot('ms2-passtnicht-anzahl', minScale: 0.75);
      final b = await r.rgba();
      probeWpnImBild(r, b, p);
      final karte = r.pixelRect(find.byKey(ValueKey('passt-karte-$i')));
      final bilder = [
        for (var j = 0; j < 3; j++) r.pixelRectVon(wpnBildBuehne(p, i, j)),
      ];
      // Dreieck: eins oben mittig, zwei darunter nebeneinander.
      expect(bilder[0].bottom, lessThanOrEqualTo(bilder[1].top));
      expect(bilder[1].right, lessThanOrEqualTo(bilder[2].left));
      expect(bilder[1].top, bilder[2].top);
      for (final x in bilder) {
        expect(karte.contains(x.topLeft) && karte.contains(x.bottomRight), isTrue);
      }
    });

    testWidgets('${d.name}: ms2-passtnicht-richtig (R2, richtige Karte, '
        '576 ms nach dem Tipp: Goldrahmen und Häkchen)', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await passtStart(tester, p);
      final i = p.aufgabe.zielIndex;
      await tapKey(tester, 'passt-karte-$i');
      await r.run(36); // 576 ms nach dem Tipp (Nicken vorbei, < 800 ms)
      expect(p.aufgabeGeloest, isTrue);
      expect(p.aufgabeNr, 0);
      await r.shot('ms2-passtnicht-richtig', minScale: 0.75);
      final b = await r.rgba();
      probeWpnImBild(r, b, p);
      final k = r.pixelRect(find.byKey(ValueKey('passt-karte-$i')));
      final sc = r.game.pixelScale.value * 3; // Bildpixel je Bühnenpixel
      final rahmen = k.inflate(2 * sc);
      expect(b.liegtDrin(rahmen), isTrue);
      // Goldrahmen 2 px außen: Streifen oben, unten, links, rechts fast ganz
      // gold.
      for (final streifen in [
        Rect.fromLTRB(k.left - 2 * sc, k.top - 2 * sc, k.right + 2 * sc, k.top),
        Rect.fromLTRB(k.left - 2 * sc, k.bottom, k.right + 2 * sc, k.bottom + 2 * sc),
        Rect.fromLTRB(k.left - 2 * sc, k.top, k.left, k.bottom),
        Rect.fromLTRB(k.right, k.top, k.right + 2 * sc, k.bottom),
      ]) {
        expect(
          b.zaehle(streifen, '#ffd25e'),
          greaterThan(streifen.width * streifen.height * 0.9),
          reason: 'Goldrahmen-Streifen $streifen',
        );
      }
      // Häkchen-Ecke oben rechts: Tinte-Quadrat 9 × 8 mit goldenem Häkchen.
      final haken = Rect.fromLTWH(k.right - 9 * sc, k.top, 9 * sc, 8 * sc);
      expect(b.zaehle(haken, '#2b1c12'), greaterThan(haken.width * haken.height * 0.4),
          reason: 'Häkchen-Feld');
      expect(b.zaehle(haken, '#ffd25e'), greaterThan(0), reason: 'Häkchen');
      for (var j = 0; j < p.aufgabe.karten.length; j++) {
        if (j == i) continue;
        final o = r.pixelRect(find.byKey(ValueKey('passt-karte-$j')));
        final zone = o.inflate(2 * r.game.pixelScale.value * 3);
        expect(b.zaehle(zone.deflate(zone.width * 0.1), '#ffd25e'), 0,
            reason: 'nur die richtige Karte ist gold (Karte $j)');
      }
    });

    testWidgets('${d.name}: ms2-passtnicht-erklaerung (300 ms nach dem '
        'Öffnen, Ball unten)', (tester) async {
      final p = WasPasstNichtPuzzle.generate(0, Random(5));
      final r = await passtStart(tester, p, los: false);
      await r.run(10);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      await r.shot('ms2-passtnicht-erklaerung', minScale: 0.75);
      final b = await r.rgba();
      for (final x in const [22.0, 44.0, 66.0]) {
        final sheep = r.buehnenRect(x, 68, 16, 10);
        expect(b.liegtDrin(sheep), isTrue);
        expect(b.zaehle(sheep, '#ffffff'), greaterThan(10),
            reason: 'Schaf bei x ${x.toInt()}');
      }
      final ball = r.buehnenRect(92, 68, 10, 10);
      expect(b.liegtDrin(ball), isTrue);
      expect(b.zaehle(ball, '#ef6a5f'), greaterThan(20), reason: 'Ball');
    });

    // Code-Knacker mit 10 Versuchen (R4: 4 Steine, 6 Farben) und Auflösung.
    testWidgets('${d.name}: Code-Knacker Historie und Auflösung', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      final c = createPuzzle(MinigameType.codeKnacker, 4, Random(1))
          as CodePuzzle;
      g.session.started = true;
      g.currentPuzzle = c;
      g.overlays.add(Overlays.puzzle);
      await r.run(20);
      await dismissIntro(tester);
      await r.run(10);
      await r.shot('minigame-code-leer');
      for (var i = 0; i < c.maxRows; i++) {
        var versuch = [for (var j = 0; j < c.length; j++) (i + j) % c.colors];
        if (versuch.join() == c.code.join()) versuch = versuch.reversed.toList();
        if (versuch.join() == c.code.join()) versuch[0] = (versuch[0] + 1) % c.colors;
        for (final k in versuch) {
          await tapKey(tester, 'code-$k');
        }
        await r.run(5);
        if (i == 5) await r.shot('minigame-code-historie-7');
      }
      expect(c.failed, isTrue);
      await r.run(30);
      await r.shot('minigame-code-aufloesung');
      // Auflösung: Level-Uhr und Nebel stehen (Spec 8.8.2).
      final nebelVorher = g.session.fog.elapsed;
      await r.run(120);
      expect(g.session.fog.elapsed, nebelVorher);
      expect(find.byKey(const ValueKey('code-neu')), findsOneWidget);
    });

    testWidgets('${d.name}: Karten „eingeholt“ und „geschafft“', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      g.overlays.add(Overlays.caught);
      await r.run(20);
      expect(find.text('Hihi!'), findsOneWidget);
      await r.shot('karte-eingeholt');
      g.overlays.remove(Overlays.caught);
      g.overlays.add(Overlays.won);
      await r.run(20);
      expect(find.text('Guten Morgen!'), findsOneWidget);
      await r.shot('karte-geschafft');
    });

    testWidgets('${d.name}: Hilfe-Knopf mit 2/1/0 Punkten, Erstattungs-Hinweis', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      await r.pumpApp(const DreamfallApp(seed: 3, setup: _kid));
      await r.run(30);
      final g = r.game;
      for (final vorrat in [2, 1, 0]) {
        g.hilfen = vorrat;
        g.overlays.remove(Overlays.puzzle);
        g.currentPuzzle = createPuzzle(MinigameType.sudoku, 1, Random(1));
        g.overlays.add(Overlays.puzzle);
        await r.run(20);
        await dismissIntro(tester);
        await r.run(10);
        expect(
          find.text(vorrat == 0 ? 'Keine Hilfe mehr' : 'Hilfe'),
          findsOneWidget,
        );
        await r.shot('hilfe-knopf-$vorrat');
      }
      g.overlays.remove(Overlays.puzzle);
      g.currentPuzzle = null;
      g.hilfeErstattet = true;
      g.overlays.add(Overlays.won);
      await r.run(20);
      expect(find.textContaining('+1 Hilfe zurück!'), findsOneWidget);
      await r.shot('karte-geschafft-hilfe-zurueck');
    });

    for (final (name, alter, max, vorraete) in [
      ('Jano', 5, 4, [(4, 'hilfe-knopf-4von4'), (1, 'hilfe-knopf-1von4')]),
      ('Mira', 7, 2, [(2, 'hilfe-knopf-2von2')]),
    ]) {
      testWidgets('${d.name}: Hilfe-Knopf D16, $name (Alter $alter), max $max', (
        tester,
      ) async {
        final r = _Rig(tester, d)..setUpView();
        final repo = rig.repoMit([
          rig.testProfil(name: name, alter: alter, hilfen: max),
        ]);
        await r.pumpApp(DreamfallApp(seed: 3, repository: repo));
        await r.tapText(name);
        await r.tapText('Weiter träumen');
        await r.run(25);
        final g = r.game;
        expect(g.hilfenMax, max);
        for (final (vorrat, tag) in vorraete) {
          g.hilfen = vorrat;
          g.overlays.remove(Overlays.puzzle);
          g.currentPuzzle = createPuzzle(MinigameType.sudoku, 1, Random(1));
          g.overlays.add(Overlays.puzzle);
          await r.run(20);
          await dismissIntro(tester);
          await r.run(10);
          await r.shot(tag);
        }
      });
    }

    testWidgets('${d.name}: Levelende (Ende-Auswahl, Zwischensequenz)', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      // Grummel trägt in allen 7 Slots ein Item: jede Wahl ersetzt eins.
      final voll = [for (final sl in ItemSlot.values) itemsImSlot(sl).first];
      final repo = rig.repoMit([
        rig.testProfil(
          name: 'Mira',
          naechstesLevel: 2,
          items: ItemBestand(
            items: [for (final i in voll) i.id],
            getragen: {for (final i in voll) i.slot: i.id},
          ),
        ),
      ]);
      await r.pumpApp(DreamfallApp(seed: 3, repository: repo));
      await r.tapText('Mira');
      await r.tapText('Weiter träumen');
      await r.run(25);
      final g = r.game;
      g.mutSterneLevel = 2;
      g.session.status = LevelStatus.won;
      await r.run(20);
      expect(find.text('Ein Geschenk!'), findsOneWidget);
      await r.shot('ende-auswahl');

      await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
      await r.run(18);
      await r.shot('ende-flug');
      await tester.pump(const Duration(milliseconds: 750));
      await r.run(2);
      await r.shot('ende-landung');
      await tester.pump(const Duration(milliseconds: 1500));
      await r.run(10);
      await r.shot('ende-animation');
      await rig.tapKey(tester, 'ende-weiter', nach: 25);
      expect(find.text('Ein Lächeln!'), findsOneWidget);
      await r.shot('zwischensequenz');
      await tester.tap(find.byType(ZwischensequenzScreen));
      await r.run(10);
      await r.shot('zwischensequenz-2');
    });

    testWidgets('${d.name}: Grummel trägt Items, Item-Tafeln', (tester) async {
      final r = _Rig(tester, d)..setUpView();

      Future<void> szene(
        String name,
        void Function(Px g, int w, int h, double t) malen,
      ) async {
        await r.pumpApp(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Material(
              color: const Color(0xFF000000),
              child: Buehne(
                kinder: true,
                builder: (c, m) => [
                  m.at(
                    0,
                    0,
                    buehneB,
                    buehneH,
                    SzenenBild(s: m.s, w: buehneB, h: buehneH, malen: malen),
                  ),
                ],
              ),
            ),
          ),
        );
        await r.shot(name);
      }

      void boden(Px g, int cx, int y, int breite) {
        g.rect(cx - breite ~/ 2, y, breite, 3, hex('#eef3fc'));
        g.rect(cx - breite ~/ 2 + 3, y + 3, breite - 6, 2, hex('#dbe4f4'));
      }

      // Je Stufe: groß (r 24, alle 7 Slots), mittel (r 13) und klein (r 6).
      void grummelSzene(Px g, int stufe, Map<ItemSlot, String> items) {
        boden(g, 64, 142, 90);
        drawGrummelStufe(g, 64, 110, 24, stufe, 1.0, items: items);
        boden(g, 36, 232, 44);
        drawGrummelStufe(g, 36, 222, 13, stufe, 1.0, items: items);
        boden(g, 96, 232, 30);
        drawGrummelStufe(g, 96, 226, 6, stufe, 1.0, items: items);
      }

      const satzA = {
        ItemSlot.kopf: 'krone',
        ItemSlot.gesicht: 'sonnenbrille',
        ItemSlot.hals: 'schal',
        ItemSlot.koerper: 'sternenpulli',
        ItemSlot.hand: 'luftballon',
        ItemSlot.fuesse: 'gummistiefel',
        ItemSlot.daneben: 'kuscheltier',
      };
      const satzB = {
        ItemSlot.kopf: 'partyhut',
        ItemSlot.gesicht: 'clownsnase',
        ItemSlot.hals: 'medaille',
        ItemSlot.koerper: 'rucksack',
        ItemSlot.hand: 'zauberstab',
        ItemSlot.fuesse: 'hausschuhe',
        ItemSlot.daneben: 'seifenblasen',
      };
      const satzC = {
        ItemSlot.kopf: 'eimer',
        ItemSlot.gesicht: 'taucherbrille',
        ItemSlot.hals: 'glocke',
        ItemSlot.koerper: 'feenfluegel',
        ItemSlot.hand: 'eis',
        ItemSlot.fuesse: 'flossen',
        ItemSlot.daneben: 'kakaotasse',
      };
      const satzD = {
        ItemSlot.kopf: 'kochmuetze',
        ItemSlot.gesicht: 'schnuller',
        ItemSlot.hals: 'fliege',
        ItemSlot.koerper: 'schwimmring',
        ItemSlot.hand: 'gummiente',
        ItemSlot.fuesse: 'rollschuhe',
        ItemSlot.daneben: 'drachen',
      };
      await szene('items-grummel-s0', (g, w, h, t) => grummelSzene(g, 0, satzA));
      await szene('items-grummel-s4', (g, w, h, t) => grummelSzene(g, 4, satzB));
      await szene('items-grummel-s8', (g, w, h, t) => grummelSzene(g, 8, satzC));
      await szene('items-grummel-s2', (g, w, h, t) => grummelSzene(g, 2, satzD));
      await szene(
        'items-grummel-s6',
        (g, w, h, t) => grummelSzene(g, 6, satzA),
      );

      // Tafel 1: alle 29 Master (Kachel-/Tragegröße), 4 × 8 Zellen.
      final alle = [...itemPool, nachtlicht];
      await szene('items-tafel', (g, w, h, t) {
        for (var i = 0; i < alle.length; i++) {
          final x = 2 + (i % 4) * 31, y = 4 + (i ~/ 4) * 32;
          g.rect(x, y, 30, 30, hex('#b07a48'));
          g.rect(x + 1, y + 1, 28, 28, hex('#efdcb1'));
          final b = spritesVon(alle[i]).gross;
          g.image(b.image, x + (30 - b.width) ~/ 2, y + (30 - b.height) ~/ 2);
        }
      });

      // Tafel 2: mittlere Variante (oben) und 3 × 3-Symbol (unten).
      final mit = [
        for (final i in alle)
          if (spritesVon(i).mittel != null) i,
      ];
      await szene('items-tafel-klein', (g, w, h, t) {
        for (var i = 0; i < mit.length; i++) {
          final x = 2 + (i % 4) * 31, y = 4 + (i ~/ 4) * 32;
          g.rect(x, y, 30, 30, hex('#b07a48'));
          g.rect(x + 1, y + 1, 28, 28, hex('#efdcb1'));
          final b = spritesVon(mit[i]).mittel!;
          g.image(b.image, x + (30 - b.width) ~/ 2, y + 3);
          final k = spritesVon(mit[i]).klein;
          if (k != null) g.image(k.image, x + 13, y + 22);
        }
      });
    });

    testWidgets('${d.name}: Items überall (Schatzkästchen, A2, Level, Zwischensequenz)', (
      tester,
    ) async {
      final r = _Rig(tester, d)..setUpView();
      Future<void> tapKey(String k) async {
        await tester.tap(find.byKey(ValueKey(k)), warnIfMissed: false);
        await r.run(10);
      }

      // Schatzkästchen leer.
      await r.pumpApp(
        DreamfallApp(
          seed: 3,
          repository: rig.repoMit([rig.testProfil(name: 'Mira')]),
        ),
      );
      await r.tapText('Mira');
      await tapKey('mutbuch');
      await r.shot('mutbuch-leer');
      await tapKey('mutbuch-schatz');
      await r.run(10);
      await r.shot('schatz-leer');

      // Schatzkästchen mit 12 Items, 5 getragen; Mut-Buch-Kasten; A2.
      final zwoelf = ItemBestand(
        items: [
          'krone', 'partyhut', 'sonnenbrille', 'clownsnase', 'schal', 'fliege',
          'rucksack', 'zauberstab', 'eis', 'gummistiefel', 'kuscheltier',
          'drachen',
        ],
        getragen: {
          ItemSlot.kopf: 'krone',
          ItemSlot.gesicht: 'sonnenbrille',
          ItemSlot.hals: 'schal',
          ItemSlot.hand: 'zauberstab',
          ItemSlot.daneben: 'kuscheltier',
        },
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await r.pumpApp(
        DreamfallApp(
          seed: 3,
          repository: rig.repoMit([
            rig
                .testProfil(name: 'Mira', naechstesLevel: 4, items: zwoelf)
                .copyWith(neuesGezeigt: false),
          ]),
        ),
      );
      await r.tapText('Mira');
      await r.run(20);
      await r.shot('a2-items-neu');
      await tester.pump(const Duration(seconds: 6));
      await r.shot('a2-items');
      await tapKey('mutbuch');
      await r.shot('mutbuch-kasten');
      await tapKey('mutbuch-schatz');
      await tester.pump(const Duration(seconds: 2));
      await r.shot('schatz-12');
      await tester.tap(
        find.byKey(const ValueKey('schatz-zelle-eis')),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(seconds: 2));
      await r.shot('schatz-12-eis-an');

      // Level-Szene mit Grummel und Items.
      await tapKey('schatz-weiter');
      await r.run(40);
      await r.shot('level-grummel-items');

      // Zwischensequenz mit Items (Level 2 → „Ein Lächeln!“).
      await tester.pumpWidget(const SizedBox.shrink());
      await r.pumpApp(
        DreamfallApp(
          seed: 3,
          repository: rig.repoMit([
            rig.testProfil(name: 'Mira', naechstesLevel: 2, items: zwoelf),
          ]),
        ),
      );
      await r.tapText('Mira');
      await r.tapText('Weiter träumen');
      await r.run(25);
      r.game.mutSterneLevel = 3;
      r.game.session.status = LevelStatus.won;
      await r.run(20);
      await tapKey('ende-karte-0');
      await tester.pump(const Duration(milliseconds: 2600));
      await r.run(5);
      await tapKey('ende-weiter');
      await r.run(20);
      await r.shot('zwischensequenz-items');
    });

    // „Nochmal träumen“: Kästchen bleibt, nichts getragen.
    testWidgets('${d.name}: Schatzkästchen mit allen 29 Items', (tester) async {
      final r = _Rig(tester, d)..setUpView();
      final alle = ItemBestand(
        items: [for (final i in itemPool) i.id, nachtlichtId],
        getragen: const {},
      );
      await r.pumpApp(
        DreamfallApp(
          seed: 3,
          repository: rig.repoMit([
            rig
                .testProfil(name: 'Mira', naechstesLevel: 3, items: alle)
                .copyWith(reisen: 1, hoechsteGrummelStufe: 8),
          ]),
        ),
      );
      await r.tapText('Mira');
      await tester.tap(find.byKey(const ValueKey('mutbuch')), warnIfMissed: false);
      await r.run(10);
      await tester.tap(
        find.byKey(const ValueKey('mutbuch-schatz')),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(seconds: 2));
      await r.shot('schatz-29');
      await tester.drag(
        find.byKey(const ValueKey('schatz-raster')),
        const Offset(0, -150),
      );
      await r.run(30);
      await r.shot('schatz-29-gescrollt');
    });

    testWidgets('${d.name}: Finale und Abspann', (tester) async {
      final r = _Rig(tester, d)..setUpView();
      final repo = rig.repoMit([
        rig
            .testProfil(
              name: 'Mira',
              naechstesLevel: 16,
              items: ItemBestand(
                items: ['krone', 'sonnenbrille', 'schal', 'rucksack', 'eis'],
                getragen: {
                  ItemSlot.kopf: 'krone',
                  ItemSlot.gesicht: 'sonnenbrille',
                  ItemSlot.hals: 'schal',
                  ItemSlot.koerper: 'rucksack',
                  ItemSlot.hand: 'eis',
                },
              ),
            )
            .copyWith(grummelStufe: 7, hoechsteGrummelStufe: 7),
      ]);
      await r.pumpApp(DreamfallApp(seed: 3, repository: repo));
      await r.tapText('Mira');
      await r.tapText('Weiter träumen');
      await r.run(25);
      final g = r.game;
      g.mutSterneLevel = 4;
      g.session.status = LevelStatus.won;
      await r.run(20);
      await r.shot('finale-1');
      await tester.tap(find.byType(FinaleScreen));
      await r.run(10);
      await tester.tap(find.byType(FinaleScreen));
      await r.run(10);
      await r.shot('finale-nachtlicht');
      await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
      await r.run(15);
      await r.shot('finale-traumwaechter');
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(FinaleScreen));
        await r.run(8);
      }
      expect(find.text('Guten Morgen!'), findsNothing);
      await r.run(10);
      await r.shot('abspann-1');
      // B4: Jedes Bild bleibt mindestens 3 s stehen (192 Frames à 16 ms).
      for (var i = 0; i < 3; i++) {
        await r.run(200);
        await tester.tap(find.byType(AbspannScreen));
        await r.run(8);
      }
      await r.shot('abspann-grummels-weg');
      for (var i = 0; i < 2; i++) {
        await r.run(200);
        await tester.tap(find.byType(AbspannScreen));
        await r.run(8);
      }
      await r.run(200);
      await r.shot('abspann-schluss');
    });
  }

  testWidgets('Alle Minigame-Erklärungen und Titel passen aufs Pergament', (
    tester,
  ) async {
    final r = _Rig(tester, _devices.first)..setUpView();
    // B8: alle 8 Typen × 3 Stufen (24 Varianten), nicht nur 10 Stichproben.
    final variants = [
      for (final t in topfMinigames)
        for (final stufe in [0, 1, 2]) (t, stufe),
    ];
    for (final (type, stufe) in variants) {
      await r.pumpApp(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF6AB06F),
            body: minigameViewFor(
              createPuzzle(type, stufe, Random(2)),
              scale: 2,
              onSolved: () {},
              onFailed: () {},
            ),
          ),
        ),
      );
      expect(
        _zuKleineSollgroessen(tester),
        isEmpty,
        reason: '${type.label} Stufe $stufe (Erklärung)',
      );
      await dismissIntro(tester);
      await r.run(5);
      expect(
        _zuKleineSollgroessen(tester),
        isEmpty,
        reason: '${type.label} Stufe $stufe (Spiel)',
      );
      expect(
        _geschrumpfteTexte(tester),
        isEmpty,
        reason: '${type.label} Stufe $stufe: Text zu stark geschrumpft',
      );
    }
  });

  testWidgets('Prüfung selbst: Sollgröße 0,6 fällt auf (R3-04)', (
    tester,
  ) async {
    final r = _Rig(tester, _devices.first)..setUpView();
    await r.pumpApp(
      MaterialApp(
        home: Scaffold(
          body: Buehne(
            kinder: true,
            builder: (context, m) => [
              m.at(
                8,
                40,
                112,
                20,
                buehnenText('zu klein', m.s, size: 0.6, dunkel: true),
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      _zuKleineSollgroessen(tester),
      isNotEmpty,
      reason: 'R3-04: die Sollgröße selbst muss absolut geprüft werden',
    );
    expect(
      _geschrumpfteTexte(tester),
      isEmpty,
      reason: 'der alte Test hat den Text durchgelassen — er schrumpft nicht',
    );
  });

  testWidgets('Grummel-Stufen 0 bis 8 sind unterscheidbar', (tester) async {
    final r = _Rig(tester, _devices.first)..setUpView();
    await r.pumpApp(
      MaterialApp(
        home: Scaffold(
          body: Buehne(
            kinder: true,
            builder: (context, m) {
              final s = m.s;
              const gross = [0, 1, 8];
              return [
                m.at(8, 24, 112, 15, Banderole(s: s, text: 'Grummel-Stufen')),
                m.at(
                  6,
                  48,
                  116,
                  74,
                  PixelKarte(
                    s: s,
                    w: 116,
                    h: 74,
                    child: Stack(
                      children: [
                        for (var i = 0; i < gross.length; i++)
                          Positioned(
                            left: (6.0 + i * 36) * s,
                            top: 4 * s,
                            width: 32 * s,
                            height: 58 * s,
                            child: GrummelBild(
                              s: s,
                              b: 32,
                              h: 58,
                              radius: 13,
                              stufe: gross[i],
                            ),
                          ),
                        for (var i = 0; i < gross.length; i++)
                          Positioned(
                            left: (2.0 + i * 36) * s,
                            top: 62 * s,
                            width: 40 * s,
                            height: 9 * s,
                            child: buehnenText(
                              'Stufe ${gross[i]}',
                              s,
                              size: 0.8,
                              dunkel: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                m.at(
                  6,
                  128,
                  116,
                  44,
                  PixelKarte(
                    s: s,
                    w: 116,
                    h: 44,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 6 * s,
                          top: 4 * s,
                          width: 104 * s,
                          height: 9 * s,
                          child: buehnenText(
                            'Mini 0 bis 8',
                            s,
                            size: 0.8,
                            dunkel: true,
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                        for (var st = 0; st < 9; st++)
                          Positioned(
                            left: (5.0 + st * 12) * s,
                            top: 16 * s,
                            width: 12 * s,
                            height: 12 * s,
                            child: MiniGrummel(s: s, stufe: st, skala: 1.2),
                          ),
                        for (var st = 0; st < 9; st++)
                          Positioned(
                            left: (5.0 + st * 12) * s,
                            top: 30 * s,
                            width: 12 * s,
                            height: 9 * s,
                            child: buehnenText(
                              '$st',
                              s,
                              size: 0.8,
                              dunkel: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ];
            },
          ),
        ),
      ),
    );
    expect(find.text('Stufe 0'), findsOneWidget);
    await r.shot('grummel-stufen');
  });
}
