// Profil Schema 5: gerettete Schäfchen und ihre Hinweis-Zähler (UX-Spec 11.8).
import 'dart:convert';
import 'dart:io';

import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

const _key = KeyValueProfilRepository.profileKey;
const _bakKey = KeyValueProfilRepository.sicherungKey;
const _zaehler = ['laterneHinweise', 'schafHinweise', 'versteckHinweise'];
const _neu = ['schaefchenLevel', ..._zaehler];
final _nullen = List.filled(16, 0);
final _jetzt = DateTime.utc(2026, 12, 22, 12);

/// Datei, wie sie die App mit Schema 4 geschrieben hat (Mira mitten in der
/// ersten Reise, Jano in der zweiten).
Map<String, Object?> _schema4() =>
    jsonDecode(File('test/fixtures/profile_schema4.json').readAsStringSync())
        as Map<String, Object?>;

List<Map<String, Object?>> _profile(Object? doc) =>
    ((doc! as Map)['profile']! as List).cast<Map<String, Object?>>();

/// Dieselben Profile, wie sie [schema] geschrieben hätte: ohne die Felder, die
/// erst später kamen.
Map<String, Object?> _alsSchema(int schema) {
  final doc = _schema4()..['schemaVersion'] = schema;
  for (final p in _profile(doc)) {
    if (schema < 4) {
      ['mischSeed', 'durchlauf', 'neueSpieleAb'].forEach(p.remove);
    }
    if (schema < 3) ['fundeLevel', 'torHinweise'].forEach(p.remove);
    if (schema < 2) {
      ['items', 'itemLevel', 'getragen', 'neuesGezeigt'].forEach(p.remove);
    }
  }
  return doc;
}

int _summe(Object? liste) =>
    ((liste ?? const <int>[]) as List).cast<int>().fold(0, (a, b) => a + b);

Profil _lies(Map<String, Object?> felder) =>
    Profil.fromJson({...testProfil().toJson(), ...felder});

