// Karte 2/7 (Minispiele 2, Teil 1): Profil Schema 4 (D28 Nachtrag 1/4).
import 'dart:convert';
import 'dart:io';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

const _neu = [
  MinigameType.schatten,
  MinigameType.spiegel,
  MinigameType.sternbild,
  MinigameType.wasPasstNicht,
];

Map<String, Object?> _fixture() =>
    jsonDecode(File('test/fixtures/profile_schema3.json').readAsStringSync())
        as Map<String, Object?>;

String _text(Map<String, Object?> doc) => jsonEncode(doc);

void main() {
  group('Schema 4: 16 Einträge (MG2-0-17)', () {
    test('Schema-3-Datei lädt, alte Werte bleiben gleich, neue = Default', () {
      final doc = _fixture();
      expect(doc['schemaVersion'], 3);
      final roh = (doc['profile']! as List).cast<Map<String, Object?>>();
      final profile = KeyValueProfilRepository.profileAusText(_text(doc));
      expect(profile.map((p) => p.slot), [1, 2, 4]);
      for (var n = 0; n < profile.length; n++) {
        final p = profile[n];
        final j = p.toJson();
        final r = roh[n];
        for (final feld in [
          'slot', 'angelegtAm', 'name', 'alter', 'naechstesLevel', 'geschafft',
          'sterneLevel', 'fundeLevel', 'torHinweise', 'items', 'itemLevel',
          'getragen', 'grummelStufe', 'hoechsteGrummelStufe', 'reisen',
          'abspannGesehen', 'hilfen', 'hinweiseGesehen', 'zuletztGespieltAm',
        ]) {
          expect(jsonEncode(j[feld]), jsonEncode(r[feld]), reason: '$n $feld');
        }
        final sw = (r['schwierigkeit']! as Map).cast<String, int>();
        final er = (r['erklaerungen']! as Map).cast<String, int>();
        expect(p.schwierigkeit.length, 16);
        expect(p.erklaerungen.length, 16);
        for (final t in MinigameType.values) {
          if (_neu.contains(t)) {
            expect(p.schwierigkeit[t], startRang(t, p.alter), reason: t.name);
            expect(p.erklaerungen[t], 0, reason: t.name);
          } else {
            expect(p.schwierigkeit[t], sw[t.name], reason: '$n ${t.name}');
            expect(p.erklaerungen[t], er[t.name], reason: '$n ${t.name}');
          }
        }
      }
    });

    test('Werte außerhalb des Bereichs werden begrenzt', () {
      final doc = _fixture();
      final p0 = (doc['profile']! as List).first as Map<String, Object?>;
      (p0['schwierigkeit']! as Map)['rechnen'] = 99;
      (p0['schwierigkeit']! as Map)['rohre'] = -4;
      (p0['erklaerungen']! as Map)['memory'] = -3;
      final p = KeyValueProfilRepository.profileAusText(_text(doc)).first;
      expect(p.schwierigkeit[MinigameType.rechnen], 6);
      expect(p.schwierigkeit[MinigameType.rohre], 0);
      expect(p.erklaerungen[MinigameType.memory], 0);
    });

    test('Datei schreiben und lesen ergibt dasselbe', () {
      final alt = KeyValueProfilRepository.profileAusText(_text(_fixture()));
      final text = KeyValueProfilRepository.profileZuText(alt);
      expect((jsonDecode(text) as Map)['schemaVersion'], profilSchemaVersion);
      final neu = KeyValueProfilRepository.profileAusText(text);
      expect(
        jsonEncode([for (final p in neu) p.toJson()]),
        jsonEncode([for (final p in alt) p.toJson()]),
      );
    });

    test('Schema 6 wird abgelehnt, 1 bis 5 nicht', () {
      for (final v in [0, 6, 99]) {
        expect(
          () => KeyValueProfilRepository.profileAusText(
            _text({'schemaVersion': v, 'profile': <Object?>[]}),
          ),
          throwsFormatException,
          reason: 'Schema $v',
        );
      }
      for (final v in [1, 2, 3, 4, 5]) {
        expect(
          KeyValueProfilRepository.profileAusText(
            _text({'schemaVersion': v, 'profile': <Object?>[]}),
          ),
          isEmpty,
        );
      }
    });
  });

  group('mischSeed', () {
    // (angelegtAm, slot) -> Wert, von Hand mit Python gerechnet:
    // (ms XOR slot * 0x45D9F3B) AND 0x7FFFFFFF.
    final beispiele = <(String, int, int)>[
      ('2026-11-08T20:00:00.000Z', 1, 954372411),
      ('2026-11-09T10:15:30.123Z', 2, 930444349),
      ('2026-12-02T07:00:00.000Z', 4, 620490092),
    ];

    test('drei feste Beispiele (Formel)', () {
      for (final (t, slot, soll) in beispiele) {
        expect(mischSeedAusAltenDaten(DateTime.parse(t), slot), soll, reason: t);
      }
    });

    test('altes Profil: zweimal laden ergibt denselben Wert, = Formel', () {
      final text = _text(_fixture());
      final a = KeyValueProfilRepository.profileAusText(text);
      final b = KeyValueProfilRepository.profileAusText(text);
      expect([for (final p in a) p.mischSeed], [954372411, 930444349, 620490092]);
      expect([for (final p in b) p.mischSeed], [for (final p in a) p.mischSeed]);
    });

    test('vorhandener Wert bleibt, außerhalb wird begrenzt', () {
      final doc = _fixture();
      final l = (doc['profile']! as List).cast<Map<String, Object?>>();
      l[0]['mischSeed'] = 12345;
      l[1]['mischSeed'] = 1 << 40;
      l[2]['mischSeed'] = -7;
      final p = KeyValueProfilRepository.profileAusText(_text(doc));
      expect([for (final x in p) x.mischSeed], [12345, maxMischSeed, 0]);
    });

    test('wird geschrieben, gelesen und nie neu gewürfelt', () {
      final p = Profil(
        slot: 3,
        angelegtAm: DateTime.utc(2026, 12, 1),
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
        mischSeed: 777,
      );
      expect(p.toJson()['mischSeed'], 777);
      final zurueck = Profil.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(zurueck.mischSeed, 777);
      expect(p.copyWith(naechstesLevel: 4).mischSeed, 777);
      expect(p.nochmalTraeumen(jetzt: DateTime.utc(2026, 12, 2)).mischSeed, 777);
    });

    test('neues Profil: zufällig im Bereich, nicht immer gleich', () {
      const setup = PlayerSetup(name: 'Mira', albtraumName: 'Puschel');
      final werte = {
        for (var i = 0; i < 20; i++)
          Profil.neu(
            slot: 1,
            setup: setup,
            alter: 6,
            gruselstufe: Gruselstufe.kuscheltier,
            jetzt: DateTime.utc(2026, 12, 1),
          ).mischSeed,
      };
      expect(werte.every((w) => w >= 0 && w <= maxMischSeed), isTrue);
      expect(werte.length, greaterThan(1));
    });
  });

  group('durchlauf', () {
    Profil profil({int durchlauf = 0, int reisen = 0}) => Profil(
      slot: 1,
      angelegtAm: DateTime.utc(2026, 12, 1),
      name: 'Mira',
      albtraumName: 'Grummel',
      alter: 6,
      durchlauf: durchlauf,
      reisen: reisen,
    );

    test('Vorgabe 0, fehlendes Feld und Unbrauchbares ergeben 0', () {
      expect(profil().durchlauf, 0);
      final doc = _fixture();
      final p = KeyValueProfilRepository.profileAusText(_text(doc));
      expect([for (final x in p) x.durchlauf], [0, 0, 0]);
      final l = (doc['profile']! as List).cast<Map<String, Object?>>();
      l[0]['durchlauf'] = 'zwei';
      l[1]['durchlauf'] = -5;
      l[2]['durchlauf'] = 3;
      final q = KeyValueProfilRepository.profileAusText(_text(doc));
      expect([for (final x in q) x.durchlauf], [0, 0, 3]);
    });

    test('wird geschrieben und gelesen', () {
      final j = jsonDecode(jsonEncode(profil(durchlauf: 2).toJson()));
      expect(j['durchlauf'], 2);
      expect(Profil.fromJson(j).durchlauf, 2);
    });

    test('„Nochmal träumen“ zählt +1, reisen bleibt unberührt', () {
      final jetzt = DateTime.utc(2026, 12, 2);
      final p = profil(durchlauf: 1, reisen: 1).nochmalTraeumen(jetzt: jetzt);
      expect(p.durchlauf, 2);
      expect(p.reisen, 1);
      expect(p.nochmalTraeumen(jetzt: jetzt).durchlauf, 3);
    });

    test('Abspann (reisen + 1) zählt den Durchlauf nicht', () {
      final p = profil(durchlauf: 1).mitAbspannFertig(jetzt: DateTime.utc(2026, 12, 2));
      expect(p.reisen, 1);
      expect(p.durchlauf, 1);
    });

    test('Level spielen ändert den Durchlauf nicht', () {
      final p = profil(durchlauf: 2).mitLevelGeschafft(
        level: 1,
        sterne: 3,
        jetzt: DateTime.utc(2026, 12, 2),
      );
      expect(p.durchlauf, 2);
    });
  });

  group('neueSpieleAb', () {
    const key = KeyValueProfilRepository.profileKey;
    const bakKey = KeyValueProfilRepository.sicherungKey;

    Map<int, Map<String, Object?>> gespeichert(InMemoryProfilRepository r) => {
      for (final p
          in ((jsonDecode(r.store.daten[key]!) as Map)['profile'] as List)
              .cast<Map<String, Object?>>())
        p['slot']! as int: p,
    };

    test('altes Profil: mitten in der Reise -> nächstes Level, fertig -> leer',
        () async {
      final repo = InMemoryProfilRepository({key: _text(_fixture())});
      final stand = (await repo.laden()).stand;
      final nach = {for (final p in stand.profile) p.slot: p.neueSpieleAb};
      expect(nach, {1: 6, 2: null, 4: 1});
      expect(stand.profile.first.naechstesLevel, 6);
    });

    test('nach dem Laden steht es sofort im Speicher (neues Schema, .bak = alt)',
        () async {
      final text = _text(_fixture());
      final repo = InMemoryProfilRepository({key: text});
      await repo.laden();
      final doc = jsonDecode(repo.store.daten[key]!) as Map;
      expect(doc['schemaVersion'], profilSchemaVersion);
      final s = gespeichert(repo);
      expect(s[1]!['neueSpieleAb'], 6);
      expect(s[1]!['durchlauf'], 0);
      expect(s[2]!['neueSpieleAb'], isNull);
      expect(s[4]!['neueSpieleAb'], 1);
      expect(s[1]!['mischSeed'], 954372411);
      expect(repo.store.daten[bakKey], text, reason: 'Schreibweg: alte Fassung');
    });

    test('zweites Laden ändert neueSpieleAb nicht, auch nach gespielten Leveln',
        () async {
      final repo = InMemoryProfilRepository({key: _text(_fixture())});
      var stand = (await repo.laden()).stand;
      final jetzt = DateTime.utc(2026, 12, 5);
      final gespielt = stand.profile.first.mitLevelGeschafft(
        level: 6,
        sterne: 3,
        jetzt: jetzt,
      );
      expect(gespielt.naechstesLevel, 7);
      await repo.speichern(
        stand.copyWith(profile: [gespielt, ...stand.profile.skip(1)]),
      );
      stand = (await repo.laden()).stand;
      expect(stand.profile.first.naechstesLevel, 7);
      expect(stand.profile.first.neueSpieleAb, 6);
      expect({for (final p in stand.profile) p.slot: p.neueSpieleAb}, {
        1: 6,
        2: null,
        4: 1,
      });
    });

    test('Speichern scheitert: Stand bleibt, nächstes Laden gleich', () async {
      final repo = InMemoryProfilRepository({key: _text(_fixture())});
      repo.store.schreibenSchlaegtFehl = true;
      final a = (await repo.laden()).stand;
      final b = (await repo.laden()).stand;
      expect(a.profile.first.neueSpieleAb, 6);
      expect(b.profile.first.neueSpieleAb, 6);
      expect(jsonDecode(repo.store.daten[key]!)['schemaVersion'], 3);
    });

    test('neues Profil: leer', () {
      final p = Profil.neu(
        slot: 1,
        setup: const PlayerSetup(name: 'Mira', albtraumName: 'Puschel'),
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
        jetzt: DateTime.utc(2026, 12, 1),
      );
      expect(p.neueSpieleAb, isNull);
      expect(p.durchlauf, 0);
      expect(p.toJson()['neueSpieleAb'], isNull);
    });

    test('Nochmal träumen: leer, durchlauf + 1, mischSeed gleich', () async {
      final repo = InMemoryProfilRepository({key: _text(_fixture())});
      final stand = (await repo.laden()).stand;
      final alt = stand.profile.first;
      expect(alt.neueSpieleAb, 6);
      final neu = alt.nochmalTraeumen(jetzt: DateTime.utc(2026, 12, 6));
      expect(neu.neueSpieleAb, isNull);
      expect(neu.durchlauf, alt.durchlauf + 1);
      expect(neu.mischSeed, alt.mischSeed);
      // Gespeichert und wieder geladen: bleibt leer (Feld `durchlauf` ist da).
      await repo.speichern(
        stand.copyWith(profile: [neu, ...stand.profile.skip(1)]),
      );
      final zurueck = (await repo.laden()).stand.profile.first;
      expect(zurueck.neueSpieleAb, isNull);
      expect(zurueck.durchlauf, 1);
      expect(zurueck.mischSeed, alt.mischSeed);
    });

    test('Schema-4-Dokument ohne durchlauf: wird sofort festgehalten', () async {
      final doc = _fixture()..['schemaVersion'] = 4;
      final repo = InMemoryProfilRepository({key: _text(doc)});
      final p = (await repo.laden()).stand.profile.first;
      expect(p.neueSpieleAb, 6);
      expect(gespeichert(repo)[1]!['neueSpieleAb'], 6);
      expect(gespeichert(repo)[1]!['durchlauf'], 0);
    });

    test('Schema-4-Dokument: Wert bleibt, Unsinn wird leer', () {
      final doc = _fixture()..['schemaVersion'] = 4;
      final l = (doc['profile']! as List).cast<Map<String, Object?>>();
      for (final p in l) {
        p['durchlauf'] = 0;
      }
      l[0]['neueSpieleAb'] = 13;
      l[1]['neueSpieleAb'] = 99;
      l[2]['neueSpieleAb'] = 0;
      final p = KeyValueProfilRepository.profileAusText(_text(doc));
      expect([for (final x in p) x.neueSpieleAb], [13, null, null]);
    });
  });
}
