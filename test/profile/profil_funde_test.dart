import 'dart:convert';

import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/profile_rig.dart';

/// Ein Profil, wie es 1.5.0 (Schema 2) geschrieben hat: ohne `fundeLevel`
/// und `torHinweise`.
Map<String, Object?> _altesJson({List<int>? sterne}) {
  final j = testProfil(
    naechstesLevel: 3,
    sterne: sterne ?? [4, 3, ...List.filled(14, 0)],
  ).toJson();
  j.remove('fundeLevel');
  j.remove('torHinweise');
  return j;
}

String _text(Map<String, Object?> profil, {int schema = 2}) =>
    jsonEncode({
      'schemaVersion': schema,
      'profile': [profil],
    });

void main() {
  final jetzt = DateTime.utc(2026, 12, 1, 12);

  group('Profil: fundeLevel und torHinweise (Schema 3)', () {
    test('Schema ist 4, Defaults sind 0', () {
      expect(profilSchemaVersion, 4);
      final p = testProfil();
      expect(p.fundeLevel, List.filled(16, 0));
      expect(p.torHinweise, 0);
      expect(p.mutSterne, 0);
    });

    test('werden gespeichert und wieder gelesen', () {
      final f = [2, 1, ...List.filled(14, 0)];
      final p = Profil(
        slot: 1,
        angelegtAm: jetzt,
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
        fundeLevel: f,
        torHinweise: 3,
      );
      final j = p.toJson();
      expect(j['fundeLevel'], f);
      expect(j['torHinweise'], 3);
      final zurueck = Profil.fromJson(jsonDecode(jsonEncode(j)));
      expect(zurueck.fundeLevel, f);
      expect(zurueck.torHinweise, 3);
    });

    test('Migration ergänzt nur die Defaults', () {
      final alt = _altesJson();
      final p = Profil.fromJson(alt, schema: 2);
      expect(p.fundeLevel, List.filled(16, 0));
      expect(p.torHinweise, 0);
      final ref = testProfil(
        naechstesLevel: 3,
        sterne: [4, 3, ...List.filled(14, 0)],
      );
      expect(p.sterneLevel, ref.sterneLevel);
      expect(p.naechstesLevel, ref.naechstesLevel);
      expect(p.itemBestand.items, ref.itemBestand.items);
      expect(p.hilfen, ref.hilfen);
    });

    test('Werte außerhalb des Bereichs werden begrenzt, ohne Absturz', () {
      final j = testProfil().toJson()
        ..['fundeLevel'] = [
          5,
          -3,
          2,
          1,
          'x',
          null,
          1.5,
          99,
          ...List.filled(8, 0),
        ]
        ..['torHinweise'] = -7;
      final p = Profil.fromJson(j);
      expect(p.fundeLevel.length, 16);
      expect(p.fundeLevel.take(8), [2, 0, 2, 1, 0, 0, 0, 2]);
      expect(p.torHinweise, 0);
      expect(
        Profil.fromJson(
          testProfil().toJson()..['torHinweise'] = 12,
        ).torHinweise,
        12,
      );
      for (final kaputt in <Object?>['x', null, 2.5, true]) {
        final k = testProfil().toJson()
          ..['fundeLevel'] = kaputt
          ..['torHinweise'] = kaputt;
        final q = Profil.fromJson(k);
        expect(q.fundeLevel, List.filled(16, 0), reason: '$kaputt');
        expect(q.torHinweise, 0, reason: '$kaputt');
      }
    });

    test('zu kurze und zu lange Liste: auf 16 gebracht', () {
      final kurz = Profil.fromJson(testProfil().toJson()..['fundeLevel'] = [2]);
      expect(kurz.fundeLevel, [2, ...List.filled(15, 0)]);
      final lang = Profil.fromJson(
        testProfil().toJson()..['fundeLevel'] = List.filled(30, 1),
      );
      expect(lang.fundeLevel, List.filled(16, 1));
    });

    test('Konstruktor begrenzt ebenfalls', () {
      final p = Profil(
        slot: 1,
        angelegtAm: jetzt,
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
        fundeLevel: [7, -1],
      );
      expect(p.fundeLevel, [2, 0, ...List.filled(14, 0)]);
    });

    test('mutSterne = Σ sterneLevel + Σ fundeLevel, höchstens 96', () {
      final p = Profil(
        slot: 1,
        angelegtAm: jetzt,
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
        sterneLevel: [4, 3, ...List.filled(14, 0)],
        fundeLevel: [2, 1, ...List.filled(14, 0)],
      );
      expect(p.mutSterne, 10);
      final voll = Profil(
        slot: 1,
        angelegtAm: jetzt,
        name: 'Mira',
        albtraumName: 'Grummel',
        alter: 6,
        sterneLevel: List.filled(16, 4),
        fundeLevel: List.filled(16, 2),
      );
      expect(voll.mutSterne, 96);
    });

    test('Levelende: fundeLevel[N] = max(alt, f), sterneLevel bleibt 0–4', () {
      var p = testProfil();
      p = p.mitLevelEnde(level: 3, sterne: 4, funde: 1, jetzt: jetzt);
      expect(p.fundeLevel[2], 1);
      p = p.mitLevelEnde(level: 3, sterne: 2, funde: 0, jetzt: jetzt);
      expect(p.fundeLevel[2], 1, reason: 'nie weniger');
      p = p.mitLevelEnde(level: 3, sterne: 9, funde: 2, jetzt: jetzt);
      expect(p.fundeLevel[2], 2);
      expect(p.sterneLevel[2], 4);
      p = p.mitLevelEnde(level: 3, sterne: 0, funde: 9, jetzt: jetzt);
      expect(p.fundeLevel[2], 2, reason: 'auf 2 begrenzt');
      expect(p.mutSterne, 6);
      // Die anderen Level bleiben unberührt.
      expect(p.fundeLevel.where((x) => x > 0).length, 1);
      // Auch der Weg ohne Geschenk.
      final g = testProfil().mitLevelGeschafft(
        level: 5,
        sterne: 1,
        funde: 2,
        jetzt: jetzt,
      );
      expect(g.fundeLevel[4], 2);
    });

    test('Levelende ohne Angabe lässt fundeLevel unverändert', () {
      final p = testProfil().mitLevelEnde(level: 1, sterne: 3, jetzt: jetzt);
      expect(p.fundeLevel, List.filled(16, 0));
      expect(p.sterneLevel[0], 3);
    });

    test('LevelEnde trägt die Funde (0–2)', () {
      final e = LevelEnde.starte(
        level: 1,
        sterne: 2,
        funde: 2,
        angebot: const [],
        letztesLevel: false,
        geschenk: false,
      );
      expect(e.funde, 2);
      expect(
        LevelEnde.starte(
          level: 1,
          sterne: 2,
          angebot: const [],
          letztesLevel: false,
        ).funde,
        0,
      );
      expect(
        LevelEnde.starte(
          level: 1,
          sterne: 2,
          funde: 7,
          angebot: const [],
          letztesLevel: false,
        ).funde,
        2,
      );
    });
  });

  group('L2-23 und „Test für tester“ (9.7)', () {
    test('Schema-2-Datei: gleiche Summe, Level 1 zweimal, über den Speicher',
        () async {
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: _text(_altesJson()),
      });
      final v = ProfilVerwaltung(repo, jetzt: () => jetzt);
      await v.laden();
      final slot = v.profile.single.slot;
      expect(v.profile.single.mutSterne, 7, reason: '4 + 3, unverändert');
      // Nach dem Start steht die Datei im aktuellen Schema (4).
      final roh = jsonDecode(
        repo.store.daten[KeyValueProfilRepository.profileKey]!,
      );
      expect(roh['schemaVersion'], 4);
      expect(roh['profile'][0]['fundeLevel'], List.filled(16, 0));
      expect(roh['profile'][0]['torHinweise'], 0);

      await v.levelEnde(slot, 1, 4, null, funde: 2);
      expect(v.profile.single.mutSterne, 9, reason: 'Level 1 mit 2 Funden: +2');
      await v.levelEnde(slot, 1, 4, null, funde: 1);
      expect(v.profile.single.mutSterne, 9, reason: 'noch einmal mit 1: gleich');

      final gespeichert = KeyValueProfilRepository.profileAusText(
        repo.store.daten[KeyValueProfilRepository.profileKey]!,
      ).single;
      expect(gespeichert.mutSterne, 9);
      expect(gespeichert.fundeLevel[0], 2);
      expect(gespeichert.sterneLevel.take(2), [4, 3]);
    });

    test('„Nochmal träumen“ lässt fundeLevel stehen', () {
      final p = testProfil(
        naechstesLevel: 16,
        sterne: List.filled(16, 1),
      ).mitLevelEnde(level: 2, sterne: 1, funde: 2, jetzt: jetzt);
      final neu = p.copyWith(reisen: p.reisen + 1, naechstesLevel: 1);
      expect(neu.fundeLevel, p.fundeLevel);
      expect(neu.torHinweise, p.torHinweise);
    });
  });
}
