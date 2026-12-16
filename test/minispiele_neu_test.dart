import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/descriptions.dart';
import 'package:dreamfall/minigames/erklaerung_kurz.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// „Minispiele 2“, Karte 1/7: Die vier neuen Spiele sind angelegt (Enum,
/// Texte, Zeitlimits, Sprachdateien); ziehbar sind ab Karte 7/7 Schattenbilder
/// und Was passt nicht?.
const _neu = [
  MinigameType.schatten,
  MinigameType.spiegel,
  MinigameType.sternbild,
  MinigameType.wasPasstNicht,
];

const _alt = [
  MinigameType.rechnen,
  MinigameType.lichterAus,
  MinigameType.wasKommt,
  MinigameType.spieluhr,
  MinigameType.wortraten,
  MinigameType.codeKnacker,
  MinigameType.sudoku,
  MinigameType.logik,
  MinigameType.schiebepuzzle,
  MinigameType.rohre,
  MinigameType.waage,
  MinigameType.memory,
];

void main() {
  test('Enum: vier neue Werte hinten, in Spec-Reihenfolge, mit Namen', () {
    expect(MinigameType.values.length, 16);
    expect(MinigameType.values.sublist(0, 12), _alt);
    expect(MinigameType.values.sublist(12), _neu);
    expect(_neu.map((t) => t.label), [
      'Schattenbilder',
      'Spiegelbild',
      'Sternbild',
      'Was passt nicht?',
    ]);
  });

  group('Topf', () {
    test('neueSpieleImTopf: seit Teil 2, Schritt 2 Schattenbilder, '
        'Spiegelbild und Was passt nicht? (Sternbild noch nicht)', () {
      expect(neueSpieleImTopf, [
        MinigameType.schatten,
        MinigameType.spiegel,
        MinigameType.wasPasstNicht,
      ]);
      expect(topfMinigames, [
        ...planReihenfolge,
        MinigameType.schatten,
        MinigameType.spiegel,
        MinigameType.wasPasstNicht,
      ]);
    });

    test('Schattenbilder, Spiegelbild und Was passt nicht? sind im Topf '
        'jedes Alters, Sternbild nie (auch nicht im Level-Plan 1–16)', () {
      const drin = [
        MinigameType.schatten,
        MinigameType.spiegel,
        MinigameType.wasPasstNicht,
      ];
      final ohne = _neu.where((t) => !drin.contains(t));
      for (var alter = 4; alter <= 9; alter++) {
        final topf = minigamesFuerAlter(alter);
        expect(topf.length, anyOf(13, 14, 15), reason: 'Alter $alter');
        for (final t in drin) {
          expect(topf, contains(t), reason: 'Alter $alter');
        }
        for (final t in ohne) {
          expect(topf, isNot(contains(t)), reason: 'Alter $alter: $t');
        }
        final gezogen = {for (final t in drin) t: 0};
        for (var level = 1; level <= 16; level++) {
          for (final t in LevelPlan.typesForLevel(level, 2, alter: alter)) {
            expect(ohne, isNot(contains(t)), reason: 'L$level, Alter $alter');
            if (gezogen.containsKey(t)) gezogen[t] = gezogen[t]! + 1;
          }
        }
        for (final e in gezogen.entries) {
          expect(
            e.value,
            greaterThanOrEqualTo(1),
            reason: 'Alter $alter: ${e.key.name} kommt vor',
          );
        }
      }
    });

    test(
      'jedes Spiel des Topfs lässt sich für jedes Alter und Rang erzeugen',
      () {
        for (var alter = 4; alter <= 9; alter++) {
          for (final t in minigamesFuerAlter(alter)) {
            for (var rang = 0; rang < rangAnzahl; rang++) {
              expect(createPuzzle(t, rang, Random(1)).type, t);
            }
          }
        }
      },
    );

    test('Sternbild: Logik gebaut (Teil 2, Schritt 3), Oberfläche noch nicht '
        '→ createPuzzle liefert ein Rätsel, steht aber nicht im Topf', () {
      final draussen = _neu.where((t) => !neueSpieleImTopf.contains(t));
      expect(draussen, [MinigameType.sternbild]);
      for (var rang = 0; rang < rangAnzahl; rang++) {
        expect(
          createPuzzle(MinigameType.sternbild, rang, Random(1)).type,
          MinigameType.sternbild,
        );
      }
      expect(topfMinigames, isNot(contains(MinigameType.sternbild)));
    });
  });

  group('Zeitlimits (feste Werte aus ux-spec 10.5)', () {
    const erwartet = {
      MinigameType.schatten: [30.0, 32.0, 36.0, 40.0, 45.0, 50.0, 60.0],
      MinigameType.spiegel: [25.0, 30.0, 35.0, 45.0, 55.0, 70.0, 85.0],
      MinigameType.sternbild: [20.0, 25.0, 30.0, 40.0, 50.0, 55.0, 65.0],
      MinigameType.wasPasstNicht: [30.0, 32.0, 36.0, 40.0, 45.0, 50.0, 60.0],
    };

    test('je Spiel und Rang R0–R6', () {
      const b = Balancing();
      for (final e in erwartet.entries) {
        for (var rang = 0; rang <= 6; rang++) {
          expect(
            b.puzzleSecondsFor(e.key, rang),
            e.value[rang],
            reason: '${e.key.name} R$rang',
          );
        }
        expect(Balancing.minigameSeconds[e.key], e.value);
      }
    });

    test('Startrang aus dem Alter: 4 → R0 … 9 → R5, kein Mindestalter', () {
      for (final t in _neu) {
        for (var alter = 4; alter <= 9; alter++) {
          expect(startRang(t, alter), alter - 4, reason: '${t.name} $alter');
        }
      }
    });
  });

  group('Texte und Sprachdateien', () {
    final namen = {
      MinigameType.schatten: 'schatten',
      MinigameType.spiegel: 'spiegel',
      MinigameType.sternbild: 'sternbild',
      MinigameType.wasPasstNicht: 'wasPasstNicht',
    };
    final ids = [
      for (final n in namen.values) ...[
        'mg_${n}_s0',
        'mg_${n}_s1',
        'mg_${n}_s2',
        'mg_${n}_kurz',
      ],
      'schatten_aha',
    ];

    // Sprechtext-Spalte der TSV (leer = Anzeigetext ohne Umbrüche).
    final tsv = <String, List<String>>{};
    for (final z in File('tool/voice_lines.tsv').readAsLinesSync().skip(1)) {
      final s = z.split('\t');
      tsv[s[0]] = s;
    }

    test('17 Zeilen: Text, Sprechtext und Datei', () {
      expect(ids.length, 17);
      for (final id in ids) {
        expect(voiceLineText[id], isNotNull, reason: id);
        expect(tsv[id], isNotNull, reason: '$id fehlt in der TSV');
        final sprech = tsv[id]![2].isEmpty
            ? tsv[id]![1].replaceAll(' / ', ' ')
            : tsv[id]![2];
        expect(sprech.trim(), isNotEmpty, reason: id);
        expect(tsv[id]![3], isEmpty, reason: '$id teilt keine Datei');
        final datei = File('assets/voice/$id.mp3');
        expect(datei.existsSync(), isTrue, reason: id);
        expect(datei.lengthSync(), greaterThan(1000), reason: id);
      }
    });

    test('höchstens 4 Zeilen zu 20 Zeichen je Anzeigetext', () {
      for (final id in ids) {
        // Quelle (TSV) und erzeugte Dart-Datei zählen beide.
        expect(
          voiceLineText[id],
          tsv[id]![1].split(' / ').join('\n'),
          reason: '$id: voice_lines.dart ist nicht aus der TSV erzeugt',
        );
        final zeilen = voiceLineText[id]!.split('\n');
        expect(zeilen.length, inInclusiveRange(1, 4), reason: id);
        for (final z in zeilen) {
          expect(z.length, lessThanOrEqualTo(20), reason: '$id: „$z“');
        }
      }
    });

    test('Zuordnung Spiel/Stufe → ID, Lang- und Kurztext stimmen', () {
      for (final e in namen.entries) {
        for (var s = 0; s < 3; s++) {
          final id = Sprache.minigameId(e.key, s);
          expect(id, 'mg_${e.value}_s$s');
          expect(minigameIntro(e.key, s), voiceLineText[id], reason: id);
        }
        final kurz = Sprache.minigameId(e.key, 0, kurz: true);
        expect(kurz, 'mg_${e.value}_kurz');
        expect(minigameKurz(e.key), voiceLineText[kurz], reason: kurz);
      }
      expect(VoiceLine.schattenAha, 'schatten_aha');
    });

    test(
      'wörtlich aus Tabelle 10.6 (Stichprobe der Umbrüche und Sprechtexte)',
      () {
        expect(
          voiceLineText['mg_schatten_s0'],
          'Wer macht den\nSchatten? Tippe\nauf das Bild!',
        );
        expect(
          voiceLineText['mg_spiegel_s1'],
          'Oben ist das Bild,\nunten der Teich.\nMach das Spiegel-\nbild im Wasser!',
        );
        expect(
          tsv['mg_spiegel_s1']![2],
          'Oben ist das Bild, unten der Teich. Mach das Spiegelbild im Wasser!',
        );
        expect(
          tsv['mg_sternbild_s2']![2],
          'Welche Zahl kommt als Nächstes? Mal in Zweierschritten, mal rückwärts!',
        );
        expect(voiceLineText['mg_wasPasstNicht_kurz'], 'Was passt nicht?');
        expect(
          voiceLineText['schatten_aha'],
          'Siehst du? Es war\nnur ein Schatten!',
        );
      },
    );
  });

  group('Altes Profil (12 Einträge)', () {
    test(
      'lädt, die 12 alten Ränge und Zähler bleiben, neue bekommen Startrang/0',
      () {
        final basis = testProfil(alter: 8);
        final alt =
            jsonDecode(jsonEncode(basis.toJson())) as Map<String, Object?>;
        final schw = alt['schwierigkeit']! as Map;
        final erkl = alt['erklaerungen']! as Map;
        for (final t in _neu) {
          schw.remove(t.name);
          erkl.remove(t.name);
        }
        // Ungewöhnliche Werte, damit Verwechslungen auffallen.
        for (var i = 0; i < _alt.length; i++) {
          schw[_alt[i].name] = i % 7;
          erkl[_alt[i].name] = i + 1;
        }
        expect(schw.length, 12);
        expect(erkl.length, 12);

        final p = Profil.fromJson(alt);
        for (var i = 0; i < _alt.length; i++) {
          expect(p.schwierigkeit[_alt[i]], i % 7, reason: _alt[i].name);
          expect(p.erklaerungen[_alt[i]], i + 1, reason: _alt[i].name);
        }
        for (final t in _neu) {
          expect(p.schwierigkeit[t], startRang(t, 8), reason: t.name);
          expect(p.erklaerungen[t], 0, reason: t.name);
        }
        expect(p.schwierigkeit.length, 16);
        expect(p.erklaerungen.length, 16);
        expect(profilSchemaVersion, 4);
      },
    );
  });
}
