import 'dart:io';

import 'package:dreamfall/audio/voice_lines.dart';
import 'package:flutter_test/flutter_test.dart';

/// Begriff (ux-spec 8.3.3/8.3.4): „Albtraum“ und alle Ableitungen
/// verschwinden aus **allen** Anzeige- und Sprechtexten. Entwickler-
/// Bezeichner (`albtraumName`, JSON-Schlüssel) bleiben ausdrücklich.
void main() {
  final albtraum = RegExp('albtr', caseSensitive: false);

  /// Zeichenketten-Literale, in denen der Begriff als Bezeichner/Schlüssel
  /// stehen bleibt (8.3.3, letzte Zeile der Tabelle).
  const erlaubteLiterale = {'albtraumName', 'albtraum-feld'};

  List<File> dartDateien(String ordner) => Directory(ordner)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('kein „Albtraum“ in Sprech-/Anzeigetexten (voiceLineText)', () {
    final treffer = [
      for (final e in voiceLineText.entries)
        if (albtraum.hasMatch(e.value)) '${e.key}: ${e.value}',
    ];
    expect(treffer, isEmpty);
  });

  test('kein „Albtraum“ in tool/voice_lines.tsv (Anzeige- und Sprechtext)', () {
    final zeilen = File('tool/voice_lines.tsv').readAsLinesSync();
    expect(zeilen.where(albtraum.hasMatch), isEmpty);
  });

  test('kein „Albtraum“ in tool/*.py und den Minigame-Beschreibungen', () {
    for (final f in Directory('tool')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.py'))) {
      expect(
        f.readAsLinesSync().where(albtraum.hasMatch),
        isEmpty,
        reason: f.path,
      );
    }
    expect(
      File('lib/minigames/descriptions.dart').readAsStringSync(),
      isNot(contains(albtraum)),
    );
  });

  test('kein „Albtraum“ in String-Literalen und Kommentaren in lib/', () {
    final literal = RegExp(r"""(['"])((?:(?!\1)[^\\\n]|\\.)*)\1""");
    final fehler = <String>[];
    for (final f in dartDateien('lib')) {
      final zeilen = f.readAsLinesSync();
      for (var i = 0; i < zeilen.length; i++) {
        final z = zeilen[i];
        if (!albtraum.hasMatch(z)) continue;
        // Kommentare dürfen den Begriff nicht mehr tragen (8.3.4).
        if (z.trimLeft().startsWith('//')) {
          fehler.add('${f.path}:${i + 1}: Kommentar: $z');
          continue;
        }
        for (final m in literal.allMatches(z)) {
          final inhalt = m.group(2)!;
          if (albtraum.hasMatch(inhalt) && !erlaubteLiterale.contains(inhalt)) {
            fehler.add('${f.path}:${i + 1}: „$inhalt“');
          }
        }
      }
    }
    expect(fehler, isEmpty);
  });

  test('neue Begriffe stehen in den Sprechzeilen (8.3.4)', () {
    expect(voiceLineText[VoiceLine.nameDein], 'Dein Monsterchen');
    expect(
      voiceLineText[VoiceLine.taufeTitel],
      'Dein Schlechte-\nTräume-Monsterchen.\nWie heißt es?\nTippe oder wähle.',
    );
    expect(voiceLineText[VoiceLine.abspann3], startsWith('Aus dem Monsterchen'));
    expect(
      voiceLineText[VoiceLine.grummel1a],
      'Schau mal! Sein\nSchmollmund wird\nganz weich.',
    );
    // Stufe 0 hat keine Zähne mehr, also auch kein Zähnchen-Text.
    expect(
      voiceLineText.values.where((t) => t.contains('Zähn')),
      isEmpty,
      reason: 'Grummel hat in keiner Stufe Zähne (8.3.2)',
    );
    // Spezifizierte Zeilenlänge ≤ 20 Zeichen je Zeile (8.9).
    for (final id in [
      VoiceLine.taufeTitel,
      VoiceLine.abspann3,
      VoiceLine.nameDein,
      VoiceLine.grummel1a,
    ]) {
      for (final z in voiceLineText[id]!.split('\n')) {
        expect(z.length, lessThanOrEqualTo(20), reason: '$id: „$z“');
      }
    }
  });

  test('Eltern-Text „Nebel-Tempo“ statt „Gruselstufe“/„spooky“ (D9)', () {
    final dateien = dartDateien('lib/ui');
    for (final f in dateien) {
      final text = f.readAsStringSync();
      for (final m in RegExp(
        r"""(['"])((?:(?!\1)[^\\\n]|\\.)*)\1""",
      ).allMatches(text)) {
        final inhalt = m.group(2)!;
        expect(
          RegExp('gruselig|spooky', caseSensitive: false).hasMatch(inhalt),
          isFalse,
          reason: '${f.path}: „$inhalt“',
        );
      }
    }
    final eltern = File('lib/ui/profile/eltern_screens.dart').readAsStringSync();
    expect(eltern, contains("'Wie schnell kommt\\nder Nebel?'"));
    for (final s in ['Gemütlich', 'Flott', 'Schnell']) {
      expect(eltern, contains("'$s'"));
    }
    // Der Feldname bleibt (keine Migration nötig).
    expect(
      File('lib/core/profil.dart').readAsStringSync(),
      contains("'gruselstufe'"),
    );
  });
}
