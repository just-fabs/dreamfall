import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:flutter_test/flutter_test.dart';

/// Strang C, Teil 1 (reine Logik): Item-Pool (UX-Spec (Vault) 8.5.2),
/// Auswahl (8.5.3), Schatzkästchen (8.5.5/8.5.6) und Migration
/// Schema 1 → 2 (8.10).
void main() {
  final jetzt = DateTime.utc(2026, 11, 11, 8);

  Profil profil({
    int slot = 1,
    List<bool>? geschafft,
    bool abspann = false,
    int reisen = 0,
    int stufe = 2,
    int naechstesLevel = 5,
  }) => Profil(
    slot: slot,
    angelegtAm: DateTime.utc(2026, 11, 8, 20),
    name: 'Mira',
    albtraumName: 'Grummel',
    alter: 7,
    geschafft: geschafft,
    sterneLevel: [
      for (var i = 0; i < anzahlLevel; i++)
        (geschafft?[i] ?? false) ? (i % 4) + 1 : 0,
    ],
    naechstesLevel: naechstesLevel,
    grummelStufe: stufe,
    hoechsteGrummelStufe: stufe > 3 ? stufe : 3,
    reisen: reisen,
    abspannGesehen: abspann,
    endeLevel: [for (var i = 0; i < anzahlLevel; i++) i < 3 ? 'ende_kakao' : null],
  );

  /// Ein Profil, wie es Version 1.1.0 geschrieben hat (Schema 1).
  Map<String, Object?> altesProfil(Profil p) => p.toJson()
    ..remove('items')
    ..remove('itemLevel')
    ..remove('getragen')
    ..remove('neuesGezeigt');

  String dokument(int version, List<Map<String, Object?>> profile) =>
      jsonEncode({'schemaVersion': version, 'profile': profile});

  List<bool> geschafftBis(int n) => [for (var i = 0; i < anzahlLevel; i++) i < n];

  group('8.5.2 Item-Pool', () {
    test('28 Items, 4 je Slot, IDs und Namen eindeutig', () {
      expect(itemPool, hasLength(28));
      expect(itemPool.map((i) => i.id).toSet(), hasLength(28));
      expect(itemPool.map((i) => i.name).toSet(), hasLength(28));
      for (final s in ItemSlot.values) {
        expect(itemsImSlot(s), hasLength(4), reason: s.name);
      }
      expect(ItemSlot.values, hasLength(7));
    });

    test('Anzeige: höchstens 2 Zeilen, je Zeile höchstens 8 Zeichen', () {
      for (final i in itemPool) {
        expect(i.zeilen.length, lessThanOrEqualTo(2), reason: i.id);
        for (final z in i.zeilen) {
          expect(z.length, lessThanOrEqualTo(8), reason: '${i.id}: $z');
        }
        if (i.zeilen.isEmpty) {
          expect(i.name.length, lessThanOrEqualTo(10), reason: i.id);
        }
      }
    });

    test('jede Sprech-ID hat Text und Datei, ebenso die Slot-Reaktionen', () {
      String datei(String id) => 'assets/voice/${voiceFileAlias[id] ?? id}.mp3';
      final ids = [
        for (final i in itemPool) i.sprechId!,
        for (final s in ItemSlot.values) s.sprechId,
        VoiceLine.itemTitel,
        VoiceLine.itemErsetzt,
        VoiceLine.schatzTitel,
        VoiceLine.schatzLeer,
        VoiceLine.itemsNeu,
      ];
      for (final id in ids) {
        expect(voiceLineText.containsKey(id), isTrue, reason: 'Text $id');
        final f = File(datei(id));
        expect(f.existsSync() && f.lengthSync() > 0, isTrue, reason: id);
      }
      // Der Ilabel-Text ist genau der Name des Items.
      for (final i in itemPool) {
        expect(voiceLineText[i.sprechId], i.name, reason: i.id);
      }
    });

    test('Zipfelmütze ist Story-Look und nicht im Pool (D9)', () {
      expect(itemMitId('zipfelmuetze'), isNull);
      expect(itemPool.map((i) => i.id), isNot(contains('nachtlicht')));
    });

    test('Nachtlicht: gültiges Item im Slot hand, aber nicht im Pool', () {
      expect(itemMitId(nachtlichtId), same(nachtlicht));
      expect(nachtlicht.slot, ItemSlot.hand);
      expect(nachtlicht.sprechId, isNull);
    });

    test('itemMitId: bekannt und unbekannt', () {
      expect(itemMitId('eis')?.slot, ItemSlot.hand);
      expect(itemMitId('gibt_es_nicht'), isNull);
      expect(itemMitId(null), isNull);
      expect(itemMitId(7), isNull);
    });

    test('Slot-Namen für JSON und Sprache', () {
      expect(ItemSlot.ausName('koerper'), ItemSlot.koerper);
      expect(ItemSlot.ausName('x'), isNull);
      expect(ItemSlot.fuesse.sprechId, 'item_fuesse');
    });
  });

  group('8.5.3 Auswahl', () {
    test('16 Level × 60 Seeds: immer 3 verschiedene Items aus 3 Slots, '
        'nie getragen, nie die des vorigen Levels', () {
      for (var seed = 0; seed < 60; seed++) {
        final rng = Random(seed);
        var bestand = ItemBestand();
        var vorige = <String>{};
        for (var level = 1; level <= anzahlLevel; level++) {
          if (!bestand.geschenkFaellig(level)) {
            // Level 16: keine Auswahl, das Finale schenkt das Nachtlicht.
            expect(level, anzahlLevel);
            final e = LevelEnde.starte(
              level: level,
              sterne: 3,
              angebot: const [],
              letztesLevel: true,
            );
            expect(e.angebot, isEmpty);
            expect(e.station, EndeStation.finale);
            continue;
          }
          final drei = zieheItems(
            rng,
            besitz: bestand.items.toSet(),
            getragen: bestand.getragen,
            ausschluss: vorige,
          );
          final ctx = 'Seed $seed, Level $level';
          expect(drei, hasLength(3), reason: ctx);
          expect(drei.map((i) => i.id).toSet(), hasLength(3), reason: ctx);
          expect(drei.map((i) => i.slot).toSet(), hasLength(3), reason: ctx);
          for (final i in drei) {
            expect(bestand.traegtItem(i.id), isFalse, reason: '$ctx: ${i.id}');
            expect(vorige, isNot(contains(i.id)), reason: '$ctx: ${i.id}');
          }
          vorige = {for (final i in drei) i.id};
          bestand = bestand.mitGeschenk(level, drei[seed % 3].id);
        }
        // Nach 15 Leveln: höchstens 15 Pool-Items, nichts doppelt.
        expect(bestand.items.toSet(), hasLength(bestand.items.length));
        expect(bestand.items.length, lessThanOrEqualTo(15));
      }
    });

    test('Zufall ist deterministisch: gleicher Seed, gleiche Auswahl', () {
      final a = zieheItems(Random(42));
      final b = zieheItems(Random(42));
      expect(a.map((i) => i.id), b.map((i) => i.id));
      final c = zieheItems(Random(43));
      final anders = [
        for (var s = 0; s < 20; s++)
          zieheItems(Random(s)).map((i) => i.id).join(','),
      ];
      expect(anders.toSet().length, greaterThan(5), reason: 'nicht konstant');
      expect(c, hasLength(3));
    });

    test('Ausschluss gilt, solange der Pool reicht', () {
      final vorige = {'krone', 'eis', 'schal'};
      for (var seed = 0; seed < 200; seed++) {
        final drei = zieheItems(Random(seed), ausschluss: vorige);
        expect(drei.map((i) => i.id).toSet().intersection(vorige), isEmpty);
      }
    });

    test('Gewicht: leerer Slot ×3 gegenüber belegtem Slot', () {
      var kopf = 0;
      var gesicht = 0;
      for (var seed = 0; seed < 3000; seed++) {
        for (final i in zieheItems(
          Random(seed),
          getragen: {ItemSlot.kopf: 'krone'},
        )) {
          if (i.slot == ItemSlot.kopf) kopf++;
          if (i.slot == ItemSlot.gesicht) gesicht++;
        }
      }
      expect(kopf, lessThan(gesicht * 0.6), reason: '$kopf vs $gesicht');
      expect(kopf, greaterThan(0), reason: 'belegt heißt nicht ausgeschlossen');
    });

    test('Gewicht: Item schon im Kästchen ×0,33, aber nicht ausgeschlossen', () {
      final besessen = {'sonnenbrille', 'clownsnase', 'taucherbrille'};
      var gesicht = 0;
      var hals = 0;
      for (var seed = 0; seed < 3000; seed++) {
        for (final i in zieheItems(Random(seed), besitz: besessen)) {
          if (i.slot == ItemSlot.gesicht) gesicht++;
          if (i.slot == ItemSlot.hals) hals++;
        }
      }
      expect(gesicht, lessThan(hals * 0.8), reason: '$gesicht vs $hals');
      expect(gesicht, greaterThan(0));
    });

    test('Fallback: Pool knapp → trotzdem 3 verschiedene Items', () {
      final alle = {for (final i in itemPool) i.id};
      // Alles ausgeschlossen.
      final a = zieheItems(Random(1), ausschluss: alle);
      expect(a.map((i) => i.id).toSet(), hasLength(3));

      // Nur ein Slot ohne Ausschluss (4 Kopf-Items): erst die Slot-Vielfalt
      // lockert den Ausschluss, es bleiben 3 Items aus 3 Slots.
      final nurKopf = {
        for (final i in itemPool)
          if (i.slot != ItemSlot.kopf) i.id,
      };
      final b = zieheItems(Random(2), ausschluss: nurKopf);
      expect(b.map((i) => i.id).toSet(), hasLength(3));
      expect(b.first.slot, ItemSlot.kopf, reason: 'Ausschluss gilt zuerst');
      expect(b.map((i) => i.slot).toSet(), hasLength(3));

      // Alles getragen und alles ausgeschlossen: immer noch 3.
      final c = zieheItems(
        Random(3),
        ausschluss: alle,
        getragen: {
          for (final s in ItemSlot.values) s: itemsImSlot(s).first.id,
        },
      );
      expect(c.map((i) => i.id).toSet(), hasLength(3));
    });
  });

  group('8.5.1/8.5.5 Slots, Anziehen, Ausziehen', () {
    test('Geschenk: ins Kästchen, im Slot getragen, itemLevel gesetzt', () {
      final b = ItemBestand().mitGeschenk(1, 'krone');
      expect(b.items, ['krone']);
      expect(b.getragen, {ItemSlot.kopf: 'krone'});
      expect(b.itemLevel[0], 'krone');
      expect(b.geschenkFaellig(1), isFalse);
      expect(b.geschenkFaellig(2), isTrue);
    });

    test('neues Item im selben Slot ersetzt, das alte bleibt im Kästchen', () {
      final eins = ItemBestand().mitGeschenk(1, 'krone');
      expect(eins.ersetzt(itemMitId('partyhut')!)?.id, 'krone');
      final zwei = eins.mitGeschenk(2, 'partyhut');
      expect(zwei.getragen, {ItemSlot.kopf: 'partyhut'});
      expect(zwei.items, ['krone', 'partyhut'], reason: 'nichts geht verloren');
    });

    test('ein Item je Slot, sieben Slots gleichzeitig', () {
      var b = ItemBestand();
      var level = 1;
      for (final s in ItemSlot.values) {
        b = b.mitGeschenk(level++, itemsImSlot(s).first.id);
      }
      expect(b.getragen, hasLength(7));
      for (final s in ItemSlot.values) {
        expect(itemMitId(b.getragen[s])?.slot, s);
      }
    });

    test('Tippen im Kästchen: anziehen, ausziehen, im Slot ersetzen', () {
      var b = ItemBestand()
          .mitGeschenk(1, 'krone')
          .mitGeschenk(2, 'partyhut'); // Partyhut getragen, Krone im Kästchen
      b = b.umgeschaltet('krone');
      expect(b.getragen[ItemSlot.kopf], 'krone', reason: 'ersetzt Partyhut');
      expect(b.items, ['krone', 'partyhut']);
      b = b.umgeschaltet('krone');
      expect(b.getragen, isEmpty, reason: 'zweites Tippen zieht aus');
      expect(b.items, ['krone', 'partyhut'], reason: 'Item bleibt im Kästchen');
      b = b.angezogen('partyhut');
      expect(b.getragen[ItemSlot.kopf], 'partyhut');
      b = b.ausgezogen(ItemSlot.kopf);
      expect(b.getragen, isEmpty);
      expect(b.ausgezogen(ItemSlot.hand), same(b), reason: 'nichts zu tun');
    });

    test('nicht besessene oder unbekannte Items ändern nichts', () {
      final b = ItemBestand().mitGeschenk(1, 'krone');
      expect(b.umgeschaltet('eis'), same(b));
      expect(b.angezogen('eis'), same(b));
      expect(b.umgeschaltet('gibt_es_nicht'), same(b));
    });

    test('Geschenk nur beim ersten Schaffen, Level 16 nur Nachtlicht', () {
      final b = ItemBestand().mitGeschenk(3, 'eis');
      expect(b.mitGeschenk(3, 'krone'), same(b), reason: '4.6 nur einmal');
      expect(ItemBestand().mitGeschenk(3, nachtlichtId).items, isEmpty);
      expect(ItemBestand().mitGeschenk(16, 'krone').items, isEmpty);
      expect(ItemBestand().mitGeschenk(0, 'krone').items, isEmpty);
      expect(ItemBestand().mitGeschenk(17, 'krone').items, isEmpty);
      final fertig = ItemBestand().mitGeschenk(16, nachtlichtId);
      expect(fertig.items, [nachtlichtId]);
      expect(fertig.getragen[ItemSlot.hand], nachtlichtId);
      expect(fertig.itemLevel[15], nachtlichtId);
    });

    test('Nachtlicht ersetzt das Hand-Item, das bleibt im Kästchen (4.7)', () {
      final b = ItemBestand()
          .mitGeschenk(1, 'eis')
          .mitGeschenk(16, nachtlichtId);
      expect(b.getragen[ItemSlot.hand], nachtlichtId);
      expect(b.items, ['eis', nachtlichtId]);
      expect(ItemBestand().mitGeschenk(1, 'eis').ersetzt(nachtlicht)?.id, 'eis');
    });

    test('Profil: Anziehen/Ausziehen speichert sofort (Verwaltung)', () async {
      final repo = InMemoryProfilRepository();
      final v = ProfilVerwaltung(repo, jetzt: () => jetzt);
      await v.laden();
      final p = await v.anlegen(
        setup: const PlayerSetup(name: 'Mira', albtraumName: 'Puschel'),
        alter: 7,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      await v.levelEnde(p!.slot, 1, 3, 'krone');
      await v.levelEnde(p.slot, 2, 3, 'partyhut');
      await v.itemUmschalten(p.slot, 'krone');
      var gespeichert = KeyValueProfilRepository.profileAusText(
        repo.store.daten[KeyValueProfilRepository.profileKey]!,
      ).single;
      expect(gespeichert.getragen[ItemSlot.kopf], 'krone');
      expect(gespeichert.items, ['krone', 'partyhut']);
      await v.itemUmschalten(p.slot, 'krone');
      gespeichert = KeyValueProfilRepository.profileAusText(
        repo.store.daten[KeyValueProfilRepository.profileKey]!,
      ).single;
      expect(gespeichert.getragen, isEmpty);
      expect(gespeichert.items, ['krone', 'partyhut']);
    });
  });

  group('8.5.6 Nochmal träumen', () {
    test('Kästchen bleibt, nichts getragen, Wahl je Level beginnt neu', () {
      final vorher = ItemBestand()
          .mitGeschenk(1, 'krone')
          .mitGeschenk(2, 'eis')
          .mitGeschenk(16, nachtlichtId);
      final neu = vorher.nochmalTraeumen();
      expect(neu.items, vorher.items);
      expect(neu.getragen, isEmpty);
      expect(neu.itemLevel, hasLength(16));
      expect(neu.itemLevel, everyElement(isNull));
      expect(neu.geschenkFaellig(1), isTrue);
    });

    test('Item, das schon im Kästchen liegt, wird wieder angezogen, '
        'keine Dopplung', () {
      final neu = ItemBestand().mitGeschenk(1, 'krone').nochmalTraeumen();
      final wieder = neu.mitGeschenk(1, 'krone');
      expect(wieder.items, ['krone']);
      expect(wieder.getragen[ItemSlot.kopf], 'krone');
      expect(wieder.itemLevel[0], 'krone');
    });

    test('Profil.nochmalTraeumen: Sterne, Level-Häkchen und Reisen bleiben', () {
      final p = profil(geschafft: geschafftBis(2))
          .mitLevelEnde(level: 1, sterne: 3, itemId: 'krone', jetzt: jetzt)
          .mitLevelEnde(level: 2, sterne: 2, itemId: 'eis', jetzt: jetzt)
          .mitAbspannFertig(jetzt: jetzt);
      final neu = p.nochmalTraeumen(jetzt: jetzt);
      expect(neu.items, p.items);
      expect(neu.getragen, isEmpty);
      expect(neu.itemLevel, everyElement(isNull));
      expect(neu.sterneLevel, p.sterneLevel);
      expect(neu.reisen, p.reisen);
      expect(neu.naechstesLevel, 1);
      expect(neu.grummelStufe, 0);
      // JSON-Roundtrip hält den Zustand.
      final q = Profil.fromJson(jsonDecode(jsonEncode(neu.toJson())));
      expect(q.items, neu.items);
      expect(q.getragen, isEmpty);
    });
  });

  group('LevelEnde: Item wählen, genau einmal speichern', () {
    test('Wahl → Speichern (sofort) → Animation → Geschafft; Itemid = Wahl', () {
      final e = LevelEnde.starte(
        level: 1,
        sterne: 2,
        angebot: zieheItems(Random(5)),
        letztesLevel: false,
      );
      expect(e.station, EndeStation.itemWahl);
      expect(e.angebot, hasLength(3));
      expect(e.speichernFaellig, isFalse);
      expect(e.waehlen('gibt_es_nicht'), isFalse);
      expect(e.station, EndeStation.itemWahl);
      final wahl = e.angebot[1];
      expect(e.waehlen(wahl.id), isTrue);
      expect(e.waehlen(e.angebot[0].id), isFalse, reason: 'Tipps ignoriert');
      expect(e.itemId, wahl.id);
      // R4-01: Gespeichert wird beim Tipp aufs Geschenk, nicht erst danach.
      expect(e.speichernFaellig, isTrue, reason: 'fällig ab der Wahl');
      e.speichernFaellig = false; // der Aufrufer hat gespeichert
      expect(e.animationVorbei(), EndeStation.geschafft);
      expect(
        e.speichernFaellig,
        isFalse,
        reason: 'nach der Animation kein zweites Speichern',
      );
    });

    test('Level ohne Geschenk (schon beschenkt): keine Wahl, einmal speichern',
        () {
      final e = LevelEnde.starte(
        level: 2,
        sterne: 2,
        angebot: zieheItems(Random(5)),
        letztesLevel: false,
        geschenk: false,
      );
      expect(e.station, EndeStation.veraenderung);
      expect(e.angebot, isEmpty);
      expect(e.itemId, isNull);
      expect(e.speichernFaellig, isTrue);
      final ohne = LevelEnde.starte(
        level: 3,
        sterne: 2,
        angebot: const [],
        letztesLevel: false,
        geschenk: false,
      );
      expect(ohne.station, EndeStation.geschafft);
      expect(ohne.speichernFaellig, isTrue);
    });

    test('Profil: Wiederholung ändert Kästchen und Getragenes nicht', () {
      final p = profil()
          .mitLevelEnde(level: 1, sterne: 1, itemId: 'krone', jetzt: jetzt);
      final wieder = p.mitLevelEnde(
        level: 1,
        sterne: 4,
        itemId: 'eis',
        jetzt: jetzt,
      );
      expect(wieder.items, ['krone']);
      expect(wieder.getragen, {ItemSlot.kopf: 'krone'});
      expect(wieder.sterneLevel[0], 4, reason: 'Sterne-Maximum zählt');
      final ohne = p.mitLevelEnde(level: 1, sterne: 1, jetzt: jetzt);
      expect(ohne.items, ['krone']);
    });
  });

  group('8.10 Datenmodell Schema 2', () {
    test('JSON-Roundtrip: items, itemLevel, getragen, neuesGezeigt', () {
      final p = profil().copyWith(
        itemBestand: ItemBestand()
            .mitGeschenk(1, 'krone')
            .mitGeschenk(2, 'eis')
            .mitGeschenk(3, 'partyhut'),
        neuesGezeigt: false,
      );
      final json = jsonDecode(jsonEncode(p.toJson())) as Map;
      expect(json['items'], ['krone', 'eis', 'partyhut']);
      expect(json['getragen'], {'hand': 'eis', 'kopf': 'partyhut'});
      expect((json['itemLevel'] as List).length, 16);
      expect(json['neuesGezeigt'], isFalse);
      final q = Profil.fromJson(json);
      expect(q.toJson(), p.toJson());
    });

    test('neues Profil: leer, neuesGezeigt true', () {
      final p = profil();
      expect(p.items, isEmpty);
      expect(p.getragen, isEmpty);
      expect(p.itemLevel, everyElement(isNull));
      expect(p.neuesGezeigt, isTrue);
      expect(p.itemAnzahl, 0);
    });

    test('Validierung Schema 2: Unbekanntes, Dopplungen, falscher Slot', () {
      final roh = profil().toJson()
        ..['items'] = ['krone', 'krone', 'gibt_es_nicht', 'eis', 7, null, 'schal']
        ..['itemLevel'] = ['krone', 'unbekannt', 5, null, 'eis']
        ..['getragen'] = {
          'kopf': 'krone',
          'hand': 'krone', // falscher Slot
          'hals': 'medaille', // nicht im Kästchen
          'daneben': 'unbekannt',
          'gesicht': 3,
          'weg': 'eis', // unbekannter Slot
        };
      final p = Profil.fromJson(roh);
      expect(p.items, ['krone', 'eis', 'schal']);
      expect(p.getragen, {ItemSlot.kopf: 'krone'});
      expect(p.itemLevel, hasLength(16));
      expect(p.itemLevel[0], 'krone');
      expect(p.itemLevel[1], isNull);
      expect(p.itemLevel[2], isNull);
      expect(p.itemLevel[4], 'eis');
    });

    test('Validierung Schema 2: Felder falschen Typs ergeben Standardwerte', () {
      final roh = profil().toJson()
        ..['items'] = 'kaputt'
        ..['itemLevel'] = {'a': 1}
        ..['getragen'] = [1, 2]
        ..['neuesGezeigt'] = 'ja';
      final p = Profil.fromJson(roh);
      expect(p.items, isEmpty);
      expect(p.getragen, isEmpty);
      expect(p.itemLevel, everyElement(isNull));
      expect(p.neuesGezeigt, isTrue);
    });

    test('Kästchen hat höchstens 29 Items', () {
      final roh = profil().toJson()
        ..['items'] = [
          for (final i in itemPool) i.id,
          nachtlichtId,
          'krone',
        ];
      expect(Profil.fromJson(roh).items, hasLength(maxItems));
    });

    test('endeLevel bleibt erhalten (Rückschritt auf alte Version)', () {
      final p = profil();
      final q = Profil.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(q.endeLevel, p.endeLevel);
      expect(q.toJson()['endeLevel'], p.toJson()['endeLevel']);
    });
  });

  group('8.10 Migration Schema 1 → 2', () {
    Profil lese(Map<String, Object?> alt, {int version = 1}) =>
        KeyValueProfilRepository.profileAusText(dokument(version, [alt])).single;

    test('Fixture leer: keine Items, neuesGezeigt false, nichts verloren', () {
      final alt = altesProfil(profil());
      final p = lese(alt);
      expect(p.items, isEmpty);
      expect(p.getragen, isEmpty);
      expect(p.itemLevel, everyElement(isNull));
      expect(p.neuesGezeigt, isFalse, reason: '8.10: migriert = false');
    });

    test('Fixture halb gespielt: ein Item je geschafftem Level, nichts doppelt',
        () {
      final alt = altesProfil(profil(geschafft: geschafftBis(10)));
      final p = lese(alt);
      expect(p.items, hasLength(10));
      expect(p.items.toSet(), hasLength(10));
      for (var n = 1; n <= 10; n++) {
        expect(p.itemLevel[n - 1], isNotNull, reason: 'Level $n');
        expect(p.items, contains(p.itemLevel[n - 1]));
      }
      for (var n = 11; n <= 16; n++) {
        expect(p.itemLevel[n - 1], isNull, reason: 'Level $n');
      }
      // Getragen: je Slot das Item des höchsten Levels in diesem Slot,
      // frühere bleiben im Kästchen.
      final erwartet = <ItemSlot, String>{};
      for (var n = 1; n <= 10; n++) {
        final i = itemMitId(p.itemLevel[n - 1])!;
        erwartet[i.slot] = i.id;
      }
      expect(p.getragen, erwartet);
      for (final id in p.getragen.values) {
        expect(p.items, contains(id));
      }
      expect(p.items, isNot(contains(nachtlichtId)));
      expect(p.neuesGezeigt, isFalse);
    });

    test('Fixture Reise fertig: 15 Items plus Nachtlicht', () {
      final alt = altesProfil(
        profil(
          geschafft: geschafftBis(16),
          abspann: true,
          reisen: 1,
          stufe: traumwaechterStufe,
          naechstesLevel: 16,
        ),
      );
      final p = lese(alt);
      expect(p.items, hasLength(16));
      expect(p.items.last, nachtlichtId);
      expect(p.itemLevel[15], nachtlichtId);
      expect(p.items.toSet(), hasLength(16));
    });

    test('Abspann gesehen ohne Level-16-Häkchen: Nachtlicht trotzdem', () {
      final p = lese(
        altesProfil(
          profil(
            abspann: true,
            reisen: 1,
            stufe: traumwaechterStufe,
            naechstesLevel: 16,
          ),
        ),
      );
      expect(p.items, [nachtlichtId]);
      expect(p.itemLevel[15], nachtlichtId);
    });

    test('Reise fertig, noch nicht neu gestartet: wie die erste Reise', () {
      // reisen 2 und Traumwächter: die fertige Reise trägt ihre Items.
      final p = lese(
        altesProfil(
          profil(
            geschafft: geschafftBis(16),
            abspann: true,
            reisen: 2,
            stufe: traumwaechterStufe,
            naechstesLevel: 16,
          ),
        ),
      );
      expect(p.itemLevel[0], isNotNull);
      expect(p.getragen, isNotEmpty);
    });

    test('nichts geht verloren: Sterne, Stufe, Reisen, Name, endeLevel', () {
      final vorher = profil(geschafft: geschafftBis(8), reisen: 1, abspann: true);
      final p = lese(altesProfil(vorher));
      expect(p.sterneLevel, vorher.sterneLevel);
      expect(p.geschafft, vorher.geschafft);
      expect(p.naechstesLevel, vorher.naechstesLevel);
      expect(p.grummelStufe, vorher.grummelStufe);
      expect(p.hoechsteGrummelStufe, vorher.hoechsteGrummelStufe);
      expect(p.reisen, vorher.reisen);
      expect(p.abspannGesehen, vorher.abspannGesehen);
      expect(p.name, vorher.name);
      expect(p.alter, vorher.alter);
      expect(p.mutSterne, vorher.mutSterne);
      expect(p.endeLevel, vorher.endeLevel, reason: 'veraltet, aber erhalten');
      expect(p.toJson()['endeLevel'], vorher.toJson()['endeLevel']);
    });

    test('Fixture defekte Felder: kein Absturz, Rest bleibt', () {
      final alt = altesProfil(profil(geschafft: geschafftBis(4)))
        ..['geschafft'] = [true, 'ja', null, true, 7, true]
        ..['sterneLevel'] = [4, 99, -1, 'x']
        ..['endeLevel'] = [1, 2, 'ende_kakao', {}]
        ..['alter'] = 99
        ..['items'] = 'Müll'
        ..['getragen'] = 5;
      final p = lese(alt);
      // true an Position 1, 4 und 6 (Index 0, 3, 5) zählt; Müll = false.
      expect(p.items, hasLength(3));
      expect(p.itemLevel[0], isNotNull);
      expect(p.itemLevel[1], isNull);
      expect(p.itemLevel[3], isNotNull);
      expect(p.itemLevel[5], isNotNull);
      expect(p.sterneLevel.first, 4);
      expect(p.sterneLevel[1], 0);
      expect(p.alter, maxAlter, reason: 'geklemmt wie bisher');
    });

    test('defektes Profil unter heilen Geschwistern wird übersprungen', () {
      final gut = altesProfil(profil(slot: 1, geschafft: geschafftBis(2)));
      final kaputt = altesProfil(profil(slot: 2))..['abspannGesehen'] = 'x';
      final gelesen = KeyValueProfilRepository.profileAusText(
        dokument(1, [gut, kaputt]),
      );
      expect(gelesen.map((p) => p.slot), [1]);
      expect(gelesen.single.items, hasLength(2));
    });

    test('deterministisch: gleiche Eingabe, gleiche Items; Slot ist der Seed', () {
      final alt = altesProfil(profil(geschafft: geschafftBis(12)));
      final a = lese(alt);
      final b = lese(alt);
      expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
      // Anderer Profil-Slot = anderer Seed: gleiche Sterne, eigene Items.
      final c = lese(altesProfil(profil(slot: 2, geschafft: geschafftBis(12))));
      expect(c.items, hasLength(12));
      final d = lese(altesProfil(profil(slot: 2, geschafft: geschafftBis(12))));
      expect(c.items, d.items);
    });

    test('Schema 2 wird nicht erneut migriert', () {
      // Level geschafft, aber (bewusst) keine Items: Schema 2 liest, was da ist.
      final zwei = profil(geschafft: geschafftBis(6)).toJson();
      final p = lese(zwei, version: 2);
      expect(p.items, isEmpty);
      expect(p.neuesGezeigt, isTrue);
    });

    test('Schema 1 → Text → Schema 2 → Text: idempotent', () {
      final text1 = dokument(1, [
        altesProfil(profil(slot: 1, geschafft: geschafftBis(9))),
        altesProfil(profil(slot: 3, geschafft: geschafftBis(16), abspann: true)),
      ]);
      final erste = KeyValueProfilRepository.profileAusText(text1);
      final text2 = KeyValueProfilRepository.profileZuText(erste);
      expect((jsonDecode(text2) as Map)['schemaVersion'], profilSchemaVersion);
      final zweite = KeyValueProfilRepository.profileAusText(text2);
      expect(
        [for (final p in zweite) p.toJson()],
        [for (final p in erste) p.toJson()],
      );
      // Noch einmal lesen und schreiben: Text bleibt gleich.
      expect(KeyValueProfilRepository.profileZuText(zweite), text2);
    });

    test('unbekannte Schema-Version (0, 6) bleibt unlesbar', () {
      for (final v in [0, 6, 99]) {
        expect(
          () => KeyValueProfilRepository.profileAusText(
            dokument(v, [altesProfil(profil())]),
          ),
          throwsFormatException,
          reason: 'Version $v',
        );
      }
    });

    test('laden(): migriert, speichert als Schema 2, .bak behält Schema 1',
        () async {
      final text1 = dokument(1, [
        altesProfil(profil(geschafft: geschafftBis(10))),
      ]);
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      final r = await repo.laden();
      expect(r.datenDefekt, isFalse);
      expect(r.stand.profile.single.items, hasLength(10));

      final gespeichert = repo.store.daten[KeyValueProfilRepository.profileKey]!;
      expect(
        (jsonDecode(gespeichert) as Map)['schemaVersion'],
        profilSchemaVersion,
      );
      expect(repo.store.daten[KeyValueProfilRepository.sicherungKey], text1);

      // Zweites Laden: gleicher Stand, Datei unverändert (nicht erneut migriert).
      final r2 = await repo.laden();
      expect(r2.stand.profile.single.toJson(), r.stand.profile.single.toJson());
      expect(
        repo.store.daten[KeyValueProfilRepository.profileKey],
        gespeichert,
      );
      expect(repo.store.daten[KeyValueProfilRepository.sicherungKey], text1);
    });

    test('laden(): Schreibfehler nach der Migration ist kein Absturz', () async {
      final text1 = dokument(1, [
        altesProfil(profil(geschafft: geschafftBis(5))),
      ]);
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      repo.store.schreibenSchlaegtFehl = true;
      final r = await repo.laden();
      expect(r.datenDefekt, isFalse);
      expect(r.stand.profile.single.items, hasLength(5));
      expect(
        repo.store.daten[KeyValueProfilRepository.profileKey],
        text1,
        reason: 'alte Datei bleibt, Migration läuft beim nächsten Start neu',
      );
      // … mit demselben Ergebnis.
      repo.store.schreibenSchlaegtFehl = false;
      final r2 = await repo.laden();
      expect(r2.stand.profile.single.items, r.stand.profile.single.items);
    });

    test('laden(): defekte Hauptdatei, Sicherung Schema 1 wird migriert',
        () async {
      final bak = dokument(1, [altesProfil(profil(geschafft: geschafftBis(3)))]);
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: '{kaputt',
        KeyValueProfilRepository.sicherungKey: bak,
      });
      final r = await repo.laden();
      expect(r.datenDefekt, isFalse);
      expect(r.stand.profile.single.items, hasLength(3));
    });
  });

  group('R4-02 Migration in der zweiten Reise (D14)', () {
    /// Schema 1: eine Reise fertig, die zweite bei Level 4 (Schema 1 setzt
    /// `geschafft` bei „Nochmal träumen“ nie zurück).
    Map<String, Object?> zweiteReise({int slot = 1}) => altesProfil(
      profil(
        slot: slot,
        geschafft: geschafftBis(16),
        abspann: true,
        reisen: 1,
        stufe: 0,
        naechstesLevel: 4,
      ),
    );

    Profil lese(Map<String, Object?> alt) => KeyValueProfilRepository
        .profileAusText(dokument(1, [alt]))
        .single;

    test('Items nur im Kästchen, nichts getragen, itemLevel leer', () {
      final p = lese(zweiteReise());
      expect(p.items, hasLength(16), reason: '15 Geschenke plus Nachtlicht');
      expect(p.items.toSet(), hasLength(16));
      expect(p.items, contains(nachtlichtId));
      expect(p.getragen, isEmpty);
      expect(p.itemLevel, everyElement(isNull));
      // nichts verloren: Fortschritt der Reise bleibt
      expect(p.naechstesLevel, 4);
      expect(p.reisen, 1);
      expect(p.geschafft, everyElement(isTrue));
    });

    test('das nächste Levelende bietet 3 Geschenke an', () {
      final p = lese(zweiteReise());
      expect(p.itemBestand.geschenkFaellig(4), isTrue);
      final e = LevelEnde.starte(
        level: 4,
        sterne: 2,
        angebot: zieheItems(
          Random(4),
          besitz: p.items.toSet(),
          getragen: p.getragen,
        ),
        letztesLevel: false,
        geschenk: p.itemBestand.geschenkFaellig(4),
      );
      expect(e.station, EndeStation.itemWahl);
      expect(e.angebot, hasLength(3));
      // … und das Geschenk wird getragen und gezählt.
      final nach = p.mitLevelEnde(
        level: 4,
        sterne: 2,
        itemId: e.angebot.first.id,
        jetzt: jetzt,
      );
      expect(nach.itemLevel[3], e.angebot.first.id);
      expect(nach.getragen, hasLength(1));
    });

    test('dieselben Items wie die bisherige Migration, nur ohne Anziehen', () {
      final alt = ItemBestand.migriere(
        slot: 1,
        geschafft: geschafftBis(16),
        reiseFertig: true,
      );
      expect(lese(zweiteReise()).items, alt.items);
    });

    test('erste Reise bleibt unverändert (auch mit abgeschlossener Reise 1)', () {
      final erste = lese(
        altesProfil(profil(geschafft: geschafftBis(10), naechstesLevel: 11)),
      );
      expect(erste.items, hasLength(10));
      expect(erste.itemLevel.take(10), everyElement(isNotNull));
      expect(erste.getragen, isNotEmpty);
      final fertig = lese(
        altesProfil(
          profil(
            geschafft: geschafftBis(16),
            abspann: true,
            reisen: 1,
            stufe: traumwaechterStufe,
            naechstesLevel: 16,
          ),
        ),
      );
      expect(fertig.itemLevel[15], nachtlichtId);
      expect(fertig.getragen, isNotEmpty);
    });

    test('idempotent: Text → lesen → Text; zweites laden() ändert nichts',
        () async {
      final text1 = dokument(1, [zweiteReise(), zweiteReise(slot: 2)]);
      final erste = KeyValueProfilRepository.profileAusText(text1);
      final text2 = KeyValueProfilRepository.profileZuText(erste);
      final zweite = KeyValueProfilRepository.profileAusText(text2);
      expect([for (final p in zweite) p.toJson()], [
        for (final p in erste) p.toJson(),
      ]);
      expect(KeyValueProfilRepository.profileZuText(zweite), text2);

      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      await repo.laden();
      final gespeichert = repo.store.daten[KeyValueProfilRepository.profileKey];
      await repo.laden();
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], gespeichert);
    });
  });

  group('R4-02 Reparatur von 1.2.0+12 falsch umgestellter Profile', () {
    /// Der Fehlerzustand: Schema 2, wie ihn die alte Migration schrieb.
    Profil fehlerzustand({int slot = 1, bool reiseFertig = false}) {
      final geschafft = geschafftBis(16);
      return profil(
        slot: slot,
        geschafft: geschafft,
        abspann: true,
        reisen: 1,
        stufe: reiseFertig ? traumwaechterStufe : 0,
        naechstesLevel: reiseFertig ? 16 : 4,
      ).copyWith(
        itemBestand: ItemBestand.migriere(
          slot: slot,
          geschafft: geschafft,
          reiseFertig: true,
        ),
        neuesGezeigt: true,
      );
    }

    InMemoryProfilRepository repoMitProfilen(List<Profil> profile) =>
        InMemoryProfilRepository({
          KeyValueProfilRepository.profileKey:
              KeyValueProfilRepository.profileZuText(profile),
        });

    test('Fehlerzustand wird einmal korrigiert, zweites Laden ändert nichts',
        () async {
      final vorher = fehlerzustand();
      expect(vorher.getragen, isNotEmpty, reason: 'Fixture ist im Fehlerzustand');
      expect(vorher.itemLevel.where((x) => x != null), hasLength(16));
      final repo = repoMitProfilen([vorher]);

      final p = (await repo.laden()).stand.profile.single;
      expect(p.getragen, isEmpty);
      expect(p.itemLevel, everyElement(isNull));
      expect(p.items, vorher.items, reason: 'Kästchen bleibt vollständig');
      expect(p.sterneLevel, vorher.sterneLevel);
      expect(p.geschafft, vorher.geschafft);
      expect(p.reisen, vorher.reisen);
      expect(p.naechstesLevel, vorher.naechstesLevel);
      expect(p.itemBestand.geschenkFaellig(4), isTrue);

      final gespeichert = repo.store.daten[KeyValueProfilRepository.profileKey];
      expect(
        KeyValueProfilRepository.profileAusText(gespeichert!).single.getragen,
        isEmpty,
        reason: 'korrigiert gespeichert',
      );
      final p2 = (await repo.laden()).stand.profile.single;
      expect(p2.toJson(), p.toJson());
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], gespeichert);
    });

    test('gesund bleibt unangetastet: Schema 2 mit eigenen Geschenken', () async {
      // Reise 2 läuft, drei echte Geschenke (nicht die Migrationswürfe).
      final gesund = profil(
        geschafft: geschafftBis(16),
        abspann: true,
        reisen: 1,
        stufe: 2,
        naechstesLevel: 4,
      ).copyWith(
        itemBestand: ItemBestand(
          items: ['krone', 'eis', 'schal', nachtlichtId],
        ).mitGeschenk(1, 'krone').mitGeschenk(2, 'eis').mitGeschenk(3, 'schal'),
        neuesGezeigt: true,
      );
      final repo = repoMitProfilen([gesund]);
      final text = repo.store.daten[KeyValueProfilRepository.profileKey];
      final p = (await repo.laden()).stand.profile.single;
      expect(p.toJson(), gesund.toJson());
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], text);
    });

    test('gesund: erste Reise und fertige Reise (volle itemLevel) bleiben', () async {
      final erste = profil(geschafft: geschafftBis(10)).copyWith(
        itemBestand: ItemBestand.migriere(
          slot: 1,
          geschafft: geschafftBis(10),
          reiseFertig: false,
        ),
        neuesGezeigt: true,
      );
      final fertig = fehlerzustand(slot: 2, reiseFertig: true);
      final repo = repoMitProfilen([erste, fertig]);
      final text = repo.store.daten[KeyValueProfilRepository.profileKey];
      final r = (await repo.laden()).stand.profile;
      expect(r[0].toJson(), erste.toJson());
      expect(r[1].toJson(), fertig.toJson());
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], text);
    });

    test('hat das Kind selbst umgezogen, bleibt seine Auswahl', () async {
      final f = fehlerzustand();
      final eigen = f.copyWith(
        itemBestand: f.itemBestand.ausgezogen(ItemSlot.kopf),
      );
      expect(eigen.getragen, isNot(f.getragen));
      final repo = repoMitProfilen([eigen]);
      final p = (await repo.laden()).stand.profile.single;
      expect(p.itemLevel, everyElement(isNull));
      expect(p.getragen, eigen.getragen);
      expect(p.items, f.items);
    });
  });

  group('R4-03 Dauerhafte Schema-1-Sicherung', () {
    final text1 = dokument(1, [
      altesProfil(profil(geschafft: geschafftBis(6))),
      altesProfil(
        profil(
          slot: 2,
          geschafft: geschafftBis(16),
          abspann: true,
          reisen: 1,
          stufe: 0,
          naechstesLevel: 4,
        ),
      ),
    ]);

    test('übersteht drei weitere Speichervorgänge und ist lesbar', () async {
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      var stand = (await repo.laden()).stand;
      const key = KeyValueProfilRepository.schema1SicherungKey;
      expect(repo.store.daten[key], text1);
      for (var i = 0; i < 3; i++) {
        stand = SpielStand(
          einstellungen: stand.einstellungen,
          profile: [
            for (final p in stand.profile)
              p.mitLevelGeschafft(level: 7 + i, sterne: 2, jetzt: jetzt),
          ],
        );
        await repo.speichern(stand);
      }
      expect(repo.store.daten[key], text1, reason: 'nie überschrieben');
      final lesbar = jsonDecode(repo.store.daten[key]!) as Map;
      expect(lesbar['schemaVersion'], 1);
      expect(
        KeyValueProfilRepository.profileAusText(repo.store.daten[key]!),
        hasLength(2),
      );
      // Auch ein weiteres laden() ersetzt sie nicht; die laufende .bak
      // arbeitet weiter (aktuelle gültige Fassung, nicht Schema 1).
      await repo.laden();
      expect(repo.store.daten[key], text1);
      final bak = repo.store.daten[KeyValueProfilRepository.sicherungKey]!;
      expect((jsonDecode(bak) as Map)['schemaVersion'], profilSchemaVersion);
    });

    test('„Neu anfangen“ (alleLoeschen) entfernt auch die Schema-1-Kopie',
        () async {
      const key = KeyValueProfilRepository.schema1SicherungKey;
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      final v = ProfilVerwaltung(repo, jetzt: () => jetzt);
      await v.laden();
      expect(repo.store.daten[key], text1, reason: 'Sicherung entstand');
      expect(await v.neuAnfangen(), isTrue);
      expect(repo.store.daten.containsKey(key), isFalse);
      expect(v.profile, isEmpty);
      await repo.laden();
      expect(repo.store.daten.containsKey(key), isFalse,
          reason: 'Laden legt keine neue Sicherung an');
      expect((await repo.laden()).stand.profile, isEmpty);
    });

    test('Einzelnes Profil löschen lässt die Schema-1-Kopie stehen', () async {
      const key = KeyValueProfilRepository.schema1SicherungKey;
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      final v = ProfilVerwaltung(repo, jetzt: () => jetzt);
      await v.laden();
      expect(await v.loeschen(v.profile.first.slot), isTrue);
      expect(v.profile, hasLength(1));
      expect(repo.store.daten[key], text1);
    });

    test('eine vorhandene Sicherung wird nicht ersetzt', () async {
      const key = KeyValueProfilRepository.schema1SicherungKey;
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
        key: 'aelteres-original',
      });
      await repo.laden();
      expect(repo.store.daten[key], 'aelteres-original');
    });

    test('Schema 2 (und neue Installation) legt keine Kopie an', () async {
      final repo = InMemoryProfilRepository();
      await repo.laden();
      final p = Profil(
        slot: 1,
        angelegtAm: DateTime.utc(2026, 11, 8),
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
      );
      await repo.speichern(SpielStand(profile: [p]));
      await repo.laden();
      expect(
        repo.store.daten.containsKey(
          KeyValueProfilRepository.schema1SicherungKey,
        ),
        isFalse,
      );
    });

    test('Kopie nicht schreibbar: Datei bleibt Schema 1, nichts geht verloren',
        () async {
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      repo.store.schreibenSchlaegtFehl = true;
      final r = await repo.laden();
      expect(r.stand.profile, hasLength(2), reason: 'Spiel läuft weiter');
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], text1);
      repo.store.schreibenSchlaegtFehl = false;
      await repo.laden();
      expect(repo.store.daten[KeyValueProfilRepository.schema1SicherungKey], text1);
      expect(
        (jsonDecode(repo.store.daten[KeyValueProfilRepository.profileKey]!)
            as Map)['schemaVersion'],
        profilSchemaVersion,
      );
    });

    test('.bak-Logik: kaputte Hauptdatei fällt auf die letzte gute Fassung', () async {
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: text1,
      });
      var stand = (await repo.laden()).stand;
      await repo.speichern(stand);
      repo.store.daten[KeyValueProfilRepository.profileKey] = '{kaputt';
      final r = await repo.laden();
      expect(r.datenDefekt, isFalse);
      expect(r.stand.profile, hasLength(2));
    });
  });
}
