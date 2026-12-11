import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/pixel/ende_bilder.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/schatzkaestchen.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Strang C, Teil 2b: Grummel zeigt seine Items überall, Schatzkästchen im
/// Mut-Buch, Wölkchen `items_neu`, Nachtlicht im Finale (ux-spec 8.5, 8.9,
/// 8.10).

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Zwölf Items, fünf davon getragen (Kopf, Gesicht, Hals, Hand, Daneben).
ItemBestand _zwoelf() {
  final ids = [
    'krone',
    'partyhut',
    'sonnenbrille',
    'clownsnase',
    'schal',
    'fliege',
    'rucksack',
    'zauberstab',
    'eis',
    'gummistiefel',
    'kuscheltier',
    'drachen',
  ];
  return ItemBestand(
    items: ids,
    getragen: {
      ItemSlot.kopf: 'krone',
      ItemSlot.gesicht: 'sonnenbrille',
      ItemSlot.hals: 'schal',
      ItemSlot.hand: 'zauberstab',
      ItemSlot.daneben: 'kuscheltier',
    },
  );
}

/// Alle 28 Items und das Nachtlicht (zweite Reise).
ItemBestand _alle() => ItemBestand(
  items: [for (final i in itemPool) i.id, nachtlichtId],
  getragen: const {},
);

Future<InMemoryProfilRepository> _start(
  WidgetTester tester,
  Profil profil, {
  Size? groesse,
  double dpr = 3,
}) async {
  if (groesse == null) {
    setView(tester);
  } else {
    tester.view.physicalSize = groesse;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
  }
  final repo = repoMit([profil]);
  await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
  await frames(tester, 20);
  await tapText(tester, profil.name);
  return repo;
}

/// A2 → Mut-Buch → Schatzkästchen.
Future<void> _oeffneSchatz(WidgetTester tester) async {
  await tapKey(tester, 'mutbuch');
  await tapKey(tester, 'mutbuch-schatz');
  expect(find.text('Schatzkästchen'), findsOneWidget);
}

/// Pixel des Grummel-Bildes im Schatzkästchen.
Future<Uint8List> _grummelPixel(WidgetTester tester) async {
  final boundary =
      tester.renderObject(find.byKey(const ValueKey('schatz-grummel-bild')))
          as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final img = await boundary.toImage();
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

/// Die Anzieh-Bewegung (1 s) abwarten: Der Ticker zählt erst ab dem ersten
/// Bild, deshalb zwei Schritte.
Future<void> _ruhe(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(seconds: 2));
}