void main() {
  test('Schema ist 5, neue Profile beginnen bei 0', () {
    expect(profilSchemaVersion, 5);
    final p = testProfil();
    expect(p.schaefchenLevel, _nullen);
    expect(p.laterneHinweise, 0);
    expect(p.schafHinweise, 0);
    expect(p.versteckHinweise, 0);
  });

  group('LA-71: alte Profile', () {
    test('Fixture ist ein echtes Schema-4-Dokument', () {
      final doc = _schema4();
      expect(doc['schemaVersion'], 4);
      for (final p in _profile(doc)) {
        for (final f in _neu) {
          expect(p.containsKey(f), isFalse, reason: f);
        }
      }
    });

    for (final schema in [1, 2, 3, 4]) {
      test('Schema $schema lädt ohne Verlust und wird als 5 gespeichert '
          '(Test für tester 1)', () async {
        final text = jsonEncode(_alsSchema(schema));
        final alt = _profile(jsonDecode(text));
        final repo = InMemoryProfilRepository({_key: text});
        final r = await repo.laden();
        expect(r.datenDefekt, isFalse);
        expect(r.stand.profile, hasLength(alt.length));

        final doc = jsonDecode(repo.store.daten[_key]!) as Map;
        expect(doc['schemaVersion'], 5);
        expect(repo.store.daten[_bakKey], text, reason: 'alte Fassung bleibt');

        for (final (i, p) in r.stand.profile.indexed) {
          final a = alt[i], j = _profile(doc)[i];
          expect(j, jsonDecode(jsonEncode(p.toJson())));
          expect(
            p.mutSterne,
            _summe(a['sterneLevel']) + _summe(a['fundeLevel']),
          );
          expect(p.schaefchenLevel, _nullen);
          for (final f in _zaehler) {
            expect(j[f], 0, reason: f);
          }
          // Jedes Feld, das die Datei hatte, steht unverändert wieder drin.
          for (final f in a.keys) {
            expect(j[f], a[f], reason: 'Schema $schema, Feld $f');
          }
          if (schema == 1) {
            final soll = ItemBestand.migriere(
              slot: p.slot,
              geschafft: p.geschafft,
              reiseFertig: p.abspannGesehen,
              nurKaestchen: p.reisen >= 1,
            );
            expect(p.items, soll.items);
            expect(p.itemLevel, soll.itemLevel);
            expect(p.getragen, soll.getragen);
          }
          if (schema < 4) {
            expect(p.mischSeed, mischSeedAusAltenDaten(p.angelegtAm, p.slot));
            expect(p.durchlauf, 0);
            expect(p.neueSpieleAb, p.naechstesLevel);
          }
        }

        // Noch einmal laden ändert nichts.
        final vorher = repo.store.daten[_key];
        await repo.laden();
        expect(repo.store.daten[_key], vorher);
      });
    }
  });

  group('Lesen und Schreiben', () {
    test('alle vier Felder überleben Speichern und Laden', () {
      final s = [0, 0, 1, 1, 0, 1, 2, ...List.filled(9, 0)];
      final p = testProfil().copyWith(
        schaefchenLevel: s,
        laterneHinweise: 1,
        schafHinweise: 2,
        versteckHinweise: 3,
      );
      final q = KeyValueProfilRepository.profileAusText(
        KeyValueProfilRepository.profileZuText([p]),
      ).single;
      expect(q.schaefchenLevel, s);
      expect(q.laterneHinweise, 1);
      expect(q.schafHinweise, 2);
      expect(q.versteckHinweise, 3);
      expect(q.toJson(), p.toJson());
      // Eine andere Änderung lässt sie stehen.
      expect(q.copyWith(hilfen: 1).schaefchenLevel, s);
      expect(q.copyWith(hilfen: 1).laterneHinweise, 1);
      expect(q.copyWith(hilfen: 1).schafHinweise, 2);
      expect(q.copyWith(hilfen: 1).versteckHinweise, 3);
    });

    test('kaputte Werte in der Liste werden begrenzt, ohne Absturz', () {
      final p = _lies({
        'schaefchenLevel': [
          5, -3, 2, 1, 'x', null, 1.5, 1 << 40, true, //
          ...List.filled(7, 0),
        ],
      });
      expect(p.schaefchenLevel, [
        2, 0, 2, 1, 0, 0, 0, 2, 0, //
        ...List.filled(7, 0),
      ]);
      for (final kaputt in <Object?>['x', null, 2.5, true, 3, {}, []]) {
        expect(_lies({'schaefchenLevel': kaputt}).schaefchenLevel, _nullen);
      }
    });

    test('zu kurze und zu lange Liste: auf 16 gebracht', () {
      expect(
        _lies({
          'schaefchenLevel': [2],
        }).schaefchenLevel,
        [2, ...List.filled(15, 0)],
      );
      expect(
        _lies({'schaefchenLevel': List.filled(30, 1)}).schaefchenLevel,
        List.filled(16, 1),
      );
      // Auch über den Konstruktor.
      expect(testProfil().copyWith(schaefchenLevel: [7, -1]).schaefchenLevel, [
        2,
        ...List.filled(15, 0),
      ]);
    });

    test(
      'Zähler: negativ und falscher Typ ergeben 0, zu groß wird begrenzt',
      () {
        for (final f in _zaehler) {
          int lies(Object? v) => _lies({f: v}).toJson()[f]! as int;
          expect(lies(12), 12, reason: f);
          expect(lies(1 << 40), 1 << 30, reason: f);
          for (final kaputt in <Object?>[-7, 'x', null, 2.5, true, [], {}]) {
            expect(lies(kaputt), 0, reason: '$f $kaputt');
          }
        }
      },
    );
  });

  group('Mut-Sterne und Levelende', () {
    test('LA-68: Summe aus Rätseln, Sternchen und Schäfchen', () {
      final p = testProfil(sterne: [4, 3, ...List.filled(14, 0)])
          .copyWith(fundeLevel: [2, 1], schaefchenLevel: [2, 0, 1]);
      expect(p.mutSterne, 13);
    });

    test('höchstens 8 je Level und 120 auf der ganzen Reise', () {
      final sterne = List.filled(16, 4), zwei = List.filled(16, 2);
      expect(
        testProfil()
            .mitLevelEnde(
              level: 7,
              sterne: 9,
              funde: 9,
              schaefchen: 9,
              jetzt: _jetzt,
            )
            .mutSterne,
        8,
      );
      // Mehr als in 11.6 vorgesehen gibt es im Spiel nicht.
      final voll = [0, 0, 1, 1, 1, 1, ...List.filled(10, 2)];
      Profil p(List<int> s) =>
          testProfil(sterne: sterne)
              .copyWith(fundeLevel: zwei, schaefchenLevel: s);
      expect(p(voll).mutSterne, 120);
      // Eine Datei mit 2 in jedem Level bleibt trotzdem bei 120.
      expect(p(zwei).mutSterne, 120);
    });

    test('LA-68: schaefchenLevel[N] = max(alt, s), auch ohne Geschenk', () {
      final wege = <Profil Function(Profil, int)>[
        (p, s) =>
            p.mitLevelEnde(level: 7, sterne: 3, schaefchen: s, jetzt: _jetzt),
        (p, s) => p.mitLevelGeschafft(
          level: 7,
          sterne: 3,
          schaefchen: s,
          jetzt: _jetzt,
        ),
      ];
      for (final ende in wege) {
        var p = testProfil();
        for (final (s, soll) in [(1, 1), (0, 1), (2, 2), (2, 2), (-1, 2)]) {
          p = ende(p, s);
          expect(p.schaefchenLevel[6], soll, reason: 's = $s');
          expect(p.mutSterne, 3 + soll);
        }
        expect(p.schaefchenLevel.where((x) => x > 0), hasLength(1));
      }
    });

    test('LA-68 und Test für tester 2, 3: Level 7 mit 2, dann 2, dann 1 '
        'Schäfchen, über den Speicher', () async {
      final repo = InMemoryProfilRepository({_key: jsonEncode(_schema4())});
      final v = ProfilVerwaltung(repo, jetzt: () => _jetzt);
      await v.laden();
      final vorher = v.profil(1)!;
      expect(vorher.sterneLevel[6], 4);
      expect(vorher.fundeLevel[6], 1);
      for (final s in [2, 2, 1]) {
        await v.levelEnde(1, 7, 4, null, funde: 1, schaefchen: s);
        final p = gespeicherteProfile(repo).first;
        expect(p.mutSterne, vorher.mutSterne + 2, reason: 's = $s');
        expect(p.schaefchenLevel[6], 2);
      }
      // Der andere Weg speichert sie auch, das zweite Profil bleibt unberührt.
      await v.levelGeschafft(1, 3, 0, schaefchen: 1);
      final p = gespeicherteProfile(repo);
      expect(p.first.schaefchenLevel[2], 1);
      expect(p.last.schaefchenLevel, _nullen);
    });

    test('LevelEnde trägt die Schäfchen (0–2)', () {
      for (final (s, soll) in [(null, 0), (0, 0), (2, 2), (7, 2), (-1, 0)]) {
        final e = s == null
            ? LevelEnde.starte(
                level: 7,
                sterne: 2,
                angebot: const [],
                letztesLevel: false,
              )
            : LevelEnde.starte(
                level: 7,
                sterne: 2,
                schaefchen: s,
                angebot: const [],
                letztesLevel: false,
              );
        expect(e.schaefchen, soll);
      }
    });

    test('„Nochmal träumen“ behält Schäfchen und Zähler', () async {
      final p = testProfil(naechstesLevel: 16).copyWith(
        schaefchenLevel: [0, 0, 1, 1, 0, 1, 2],
        laterneHinweise: 1,
        schafHinweise: 2,
        versteckHinweise: 3,
      );
      final repo = repoMit([p]);
      final v = ProfilVerwaltung(repo, jetzt: () => _jetzt);
      await v.laden();
      await v.nochmalTraeumen(1);
      final neu = gespeicherteProfile(repo).single;
      expect(neu.naechstesLevel, 1);
      expect(neu.schaefchenLevel, p.schaefchenLevel);
      expect(neu.mutSterne, p.mutSterne);
      for (final f in _zaehler) {
        expect(neu.toJson()[f], p.toJson()[f], reason: f);
      }
    });
  });

  test(
    'Hinweis-Zähler: jeder Weg speichert nur sein Feld, nie weniger',
    () async {
      final repo = repoMit([testProfil()]);
      final v = ProfilVerwaltung(repo, jetzt: () => _jetzt);
      await v.laden();
      final wege = [
        v.laterneHinweisGezaehlt,
        v.schafHinweisGezaehlt,
        v.versteckHinweisGezaehlt,
      ];
      List<Object?> stand() {
        final j = gespeicherteProfile(repo).single.toJson();
        return [for (final f in _zaehler) j[f]];
      }

      final soll = <Object?>[0, 0, 0];
      for (final (i, weg) in wege.indexed) {
        await weg(1, i + 2);
        soll[i] = i + 2;
        expect(stand(), soll);
        await weg(1, 1);
        expect(stand(), soll, reason: 'nie weniger');
      }
      expect(gespeicherteProfile(repo).single.torHinweise, 0);
    },
  );
}
