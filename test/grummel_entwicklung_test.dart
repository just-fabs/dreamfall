import 'dart:math';

import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature B, reine Logik: Größenstufen (4.1), Entwicklung (4.2),
/// Levelende (4.3), Item-Wahl (8.5), Veränderungen (4.5), Finale/Abspann
/// (4.7–4.9) und die zugehörigen Profil-Felder (3.11).
void main() {
  final jetzt = DateTime.utc(2026, 11, 9, 8);

  Profil profil() => Profil(
    slot: 1,
    angelegtAm: DateTime.utc(2026, 11, 8, 20),
    name: 'Mira',
    albtraumName: 'Grummel',
    alter: 6,
  );

  group('4.1 Größenstufen im Level', () {
    test('Stufe je Level: 1–2 → 0, 15–16 → 7', () {
      expect(
        [for (var l = 1; l <= 16; l++) stufeFuerLevel(l)],
        [
          0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, //
        ],
      );
    });

    test('gespeicherte Stufe deckelt den Level-Wert', () {
      expect(levelStufe(15, 3), 3);
      expect(levelStufe(15, 8), 7);
      expect(levelStufe(1, 8), 0);
      expect(levelStufe(3, 0), 0);
    });

    test('Startgröße s(e) = 100 % − 5 % × e', () {
      expect(startGroesse(0), 1.0);
      expect(startGroesse(7), closeTo(0.65, 1e-9));
    });

    test('Schrumpfen je Rätsel: 70 %, 45 %, am Ausgang 30 %', () {
      expect(groesseImLevel(0, 0), closeTo(1.00, 1e-9));
      expect(groesseImLevel(0, 1), closeTo(0.70, 1e-9));
      expect(groesseImLevel(0, 2), closeTo(0.45, 1e-9));
      expect(groesseImLevel(0, 5), closeTo(0.45, 1e-9), reason: 'gedeckelt');
      expect(groesseAmAusgang(0), closeTo(0.30, 1e-9));
      expect(groesseImLevel(7, 2), closeTo(0.65 * 0.45, 1e-9));
      expect(groesseAmAusgang(7), closeTo(0.65 * 0.30, 1e-9));
    });

    test('Sprite-Radius nie unter 6 Bühnen-Pixel', () {
      expect(spriteRadius(1.0), grummelReferenzRadius);
      expect(spriteRadius(0.45), 6);
      expect(spriteRadius(0.195), 6);
      expect(spriteRadius(0.0), grummelMinRadius);
    });

    test('Stufe, die nach dem Level gespeichert wird', () {
      expect(stufeNachLevel(1), 0);
      expect(stufeNachLevel(2), 1);
      expect(stufeNachLevel(13), 6);
      expect(stufeNachLevel(14), 7);
      expect(stufeNachLevel(15), 7);
      expect(stufeNachLevel(16), traumwaechterStufe);
    });

    test('Schrumpf-Dauer 600 ms', () {
      expect(schrumpfDauerSekunden, 0.6);
    });
  });

  group('8.5 Item wählen (Station)', () {
    // Pool, Auswahl, Migration: test/items_test.dart.
    test('Level 16: keine Wahl, Item ist „nachtlicht“', () {
      final e = LevelEnde.starte(
        level: 16,
        sterne: 4,
        angebot: const [],
        letztesLevel: true,
      );
      expect(e.station, EndeStation.finale);
      expect(e.angebot, isEmpty);
      expect(e.waehlen('krone'), isFalse);
      expect(e.itemId, nachtlichtId);
    });
  });

  group('4.5 Zwischensequenzen', () {
    test('8 Veränderungen in Reihenfolge, nach den geraden Leveln', () {
      expect(alleVeraenderungen, hasLength(8));
      expect(
        [for (final v in alleVeraenderungen) v.nummer],
        [1, 2, 3, 4, 5, 6, 7, 8],
      );
      expect(
        [for (final v in veraenderungen) v.nachLevel],
        [
          2, 4, 6, 8, 10, 12, 14, //
        ],
      );
      expect(
        [for (final v in alleVeraenderungen) v.stufe],
        [1, 2, 3, 4, 5, 6, 7, 8],
      );
      expect(traumwaechterVeraenderung.nachLevel, 16);
      expect(finaleBanderole, 'Traumwächter!');
    });

    test('Banderole ≤ 14 Zeichen, Texte wörtlich aus der Spec', () {
      for (final v in alleVeraenderungen) {
        expect(v.banderole.length, lessThanOrEqualTo(14), reason: v.banderole);
        expect(v.texte, isNotEmpty);
        for (final z in v.zeilen) {
          expect(z, isNotEmpty);
          expect(z.split('\n').length, lessThanOrEqualTo(4));
        }
      }
      // UX-Spec (Vault) 8.3.4/8.9: Stufe 0 hat keine Zähne mehr, `grummel_1a`
      // erzählt vom weichen Schmollmund.
      expect(veraenderungNachLevel(2)!.zeilen.first, contains('Schmollmund'));
      expect(veraenderungNachLevel(2)!.zeilen.first, isNot(contains('Zähnchen')));
      expect(veraenderungNachLevel(10)!.banderole, 'Hand in Hand');
    });

    test('Veränderung 4 (Mitte-Beat) hat 3 Bilder, die anderen 2', () {
      expect(veraenderungNachLevel(8)!.bilder, 3);
      for (final v in veraenderungen) {
        if (v.nummer != 4) expect(v.bilder, 2, reason: 'Nr. ${v.nummer}');
      }
    });

    test('keine Zwischensequenz nach ungeraden Leveln', () {
      for (final l in [1, 3, 5, 7, 9, 11, 13, 15, 16]) {
        expect(veraenderungNachLevel(l), isNull, reason: 'Level $l');
      }
    });
  });

  group('4.3 Levelende-Ablauf', () {
    LevelEnde starte(int level, {bool letztes = false}) => LevelEnde.starte(
      level: level,
      sterne: 2,
      angebot: letztes ? const [] : zieheItems(Random(level)),
      letztesLevel: letztes,
    );

    test('Level 1: Wahl (speichert) → Animation → Geschafft, genau einmal', () {
      final e = starte(1);
      expect(e.station, EndeStation.itemWahl);
      expect(e.angebot, hasLength(3));
      expect(e.speichernFaellig, isFalse);

      final id = e.angebot.first.id;
      expect(e.waehlen(id), isTrue);
      expect(e.station, EndeStation.itemAnimation);
      expect(e.waehlen(e.angebot.last.id), isFalse, reason: 'Tipps ignoriert');

      // R4-01: Die Wahl löst das Speichern aus, nicht erst die Animation.
      expect(e.speichernFaellig, isTrue, reason: 'fällig ab der Wahl');
      expect(e.itemId, id);
      e.speichernFaellig = false; // der Aufrufer hat gespeichert
      expect(e.animationVorbei(), EndeStation.geschafft);
      expect(e.speichernFaellig, isFalse, reason: 'kein zweites Speichern');
    });

    test('Level 2: nach der Animation die Zwischensequenz, dann Geschafft', () {
      final e = starte(2);
      e.waehlen(e.angebot.first.id);
      expect(e.animationVorbei(), EndeStation.veraenderung);
      expect(e.veraenderung!.nummer, 1);
      expect(e.bilder, 2);
      expect(e.bildText, isNotEmpty);
      expect(e.banderole, 'Ein Lächeln!');
      expect(e.weiter(), EndeStation.veraenderung);
      expect(e.weiter(), EndeStation.geschafft);
    });

    test('Level 3: keine Zwischensequenz', () {
      final e = starte(3);
      e.waehlen(e.angebot.first.id);
      expect(e.animationVorbei(), EndeStation.geschafft);
      expect(e.veraenderung, isNull);
    });

    test('Level 16: Finale (6 Bilder) → Abspann (6) → fertig', () {
      final e = starte(16, letztes: true);
      expect(e.station, EndeStation.finale);
      expect(e.bilder, 6);
      expect(e.brauchtNachtlicht, isFalse);
      expect(e.banderole, isEmpty);

      e.weiter();
      e.weiter();
      expect(e.brauchtNachtlicht, isTrue, reason: 'Bild 3: Nachtlicht');
      expect(e.speichernFaellig, isFalse);
      e.weiter();
      expect(e.banderole, 'Traumwächter!');
      expect(
        e.speichernFaellig,
        isTrue,
        reason: 'Bild 3 getippt: Nachtlicht geschenkt, Level 16 speichern',
      );
      e.speichernFaellig = false;
      e.weiter();
      e.weiter();
      expect(e.weiter(), EndeStation.abspann);
      expect(
        e.speichernFaellig,
        isFalse,
        reason: 'nur einmal speichern (Bild 3), nicht noch einmal am Ende',
      );
      expect(e.itemId, nachtlichtId);
      expect(e.bilder, 6);

      for (var i = 0; i < 5; i++) {
        e.weiter();
      }
      expect(e.station, EndeStation.abspann);
      expect(e.banderole, 'Ende', reason: 'Schlusskarte');
      e.beenden();
      expect(e.fertig, isTrue);
    });
  });

  group('3.11/4.9 Speichern', () {
    test('Level-Ende: Item, Sterne-Maximum, nächste Stufe', () {
      final p = profil().mitLevelEnde(
        level: 2,
        sterne: 3,
        itemId: 'eis',
        jetzt: jetzt,
      );
      expect(p.geschafft[1], isTrue);
      expect(p.sterneLevel[1], 3);
      expect(p.itemLevel[1], 'eis');
      expect(p.items, ['eis']);
      expect(p.getragen, {ItemSlot.hand: 'eis'});
      expect(p.naechstesLevel, 3);
      expect(p.grummelStufe, 1, reason: 'Level 3–4 = Stufe 1');
      expect(p.hoechsteGrummelStufe, 1);
      expect(p.zuletztGespieltAm, jetzt);

      final wieder = p.mitLevelEnde(
        level: 2,
        sterne: 1,
        itemId: 'krone',
        jetzt: jetzt,
      );
      expect(wieder.sterneLevel[1], 3, reason: 'Maximum, nie abziehen');
      expect(
        wieder.itemLevel[1],
        'eis',
        reason: 'nur beim ersten Schaffen gibt es ein Geschenk (4.6)',
      );
      expect(wieder.items, ['eis']);
      expect(wieder.grummelStufe, 1);
    });

    test('Level 16 speichert Stufe 8 und Nachtlicht', () {
      final p = profil()
          .copyWith(grummelStufe: 7, hoechsteGrummelStufe: 7)
          .mitLevelEnde(
            level: 16,
            sterne: 4,
            itemId: nachtlichtId,
            jetzt: jetzt,
          );
      expect(p.itemLevel[15], nachtlichtId);
      expect(p.getragen[ItemSlot.hand], nachtlichtId);
      expect(p.grummelStufe, 8);
      expect(p.naechstesLevel, 16);
    });

    test('Abspann: abspannGesehen, reisen + 1, Stufe 8', () {
      final p = profil().mitAbspannFertig(jetzt: jetzt);
      expect(p.abspannGesehen, isTrue);
      expect(p.reisen, 1);
      expect(p.grummelStufe, 8);
      expect(p.hoechsteGrummelStufe, 8);
      expect(p.reiseFertig, isTrue);
    });

    test('Nochmal träumen: Level 1, Stufe 0, Sterne und Kästchen bleiben', () {
      final vorher = profil()
          .mitLevelEnde(level: 1, sterne: 4, itemId: 'eis', jetzt: jetzt)
          .mitLevelEnde(level: 2, sterne: 3, itemId: 'krone', jetzt: jetzt)
          .mitAbspannFertig(jetzt: jetzt);
      final neu = vorher.nochmalTraeumen(jetzt: jetzt);
      expect(neu.naechstesLevel, 1);
      expect(neu.grummelStufe, 0);
      expect(neu.reiseFertig, isFalse);
      expect(neu.sterneLevel, vorher.sterneLevel);
      expect(neu.mutSterne, 7);
      expect(neu.geschafft, vorher.geschafft);
      expect(neu.items, ['eis', 'krone'], reason: 'Kästchen bleibt');
      expect(neu.getragen, isEmpty, reason: 'Grummel startet nackt');
      expect(neu.itemLevel, everyElement(isNull));
      expect(neu.endeLevel, vorher.endeLevel);
      expect(neu.abspannGesehen, isTrue);
      expect(neu.reisen, 1);
      expect(neu.hoechsteGrummelStufe, 8, reason: 'Mut-Buch behält Wächter');
    });
  });
}
