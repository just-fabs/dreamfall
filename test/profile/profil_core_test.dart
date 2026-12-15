import 'dart:convert';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/eltern_sperre.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/startschwierigkeit.dart';
import 'package:dreamfall/minigames/erklaerung_kurz.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/profile_rig.dart';

const _setup = PlayerSetup(name: 'Mira', albtraumName: 'Puschel');

Future<ProfilVerwaltung> frisch([InMemoryProfilRepository? repo]) async {
  final v = ProfilVerwaltung(
    repo ?? InMemoryProfilRepository(),
    jetzt: () => DateTime.utc(2026, 11, 8, 21),
  );
  await v.laden();
  return v;
}

void main() {
  group('Datenmodell 3.11', () {
    test('Profil: JSON-Roundtrip erhält alle Felder', () {
      final p = Profil(
        slot: 3,
        angelegtAm: DateTime.utc(2026, 11, 8, 20),
        name: 'Jonathan',
        albtraumName: 'Brumm',
        alter: 9,
        gruselstufe: Gruselstufe.spooky,
        naechstesLevel: 7,
        geschafft: [for (var i = 0; i < 16; i++) i < 6],
        sterneLevel: [for (var i = 0; i < 16; i++) i < 6 ? (i % 4) + 1 : 0],
        endeLevel: [for (var i = 0; i < 16; i++) i == 0 ? 'ende_kakao' : null],
        itemBestand: ItemBestand(
          items: ['eis', 'krone', 'nachtlicht'],
          itemLevel: [
            for (var i = 0; i < 16; i++)
              i == 0 ? 'eis' : (i == 1 ? 'krone' : (i == 15 ? 'nachtlicht' : null)),
          ],
          getragen: {ItemSlot.hand: 'nachtlicht', ItemSlot.kopf: 'krone'},
        ),
        neuesGezeigt: false,
        grummelStufe: 3,
        hoechsteGrummelStufe: 5,
        reisen: 2,
        abspannGesehen: true,
        erklaerungen: {for (final t in MinigameType.values) t: 4},
        hinweiseGesehen: 2,
        zuletztGespieltAm: DateTime.utc(2026, 11, 9),
      );
      final q = Profil.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(q.toJson(), p.toJson());
      expect(q.mutSterne, p.mutSterne);
      expect(q.endeLevel.first, 'ende_kakao');
      expect(q.items, ['eis', 'krone', 'nachtlicht']);
      expect(q.getragen[ItemSlot.kopf], 'krone');
      expect(q.neuesGezeigt, isFalse);
      expect(q.grummelStufe, 3);
      expect(q.hoechsteGrummelStufe, 5);
      expect(q.reisen, 2);
      expect(q.abspannGesehen, isTrue);
      expect(q.hinweiseGesehen, 2);
    });

    test('Profil: Standardwerte laut Tabelle', () {
      final p = testProfil(alter: 5);
      expect(p.figur.name, 'junge');
      expect(p.haarfarbe.name, 'braun');
      expect(p.begleiter.name, 'schnuffi');
      expect(p.gruselstufe, Gruselstufe.kuscheltier);
      expect(p.naechstesLevel, 1);
      expect(p.geschafft, everyElement(isFalse));
      expect(p.sterneLevel, everyElement(0));
      expect(p.geschafft.length, 16);
      expect(p.erklaerungen.length, MinigameType.values.length);
      expect(p.erklaerungen.values, everyElement(0));
      expect(p.mutSterne, 0);
    });

    test('Validierung: ungültige Profile werden abgelehnt', () {
      Map<String, Object?> basis() =>
          jsonDecode(jsonEncode(testProfil().toJson())) as Map<String, Object?>;
      void lehntAb(String warum, void Function(Map<String, Object?>) aender) {
        final j = basis();
        aender(j);
        expect(
          () => Profil.fromJson(j),
          throwsFormatException,
          reason: warum,
        );
      }

      expect(() => Profil.fromJson(basis()), returnsNormally);
      // Strukturell falsch: Profil wird abgelehnt.
      lehntAb('Name 11 Zeichen', (j) => j['name'] = 'Elfzeichenn');
      lehntAb('Name leer', (j) => j['name'] = '  ');
      lehntAb('Albtraum zu lang', (j) => j['albtraumName'] = 'Zuuuuuuuuuuu');
      lehntAb('Slot 0', (j) => j['slot'] = 0);
      lehntAb('Slot 5', (j) => j['slot'] = 5);
      lehntAb('Level 17', (j) => j['naechstesLevel'] = 17);
      lehntAb('Figur unbekannt', (j) => j['figur'] = 'drache');
      lehntAb('Grummelstufe 9', (j) => j['grummelStufe'] = 9);

      // Review R1-11: Wert-Drift wird geduldet (kein Profil-/Datenverlust).
      Map<String, Object?> geaendert(void Function(Map<String, Object?>) aender) {
        final j = basis();
        aender(j);
        return j;
      }

      expect(Profil.fromJson(geaendert((j) => j['alter'] = 3)).alter, minAlter);
      expect(Profil.fromJson(geaendert((j) => j['alter'] = 10)).alter, maxAlter);
      expect(
        Profil.fromJson(geaendert((j) {
          (j['sterneLevel']! as List)[0] = 5;
        })).sterneLevel.first,
        0,
      );
      expect(
        Profil.fromJson(
          geaendert((j) => j['geschafft'] = List.filled(15, false)),
        ).geschafft,
        hasLength(anzahlLevel),
      );
      expect(
        Profil.fromJson(geaendert((j) {
          (j['schwierigkeit']! as Map)['rechnen'] = 9;
        })).schwierigkeit[MinigameType.rechnen],
        rangMax,
      );
      // Ohne Rang-Marke sind es alte Stufen 0–2 (Migration 8.10): Stufe 2
      // wird mindestens R5.
      expect(
        Profil.fromJson(geaendert((j) {
          j.remove('rangSkala');
          (j['schwierigkeit']! as Map)['rechnen'] = 2;
        })).schwierigkeit[MinigameType.rechnen],
        5,
      );
      lehntAb('Feld fehlt', (j) => j.remove('abspannGesehen'));
    });

    test('Namens-Regel: höchstens 10 Zeichen (cleanName)', () {
      expect(PlayerSetup.cleanName('WWWWWWWWWWWW').length, 10);
      expect(PlayerSetup.isValidName('MMMMMMMMMM'), isTrue);
      expect(PlayerSetup.isValidName('MMMMMMMMMMM'), isFalse);
    });

    test('Einstellungen: Defaults, 10er-Schritte, stumm behält Werte', () {
      const e = Einstellungen();
      expect(e.lautstaerkeMusik, 35);
      expect(e.lautstaerkeEffekte, 80);
      expect(e.lautstaerkeSprache, 100);
      expect(e.stumm, isFalse);
      expect(e.letztesProfil, isNull);
      final b = e.copyWith(lautstaerkeMusik: 47, stumm: true);
      expect(b.lautstaerkeMusik, 50);
      expect(b.musik, 0);
      expect(b.effekte, 0);
      expect(b.lautstaerkeEffekte, 80, reason: 'Reglerwert bleibt');
      expect(b.copyWith(stumm: false).effekte, 0.8);
    });

    test('Einstellungen: defektes JSON fällt feldweise auf Defaults', () {
      final e = Einstellungen.fromJson({
        'lautstaerkeMusik': 'laut',
        'lautstaerkeEffekte': 500,
        'lautstaerkeSprache': 40,
        'stumm': 'ja',
        'letztesProfil': 9,
      });
      expect(e.lautstaerkeMusik, 35);
      expect(e.lautstaerkeEffekte, 80);
      expect(e.lautstaerkeSprache, 40);
      expect(e.stumm, isFalse);
      expect(e.letztesProfil, isNull);
      expect(Einstellungen.fromJson('kaputt'), const Einstellungen());
    });
  });

  group('Repository und Verwaltung', () {
    test('Roundtrip: speichern → neues Repository laden', () async {
      final repo1 = InMemoryProfilRepository();
      final v = await frisch(repo1);
      await v.anlegen(
        setup: _setup,
        alter: 7,
        gruselstufe: Gruselstufe.abenteuer,
      );
      await v.setzeEinstellungen(
        v.einstellungen.copyWith(lautstaerkeMusik: 60, stumm: true),
      );

      final v2 = await frisch(InMemoryProfilRepository(repo1.store.daten));
      expect(v2.datenDefekt, isFalse);
      expect(v2.profile, hasLength(1));
      final p = v2.profile.single;
      expect(p.name, 'Mira');
      expect(p.albtraumName, 'Puschel');
      expect(p.alter, 7);
      expect(p.gruselstufe, Gruselstufe.abenteuer);
      expect(v2.einstellungen.lautstaerkeMusik, 60);
      expect(v2.einstellungen.stumm, isTrue);
      expect(v2.einstellungen.letztesProfil, 1);
    });

    test('Defekte JSON → leerer Stand + Fehler-Flag, kein Absturz', () async {
      for (final kaputt in [
        '{kein json',
        '[]',
        '{"schemaVersion":1}',
        '{"schemaVersion":99,"profile":[]}',
        '{"schemaVersion":1,"profile":[{"slot":1}]}',
        '"text"',
      ]) {
        final v = await frisch(
          InMemoryProfilRepository({
            KeyValueProfilRepository.profileKey: kaputt,
          }),
        );
        expect(v.datenDefekt, isTrue, reason: kaputt);
        expect(v.profile, isEmpty, reason: kaputt);
      }
    });

    test('Defekte Hauptdatei: Sicherung wird zuerst versucht', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      await v.anlegen(
        setup: _setup,
        alter: 5,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      await v.aendern(1, (p) => p.copyWith(naechstesLevel: 4));
      // Hauptdatei zerstören; die Sicherung enthält die vorige Fassung.
      repo.store.daten[KeyValueProfilRepository.profileKey] = '{kaputt';
      final v2 = await frisch(repo);
      expect(v2.datenDefekt, isFalse);
      expect(v2.profile.single.name, 'Mira');
      expect(v2.profile.single.naechstesLevel, 1, reason: 'vorige Fassung');

      // Beide kaputt → Fehler.
      repo.store.daten[KeyValueProfilRepository.sicherungKey] = 'x';
      final v3 = await frisch(repo);
      expect(v3.datenDefekt, isTrue);
      // „Neu anfangen“ räumt auf.
      expect(await v3.neuAnfangen(), isTrue);
      expect(v3.datenDefekt, isFalse);
      final v4 = await frisch(repo);
      expect(v4.datenDefekt, isFalse);
      expect(v4.profile, isEmpty);
    });

    test('Kaputte Sicherung überschreibt keine gute Sicherung', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      await v.anlegen(
        setup: _setup,
        alter: 5,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      await v.aendern(1, (p) => p.copyWith(naechstesLevel: 2));
      final gut = repo.store.daten[KeyValueProfilRepository.sicherungKey];
      repo.store.daten[KeyValueProfilRepository.profileKey] = 'kaputt';
      await v.aendern(1, (p) => p.copyWith(naechstesLevel: 3));
      expect(repo.store.daten[KeyValueProfilRepository.sicherungKey], gut);
    });

    test('Höchstens 4 Profile', () async {
      final v = await frisch();
      for (var i = 0; i < 4; i++) {
        final p = await v.anlegen(
          setup: PlayerSetup(name: 'Kind$i'.replaceAll(RegExp('[0-9]'), 'x'), albtraumName: 'Wusel'),
          alter: 5,
          gruselstufe: Gruselstufe.kuscheltier,
        );
        expect(p, isNotNull);
      }
      expect(v.kannNeuesProfil, isFalse);
      expect(
        await v.anlegen(
          setup: _setup,
          alter: 5,
          gruselstufe: Gruselstufe.kuscheltier,
        ),
        isNull,
      );
      expect(v.profile, hasLength(4));

      // Auch in der Datei: 5 Profile sind defekt.
      final fuenf = [for (var i = 1; i <= 5; i++) testProfil(slot: i.clamp(1, 4))];
      expect(
        () => KeyValueProfilRepository.profileAusText(
          KeyValueProfilRepository.profileZuText(fuenf),
        ),
        throwsFormatException,
      );
    });

    test('Löschen behält die Slots der anderen; freier Slot wird neu vergeben',
        () async {
      final v = await frisch();
      for (final n in ['Anna', 'Ben', 'Cleo']) {
        await v.anlegen(
          setup: PlayerSetup(name: n, albtraumName: 'Wusel'),
          alter: 6,
          gruselstufe: Gruselstufe.kuscheltier,
        );
      }
      expect(v.profile.map((p) => p.slot), [1, 2, 3]);
      expect(await v.loeschen(2), isTrue);
      expect(v.profile.map((p) => p.slot), [1, 3]);
      expect(v.profil(3)!.name, 'Cleo');
      final neu = await v.anlegen(
        setup: const PlayerSetup(name: 'Dora', albtraumName: 'Wusel'),
        alter: 4,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      expect(neu!.slot, 2);
      // Reihenfolge = Anlege-Reihenfolge.
      expect(v.profile.map((p) => p.name), ['Anna', 'Cleo', 'Dora']);
    });

    test('Löschen des zuletzt gespielten Profils leert letztesProfil', () async {
      final v = await frisch();
      await v.anlegen(
        setup: _setup,
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      expect(v.einstellungen.letztesProfil, 1);
      await v.loeschen(1);
      expect(v.einstellungen.letztesProfil, isNull);
      expect(v.letztes, isNull);
    });

    test('Speicherfehler: Stand bleibt, Fehler wird genau einmal gemeldet',
        () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      repo.store.schreibenSchlaegtFehl = true;
      final p = await v.anlegen(
        setup: _setup,
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      expect(p, isNotNull, reason: 'Spiel läuft weiter');
      expect(v.profile, hasLength(1));
      final f = v.speicherFehlerAbholen();
      expect(f, isNotNull);
      expect(f!.zuWenigPlatz, isFalse);
      expect(v.speicherFehlerAbholen(), isNull, reason: 'nur einmal');

      // Nochmal klappt, sobald der Speicher wieder geht.
      repo.store.schreibenSchlaegtFehl = false;
      expect(await v.erneutSpeichern(), isTrue);
      expect(gespeicherteProfile(repo), hasLength(1));
    });

    test('Speicherfehler: zu wenig Platz wird erkannt', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      repo.store.zuWenigPlatz = true;
      await v.setzeEinstellungen(v.einstellungen.copyWith(stumm: true));
      expect(v.speicherFehlerAbholen()!.zuWenigPlatz, isTrue);
    });

    test('Löschen schlägt fehl → Profil bleibt', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      await v.anlegen(
        setup: _setup,
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      repo.store.schreibenSchlaegtFehl = true;
      expect(await v.loeschen(1), isFalse);
      expect(v.profile, hasLength(1));
      expect(v.einstellungen.letztesProfil, 1);
    });

    test('Speichern schreibt in Reihenfolge (letzter Stand gewinnt)', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      await v.anlegen(
        setup: _setup,
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      final a = v.aendern(1, (p) => p.copyWith(naechstesLevel: 2));
      final b = v.aendern(1, (p) => p.copyWith(naechstesLevel: 5));
      await Future.wait([a, b]);
      expect(gespeicherteProfile(repo).single.naechstesLevel, 5);
    });
  });

  group('Startschwierigkeit nach Alter (8.7.1)', () {
    test('Alter → Rang: 4 → R0 … 9 → R5', () {
      expect([for (var a = 4; a <= 9; a++) startRangFuerAlter(a)], [
        0,
        1,
        2,
        3,
        4,
        5,
      ]);
    });

    test('Neues Profil: alle 16 Minigames starten mit dem Rang des Alters', () {
      final p = Profil.neu(
        slot: 1,
        setup: _setup,
        alter: 8,
        gruselstufe: Gruselstufe.kuscheltier,
        jetzt: DateTime.utc(2026),
      );
      expect(p.schwierigkeit.length, 16);
      for (final e in p.schwierigkeit.entries) {
        // Lichter aus: Alter 8 → R0, sonst Alter 8 → R4.
        expect(e.value, e.key == MinigameType.lichterAus ? 0 : 4,
            reason: e.key.name);
      }
    });

    test('DifficultyTracker: Startwerte aus Profil, danach adaptiv, speicherbar',
        () {
      final t = DifficultyTracker(
        alter: 6,
        raenge: startSchwierigkeit(6),
      );
      expect(t.rangFor(MinigameType.sudoku), 2);
      t.record(MinigameType.sudoku, mistakes: 0);
      t.record(MinigameType.rechnen, mistakes: 4);
      final m = t.toMap();
      expect(m[MinigameType.sudoku], 3);
      expect(m[MinigameType.rechnen], 1);
      expect(m[MinigameType.logik], 2);
      expect(m.length, 16);
      // Zurück ins Profil und wieder heraus.
      final p = testProfil().copyWith(schwierigkeit: m);
      final t2 = DifficultyTracker(alter: 6, raenge: p.schwierigkeit);
      expect(t2.rangFor(MinigameType.sudoku), 3);
      // Grenzen R0 und R6.
      for (var i = 0; i < 5; i++) {
        t2.record(MinigameType.sudoku, mistakes: 0);
      }
      expect(t2.rangFor(MinigameType.sudoku), 6);
      t2.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(t2.rangFor(MinigameType.rechnen), 0);
      t2.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(t2.rangFor(MinigameType.rechnen), 0);
    });

    test('Rätsel beendet speichert schwierigkeit je Minigame', () async {
      final repo = InMemoryProfilRepository();
      final v = await frisch(repo);
      await v.anlegen(
        setup: _setup,
        alter: 4,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      final t = DifficultyTracker(
        alter: 4,
        raenge: v.profile.single.schwierigkeit,
      )..record(MinigameType.logik, mistakes: 0);
      await v.raetselBeendet(1, t.toMap());
      expect(
        gespeicherteProfile(repo).single.schwierigkeit[MinigameType.logik],
        1,
      );
    });
  });

  group('Fortschritt (Speicherzeitpunkte)', () {
    test('Sterne sind ein Maximum, nie weniger', () {
      var p = testProfil();
      p = p.mitLevelGeschafft(level: 3, sterne: 3, jetzt: DateTime.utc(2026));
      expect(p.sterneLevel[2], 3);
      p = p.mitLevelGeschafft(level: 3, sterne: 2, jetzt: DateTime.utc(2026));
      expect(p.sterneLevel[2], 3, reason: 'Wiederholen zieht nichts ab');
      p = p.mitLevelGeschafft(level: 3, sterne: 4, jetzt: DateTime.utc(2026));
      expect(p.sterneLevel[2], 4);
      p = p.mitLevelGeschafft(level: 3, sterne: 9, jetzt: DateTime.utc(2026));
      expect(p.sterneLevel[2], 4, reason: 'höchstens 4 pro Level');
      expect(p.geschafft[2], isTrue);
      expect(p.mutSterne, 4);
    });

    test('naechstesLevel = N+1, höchstens 16, Wiederholen springt nicht zurück',
        () {
      var p = testProfil();
      p = p.mitLevelGeschafft(level: 1, sterne: 1, jetzt: DateTime.utc(2026));
      expect(p.naechstesLevel, 2);
      p = p.mitLevelGeschafft(level: 2, sterne: 1, jetzt: DateTime.utc(2026));
      expect(p.naechstesLevel, 3);
      p = p.mitLevelGeschafft(level: 1, sterne: 4, jetzt: DateTime.utc(2026));
      expect(p.naechstesLevel, 3);
      p = p.mitLevelGeschafft(level: 16, sterne: 1, jetzt: DateTime.utc(2026));
      expect(p.naechstesLevel, 16);
    });

    test('Erklärungs-Zähler zählt je Minigame; Kurzversion ab dem 3. Mal',
        () async {
      final v = await frisch();
      await v.anlegen(
        setup: _setup,
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      for (var i = 0; i < 3; i++) {
        await v.erklaerungGesehen(1, MinigameType.sudoku);
      }
      final e = v.profile.single.erklaerungen;
      expect(e[MinigameType.sudoku], 3);
      expect(e[MinigameType.rechnen], 0);
      expect(zeigeKurz(0), isFalse);
      expect(zeigeKurz(1), isFalse);
      expect(zeigeKurz(2), isTrue, reason: 'ab dem 3. Mal');
      expect(zeigeKurz(7), isTrue);
    });

    test('Kurztexte: höchstens 20 Zeichen je Zeile, 2 Zeilen', () {
      for (final t in MinigameType.values) {
        final zeilen = minigameKurz(t).split('\n');
        expect(zeilen.length, lessThanOrEqualTo(2), reason: t.name);
        for (final z in zeilen) {
          expect(z.length, lessThanOrEqualTo(20), reason: '${t.name}: $z');
        }
      }
    });
  });

  group('Eltern-Sperre 3.4', () {
    test('Aufgabe: a 13–19, b 6–9, kein Vielfaches von 10, 4 gute Antworten',
        () {
      final rng = Random(42);
      for (var i = 0; i < 2000; i++) {
        final a = SperrAufgabe.zufall(rng);
        expect(a.a, inInclusiveRange(13, 19));
        expect(a.b, inInclusiveRange(6, 9));
        expect(a.ergebnis % 10, isNot(0));
        expect(a.antworten, hasLength(4));
        expect(a.antworten.toSet(), hasLength(4), reason: 'alle verschieden');
        expect(a.antworten, contains(a.ergebnis));
        expect(a.antworten.every((x) => x > 0), isTrue);
        for (final x in a.antworten.where((x) => x != a.ergebnis)) {
          final d = (x - a.ergebnis).abs();
          expect([10, a.b, 2], contains(d));
        }
      }
    });

    test('Beispiel 14 × 7: richtige Antwort 98, Knöpfe aus den Regeln', () {
      SperrAufgabe? a;
      for (var seed = 0; seed < 5000 && a == null; seed++) {
        final k = SperrAufgabe.zufall(Random(seed));
        if (k.a == 14 && k.b == 7) a = k;
      }
      expect(a, isNotNull, reason: '14 × 7 kommt vor');
      expect(a!.ergebnis, 98);
      expect(a.text, '14 × 7 = ?');
      expect(a.semantik, 'Rechenaufgabe: 14 mal 7');
      expect(a.antworten, contains(98));
      expect({88, 108, 91, 105, 96, 100}.containsAll(
        a.antworten.where((x) => x != 98),
      ), isTrue);
    });

    test('Falsche Antwort → neue Aufgabe; richtige Antwort setzt Zähler zurück',
        () {
      final s = ElternSperre(rng: Random(7));
      final erste = s.aufgabe;
      final falsch = erste.antworten.firstWhere((x) => x != erste.ergebnis);
      expect(s.antworte(falsch), SperrErgebnis.falsch);
      expect(identical(s.aufgabe, erste), isFalse, reason: 'neue Aufgabe');
      expect(s.fehlerInFolge, 1);
      expect(s.antworte(s.aufgabe.ergebnis), SperrErgebnis.richtig);
      expect(s.fehlerInFolge, 0);
    });

    test('3 Fehler in Folge → 30 Sekunden Sperre, zählt herunter', () {
      final s = ElternSperre(rng: Random(3));
      for (var i = 0; i < 3; i++) {
        final x = s.aufgabe.antworten.firstWhere(
          (v) => v != s.aufgabe.ergebnis,
        );
        expect(s.antworte(x), SperrErgebnis.falsch);
      }
      expect(s.gesperrt, isTrue);
      expect(s.restSekunden, 30);
      expect(s.antworte(s.aufgabe.ergebnis), SperrErgebnis.gesperrt);
      for (var i = 0; i < 29; i++) {
        s.tick();
      }
      expect(s.restSekunden, 1);
      expect(s.gesperrt, isTrue);
      s.tick();
      expect(s.gesperrt, isFalse);
      expect(s.antworte(s.aufgabe.ergebnis), SperrErgebnis.richtig);
    });

    test('R2b-02: Restzeit kommt aus dem Sperrende, nicht aus einem Zähler', () {
      var jetzt = DateTime(2026, 11, 9, 12);
      final s = ElternSperre(rng: Random(3), jetzt: () => jetzt);
      for (var i = 0; i < 3; i++) {
        s.antworte(
          s.aufgabe.antworten.firstWhere((v) => v != s.aufgabe.ergebnis),
        );
      }
      expect(s.restSekunden, 30);
      // Kein tick() nötig: allein die Uhr entscheidet.
      jetzt = jetzt.add(const Duration(seconds: 12, milliseconds: 400));
      expect(s.restSekunden, 18, reason: 'aufgerundet');
      expect(s.gesperrt, isTrue);
      jetzt = jetzt.add(const Duration(seconds: 18));
      expect(s.restSekunden, 0);
      expect(s.gesperrt, isFalse);
      expect(s.antworte(s.aufgabe.ergebnis), SperrErgebnis.richtig);
    });

    test('R2b-03: neueAufgabe tauscht die Aufgabe, nicht die Sperre', () {
      var jetzt = DateTime(2026, 11, 9, 12);
      final s = ElternSperre(rng: Random(7), jetzt: () => jetzt);
      final erste = s.aufgabe;
      s.neueAufgabe();
      expect(identical(s.aufgabe, erste), isFalse);
      for (var i = 0; i < 3; i++) {
        s.antworte(
          s.aufgabe.antworten.firstWhere((v) => v != s.aufgabe.ergebnis),
        );
      }
      expect(s.gesperrt, isTrue);
      s.neueAufgabe();
      expect(s.gesperrt, isTrue, reason: 'laufende Sperre bleibt erhalten');
    });

    test('Fehler müssen in Folge sein: richtig dazwischen setzt zurück', () {
      final s = ElternSperre(rng: Random(5));
      for (var runde = 0; runde < 3; runde++) {
        final falsch = s.aufgabe.antworten.firstWhere(
          (v) => v != s.aufgabe.ergebnis,
        );
        s.antworte(falsch);
        s.antworte(falsch);
        // Neue Aufgabe nach jedem Fehler; richtige Antwort löst zurück.
        expect(s.antworte(s.aufgabe.ergebnis), SperrErgebnis.richtig);
      }
      expect(s.gesperrt, isFalse);
    });
  });

  group('Lautstärke → Audio', () {
    test('Einstellungen erreichen die Audio-Schicht, stumm = 0, Pause 20 %',
        () {
      final audio = SilentAudio();
      Sfx.out = audio;
      addTearDown(() {
        Sfx.einstellungen(const Einstellungen());
        Sfx.out = SilentAudio();
      });
      Sfx.einstellungen(
        const Einstellungen(lautstaerkeMusik: 60, lautstaerkeEffekte: 40),
      );
      expect(audio.musikLautstaerke, closeTo(0.6, 1e-9));
      expect(audio.effekteLautstaerke, closeTo(0.4, 1e-9));
      Sfx.musikLeise(true);
      expect(audio.musikLautstaerke, closeTo(0.12, 1e-9));
      Sfx.musikLeise(false);
      expect(audio.musikLautstaerke, closeTo(0.6, 1e-9));
      Sfx.einstellungen(const Einstellungen(stumm: true));
      expect(audio.musikLautstaerke, 0);
      expect(audio.effekteLautstaerke, 0);
      expect(Sfx.stumm, isTrue);
    });
  });
}
