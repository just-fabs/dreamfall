import 'package:dreamfall/audio/voice_lines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sprechtexte: 239 IDs, jede mit Anzeigetext, Aliase zeigen auf IDs', () {
    expect(voiceLineText.length, 239);
    expect(voiceLineText.keys.toSet().length, 239);
    for (final entry in voiceLineText.entries) {
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
    }
    for (final entry in voiceFileAlias.entries) {
      expect(voiceLineText.containsKey(entry.key), isTrue);
      expect(voiceLineText.containsKey(entry.value), isTrue);
      expect(voiceFileAlias.containsKey(entry.value), isFalse);
    }
    // 239 IDs minus 1 geteilte Datei = 238 Clips (210 bisher, davon 4 aus
    // Stufe 2d und 2 aus Stufe 3d, plus 17 aus Minispiele 2: 16 Erklärzeilen
    // der vier neuen Spiele und schatten_aha, plus 11 aus den Aufgaben im
    // Labyrinth).
    expect(voiceLineText.length - voiceFileAlias.length, 238);
  });

  test('Konstanten stimmen mit Map überein', () {
    expect(voiceLineText[VoiceLine.profilTitel], 'Wer träumt?\nTippe auf dein Bild.');
    expect(voiceLineText[VoiceLine.nameDein], 'Dein Monsterchen');
    expect(voiceFileAlias[VoiceLine.mgLogikS1], VoiceLine.mgLogikS0);
  });
}