bool _gleich(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<Uint8List> _rendern(
  WidgetTester tester,
  void Function(Px g) male, {
  int b = 128,
  int h = 150,
}) async {
  final bytes = await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final g = Px(ui.Canvas(rec));
    g.rect(0, 0, b, h, hex('#a0a0a0'));
    male(g);
    g.flush();
    final img = await rec.endRecording().toImage(b, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    Sprache.einstellungen(const Einstellungen());
  });

  tearDown(() {
    animationenAusOverride = null;
    Sfx.einstellungen(const Einstellungen());
    Sprache.out = StilleStimme();
    Sprache.einstellungen(const Einstellungen());
  });

  group('Schatzkästchen: Zellen', () {
    test('16 Zellen, Nachtlicht-Silhouette an Platz 16, solange es fehlt', () {
      final z = schatzZellen(['krone', 'eis']);
      expect(z, hasLength(16));
      expect(z[0].item?.id, 'krone');
      expect(z[1].item?.id, 'eis');
      expect(z[2].art, SchatzZellenArt.leer);
      expect(z[15].art, SchatzZellenArt.silhouette);
      expect(
        z.where((e) => e.art == SchatzZellenArt.silhouette),
        hasLength(1),
      );
    });

    test('mit Nachtlicht: keine Silhouette; ab 17 Items 29 Zellen', () {
      final voll = schatzZellen([for (final i in itemPool) i.id, nachtlichtId]);
      expect(voll, hasLength(29));
      expect(voll.every((e) => e.art == SchatzZellenArt.item), isTrue);
      final fertig = schatzZellen([
        for (final i in itemPool.take(15)) i.id,
        nachtlichtId,
      ]);
      expect(fertig, hasLength(16));
      expect(fertig.last.item?.id, nachtlichtId);
    });

    test('„Nochmal träumen“: Kästchen bleibt, getragen leer (8.5.6)', () {
      final p = testProfil(name: 'Mira', items: _zwoelf());
      final n = p.nochmalTraeumen(jetzt: DateTime.utc(2026, 11, 11));
      expect(n.items, p.items);
      expect(n.getragen, isEmpty);
      expect(n.itemLevel.every((e) => e == null), isTrue);
      expect(schatzZellen(n.items).where((e) => e.item != null), hasLength(12));
    });
  });

  group('Schatzkästchen: Bildschirm', () {
    testWidgets('leer: spricht schatz_leer, 15 + 1 leere Zellen', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira'));
      await _oeffneSchatz(tester);
      stimme.gesagt.clear();
      await tester.pump(const Duration(milliseconds: 700));
      expect(stimme.gesagt, [VoiceLine.schatzLeer]);
      expect(find.text('0 von 16'), findsOneWidget);
      expect(find.byKey(const ValueKey('schatz-leer-text')), findsOneWidget);
      expect(find.byKey(const ValueKey('schatz-zelle-leer')), findsNWidgets(15));
      expect(find.byKey(const ValueKey('schatz-silhouette')), findsOneWidget);
      // Grummel ohne Items ist antippbar, die Zellen sind es nicht.
      expect(find.byKey(const ValueKey('schatz-grummel')), findsOneWidget);
    });

    testWidgets('schatz_titel einmal je Besuch; Vorlese-Knopf liest ihn', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await tapKey(tester, 'mutbuch');
      await tapKey(tester, 'mutbuch-schatz');
      stimme.gesagt.clear();
      await tester.pump(const Duration(milliseconds: 700));
      expect(stimme.gesagt, [VoiceLine.schatzTitel]);
      expect(find.text('12 von 16'), findsOneWidget);
      // Ein Tipp auf ein Item spricht nichts neu (kein Dialog).
      await tester.tap(find.byKey(const ValueKey('schatz-zelle-partyhut')));
      await frames(tester, 10);
      expect(stimme.gesagt, [VoiceLine.schatzTitel]);
    });

    testWidgets('Tipp zieht an, Tipp zieht aus, zweites Item im Slot ersetzt', (
      tester,
    ) async {
      final repo = await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await _oeffneSchatz(tester);
      await _ruhe(tester);

      Profil gespeichert() => gespeicherteProfile(repo).single;
      expect(gespeichert().getragen[ItemSlot.kopf], 'krone');
      final mitKrone = await _grummelPixel(tester);

      // Ausziehen: Profil gespeichert, Grummel-Bild ändert sich.
      await tester.tap(find.byKey(const ValueKey('schatz-zelle-krone')));
      await _ruhe(tester);
      expect(gespeichert().getragen.containsKey(ItemSlot.kopf), isFalse);
      expect(gespeichert().items, _zwoelf().items, reason: 'nichts geht verloren');
      final ohne = await _grummelPixel(tester);
      expect(_gleich(mitKrone, ohne), isFalse);

      // Zurück anziehen: wieder dasselbe Bild.
      await tester.tap(find.byKey(const ValueKey('schatz-zelle-krone')));
      await _ruhe(tester);
      expect(gespeichert().getragen[ItemSlot.kopf], 'krone');
      expect(_gleich(await _grummelPixel(tester), mitKrone), isTrue);

      // Zweites Kopf-Item ersetzt das erste, die Krone bleibt im Kästchen.
      await tester.tap(find.byKey(const ValueKey('schatz-zelle-partyhut')));
      await _ruhe(tester);
      expect(gespeichert().getragen[ItemSlot.kopf], 'partyhut');
      expect(gespeichert().items, contains('krone'));
      expect(_gleich(await _grummelPixel(tester), mitKrone), isFalse);
      expect(audio.played, containsAll([Sound.pling, Sound.tap]));
    });

    testWidgets('Grummel antippen macht einen Laut aus dem Stufenpool (8.6)', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await _oeffneSchatz(tester);
      audio.played.clear();
      await tester.tap(find.byKey(const ValueKey('schatz-grummel')));
      await tester.pump(const Duration(seconds: 1));
      final erlaubt = grummelPool(0).map((e) => e.sound).toSet();
      expect(audio.played.where(erlaubt.contains), hasLength(1));
    });

    testWidgets('Zurück führt ins Mut-Buch, Weiter träumen ins Level', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await _oeffneSchatz(tester);
      await tapKey(tester, 'schatz-zurueck');
      expect(find.text('Mut-Buch'), findsWidgets);
      expect(find.byKey(const ValueKey('mutbuch-schatz')), findsOneWidget);
      await tapKey(tester, 'mutbuch-schatz');
      await tapKey(tester, 'schatz-weiter', nach: 30);
      expect(find.byType(GameWidget<DreamfallGame>), findsOneWidget);
    });

    testWidgets('Mut-Buch-Kasten zeigt Truhe mit Zähler', (tester) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await tapKey(tester, 'mutbuch');
      expect(find.byKey(const ValueKey('kasten-truhe')), findsOneWidget);
      expect(find.text('12/16'), findsOneWidget);
    });

    for (final (s, groesse) in [(2, const Size(300, 540)), (3, const Size(400, 800))]) {
      testWidgets('12 Items: Trefferflächen ≥ 48 dp, keine Überlappung bei '
          's = $s', (tester) async {
        await _start(
          tester,
          testProfil(name: 'Mira', items: _zwoelf()),
          groesse: groesse,
          dpr: 1,
        );
        await _oeffneSchatz(tester);
        final zellen = [
          for (final i in _zwoelf().items)
            find.ancestor(
              of: find.byKey(ValueKey('schatz-zelle-$i')),
              matching: find.byType(FokusKnopf),
            ),
        ];
        final rects = <Rect>[];
        for (final f in zellen) {
          expect(f, findsOneWidget);
          final r = tester.getRect(f);
          expect(r.width, greaterThanOrEqualTo(48), reason: 's = $s');
          expect(r.height, greaterThanOrEqualTo(48), reason: 's = $s');
          rects.add(r);
        }
        for (var a = 0; a < rects.length; a++) {
          for (var b = a + 1; b < rects.length; b++) {
            expect(
              rects[a].overlaps(rects[b]),
              isFalse,
              reason: 'Zellen $a und $b überlappen bei s = $s',
            );
          }
        }
        // Grummel-Fläche und Knöpfe ebenfalls ≥ 48 dp.
        for (final k in ['schatz-zurueck', 'schatz-weiter']) {
          final r = tester.getRect(find.byKey(ValueKey(k)));
          expect(r.shortestSide, greaterThanOrEqualTo(48), reason: k);
        }
      });
    }

    testWidgets('29 Items: scrollen, letzte Zelle tippbar (zweite Reise)', (
      tester,
    ) async {
      // Zweite Reise läuft (Abspann gesehen, aber nicht „fertig“): Stufe 2.
      final p = testProfil(name: 'Mira', items: _alle(), reisen: 1)
          .copyWith(
            abspannGesehen: false,
            grummelStufe: 2,
            hoechsteGrummelStufe: 8,
            naechstesLevel: 4,
          );
      final repo = await _start(tester, p);
      await _oeffneSchatz(tester);
      expect(find.text('29 von 29'), findsOneWidget);
      final letzte = find.byKey(const ValueKey('schatz-zelle-nachtlicht'));
      await tester.drag(
        find.byKey(const ValueKey('schatz-raster')),
        const Offset(0, -900),
      );
      await frames(tester, 20);
      await tester.tap(letzte);
      await frames(tester, 10);
      expect(
        gespeicherteProfile(repo).single.getragen[ItemSlot.hand],
        nachtlichtId,
      );
    });

    testWidgets('ohne Animationen: Tipp wirkt sofort, kein Fehler', (
      tester,
    ) async {
      animationenAusOverride = true;
      final repo = await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await _oeffneSchatz(tester);
      await tester.tap(find.byKey(const ValueKey('schatz-zelle-eis')));
      await frames(tester, 3);
      expect(gespeicherteProfile(repo).single.getragen[ItemSlot.hand], 'eis');
      expect(tester.takeException(), isNull);
    });
  });

  group('A2: Wölkchen items_neu', () {
    Profil migriert({ItemBestand? items}) =>
        testProfil(name: 'Mira', items: items ?? _zwoelf())
            .copyWith(neuesGezeigt: false);

    testWidgets('einmalig: Wölkchen, Sprache, danach neuesGezeigt', (
      tester,
    ) async {
      final repo = await _start(tester, migriert());
      expect(find.byKey(const ValueKey('items-neu-woelkchen')), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(stimme.gesagt, contains(VoiceLine.itemsNeu));
      expect(gespeicherteProfile(repo).single.neuesGezeigt, isTrue);

      // Wölkchen verschwindet nach 5 s.
      await tester.pump(itemsNeuDauer + const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('items-neu-woelkchen')), findsNothing);

      // Zweiter Besuch: kein Wölkchen mehr.
      await tapKey(tester, 'hub-zurueck');
      await tapText(tester, 'Mira');
      expect(find.byKey(const ValueKey('items-neu-woelkchen')), findsNothing);
    });

    for (final (name, groesse, dpr) in [
      ('3 × (1080 × 2340)', const Size(1080, 2340), 3.0),
      ('2 × (720 × 1280)', const Size(720, 1280), 2.0),
    ]) {
      testWidgets('B24: Wölkchen verdeckt weder Kind noch Begleiter noch '
          'Grummel — $name', (tester) async {
        await _start(tester, migriert(), groesse: groesse, dpr: dpr);
        final wolke = tester.getRect(
          find.byKey(const ValueKey('items-neu-woelkchen')),
        );
        for (final key in ['hub-kind', 'hub-begleiter', 'hub-grummel']) {
          final figur = tester.getRect(find.byKey(ValueKey(key)));
          expect(wolke.overlaps(figur), isFalse, reason: '$key: $figur / $wolke');
        }
        final karte = tester.getRect(find.byKey(const ValueKey('hub-weiter')));
        expect(wolke.bottom, lessThanOrEqualTo(karte.top),
            reason: 'bleibt über Level-Karte und Weiter-Knopf');
        // Text steht vollständig im Wölkchen (kein Überlauf).
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('nie bei 0 Items (Flag wird still gesetzt)', (tester) async {
      final repo = await _start(tester, migriert(items: ItemBestand()));
      expect(find.byKey(const ValueKey('items-neu-woelkchen')), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(stimme.gesagt, isNot(contains(VoiceLine.itemsNeu)));
      expect(gespeicherteProfile(repo).single.neuesGezeigt, isTrue);
    });

    testWidgets('neues Profil (neuesGezeigt true): kein Wölkchen', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      expect(find.byKey(const ValueKey('items-neu-woelkchen')), findsNothing);
    });

    testWidgets('A2: Grummel trägt Kopf, Gesicht und Hand (8.5.7)', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      final bild = tester.widget<GrummelBild>(
        find.byKey(const ValueKey('hub-grummel')),
      );
      expect(bild.items.keys.toSet(), {
        ItemSlot.kopf,
        ItemSlot.gesicht,
        ItemSlot.hand,
      });
    });
  });

  group('Grummel mit Items an allen Orten', () {
    testWidgets('Level: Der Nebel-Grummel bekommt die getragenen Items', (
      tester,
    ) async {
      await _start(tester, testProfil(name: 'Mira', items: _zwoelf()));
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final fog = _game(tester).world.children.whereType<FogComponent>().single;
      expect(fog.items, _zwoelf().getragen);
    });

    testWidgets('Zwischensequenz, Finale und Abspann: Pixel mit ≠ ohne Items', (
      tester,
    ) async {
      const items = {
        ItemSlot.kopf: 'krone',
        ItemSlot.gesicht: 'sonnenbrille',
        ItemSlot.hals: 'schal',
      };
      for (final v in [veraenderungen.first, traumwaechterVeraenderung]) {
        for (var bild = 0; bild < v.bilder; bild++) {
          final mit = await _rendern(
            tester,
            (g) => zeichneVeraenderungBild(g, 128, 124, v, bild, 1, items: items),
          );
          final ohne = await _rendern(
            tester,
            (g) => zeichneVeraenderungBild(g, 128, 124, v, bild, 1),
          );
          expect(_gleich(mit, ohne), isFalse, reason: 'Veränderung ${v.nummer}/$bild');
        }
      }
      for (var bild = 0; bild < 6; bild++) {
        final mit = await _rendern(
          tester,
          (g) => zeichneFinaleBild(g, 128, 132, bild, 1, items: items),
        );
        final ohne = await _rendern(
          tester,
          (g) => zeichneFinaleBild(g, 128, 132, bild, 1),
        );
        // Bild 5 (Nebelwölkchen) bis 6 zeigen Grummel ebenfalls mit Items.
        expect(_gleich(mit, ohne), isFalse, reason: 'Finale Bild ${bild + 1}');
      }
    });

    testWidgets('Abspann Bild 4: Reihe der Kästchen-Items', (tester) async {
      final mit = await _rendern(
        tester,
        (g) => zeichneAbspannBild(g, 128, 150, 3, 1, kasten: ['krone', 'eis']),
      );
      final ohne = await _rendern(
        tester,
        (g) => zeichneAbspannBild(g, 128, 150, 3, 1),
      );
      expect(_gleich(mit, ohne), isFalse);
    });
  });

  group('Finale: Nachtlicht', () {
    testWidgets('genau einmal; ersetzt das Hand-Item, das bleibt im Kästchen', (
      tester,
    ) async {
      final p = testProfil(
        name: 'Mira',
        naechstesLevel: 16,
        items: ItemBestand(
          items: ['krone', 'eis'],
          getragen: {ItemSlot.kopf: 'krone', ItemSlot.hand: 'eis'},
        ),
      ).copyWith(
        grummelStufe: 7,
        hoechsteGrummelStufe: 7,
        geschafft: [for (var i = 0; i < 16; i++) i < 15],
      );
      final repo = await _start(tester, p);
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _game(tester);
      g.mutSterneLevel = 3;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);

      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
      // Vor dem Tipp ist noch nichts gespeichert.
      expect(gespeicherteProfile(repo).single.items, isNot(contains(nachtlichtId)));
      await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
      await frames(tester, 8);

      // Speicherzeitpunkt Bild 3 (8.10): sofort, nicht erst am Ende.
      var q = gespeicherteProfile(repo).single;
      expect(q.items.where((i) => i == nachtlichtId), hasLength(1));
      expect(q.getragen[ItemSlot.hand], nachtlichtId);
      expect(q.itemLevel[15], nachtlichtId);
      expect(q.items, containsAll(['krone', 'eis']), reason: 'eis bleibt');
      expect(q.getragen[ItemSlot.kopf], 'krone');
      expect(g.getragen[ItemSlot.hand], nachtlichtId);
      expect(g.nachtlichtErsetzt?.id, 'eis');

      // Bild 4: finale_4, danach `item_ersetzt`.
      await tester.pump(const Duration(seconds: 1));
      expect(stimme.gesagt, contains(VoiceLine.itemErsetzt));

      // Bis zum Abspann: weiterhin genau ein Nachtlicht.
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(FinaleScreen));
        await frames(tester, 8);
      }
      await frames(tester, 15);
      expect(find.byType(AbspannScreen), findsOneWidget);
      q = gespeicherteProfile(repo).single;
      expect(q.items.where((i) => i == nachtlichtId), hasLength(1));
      expect(g.kasten.where((i) => i == nachtlichtId), hasLength(1));
      expect(q.geschafft[15], isTrue);
      expect(q.grummelStufe, 8);
    });
  });

  group('Aufräumen (8.9.3)', () {
    test('entfallene ende_*/elabel_*-IDs bleiben, werden aber nie gespielt', () {
      final entfallen = [
        for (final id in voiceLineText.keys)
          if (id.startsWith('ende_') || id.startsWith('elabel_')) id,
      ];
      // `ende_titel`, 10 × `ende_*`, 10 × `elabel_*` = 21 IDs (8.9.3).
      expect(entfallen, hasLength(21));
      for (final id in entfallen) {
        expect(File('assets/voice/$id.mp3').existsSync(), isTrue, reason: id);
      }
      // Nirgends im Code (außer der Tabelle) kommt eine dieser IDs oder
      // ihre Konstante vor.
      final konstanten = RegExp(r'VoiceLine\.(ende|elabel)[A-Z]\w*');
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('audio/voice_lines.dart')) continue;
        final text = f.readAsStringSync();
        for (final id in entfallen) {
          expect(text.contains("'$id'"), isFalse, reason: '${f.path}: $id');
        }
        expect(konstanten.hasMatch(text), isFalse, reason: f.path);
      }
    });

    test('zeichneEndeSzene und gutes_ende sind weg', () {
      final bilder = File('lib/pixel/ende_bilder.dart').readAsStringSync();
      expect(bilder.contains('zeichneEndeSzene'), isFalse);
      expect(File('lib/core/gutes_ende.dart').existsSync(), isFalse);
    });
  });
}
