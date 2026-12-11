import 'package:dreamfall/audio/voice_lines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Sprechtexte: 211 IDs, jede mit Anzeigetext, Aliase zeigen auf IDs', () {
    expect(voiceLineText.length, 211);
    expect(voiceLineText.keys.toSet().length, 211);
    for (final entry in voiceLineText.entries) {
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
    }
    for (final entry in voiceFileAlias.entries) {
      expect(voiceLineText.containsKey(entry.key), isTrue);
      expect(voiceLineText.containsKey(entry.value), isTrue);
      expect(voiceFileAlias.containsKey(entry.value), isFalse);
    }
    // 211 IDs minus 1 geteilte Datei = 210 Clips (204 bisher plus 4 aus
    // Stufe 2d: sterne_5, sterne_6, sterne_gefunden_1, sterne_gefunden_2 und
    // 2 aus Stufe 3d: level_tor_zu, level_tor_auf).
    expect(voiceLineText.length - voiceFileAlias.length, 210);
  });

  test('Konstanten stimmen mit Map überein', () {
    expect(voiceLineText[VoiceLine.profilTitel], 'Wer träumt?\nTippe auf dein Bild.');
    expect(voiceLineText[VoiceLine.nameDein], 'Dein Monsterchen');
    expect(voiceFileAlias[VoiceLine.mgLogikS1], VoiceLine.mgLogikS0);
  });
}
