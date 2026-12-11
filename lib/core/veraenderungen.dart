import 'package:dreamfall/audio/voice_lines.dart';

/// Eine Zwischensequenz „Grummel verändert sich“ (ux-spec 4.5).
/// Die Texte stehen wörtlich in `voiceLineText` (ux-spec 6.5.8).
class Veraenderung {
  const Veraenderung({
    required this.nummer,
    required this.nachLevel,
    required this.banderole,
    required this.titel,
    required this.texte,
    required this.stufe,
  });

  /// 1–7 sind die Zwischensequenzen, 8 ist der Traumwächter im Finale.
  final int nummer;

  /// Auslöser: nach diesem Level (4.5).
  final int nachLevel;

  /// Banderole, ≤ 14 Zeichen.
  final String banderole;

  /// Name der Veränderung (Mut-Buch, Übersicht).
  final String titel;

  /// Sprech-IDs der Bilder (2, bei Veränderung 4 drei).
  final List<String> texte;

  /// Entwicklungsstufe, die danach sichtbar ist.
  final int stufe;

  /// Anzeige-Texte je Bild.
  List<String> get zeilen => [for (final id in texte) voiceLineText[id] ?? ''];

  int get bilder => texte.length;
}

/// Die 7 Zwischensequenzen in Reihenfolge (4.5). Veränderung 8 ist das
/// Finale (4.7) und steht deshalb nicht hier.
const veraenderungen = <Veraenderung>[
  Veraenderung(
    nummer: 1,
    nachLevel: 2,
    banderole: 'Ein Lächeln!',
    titel: 'Rundes Lächeln',
    texte: ['grummel_1a', 'grummel_1b'],
    stufe: 1,
  ),
  Veraenderung(
    nummer: 2,
    nachLevel: 4,
    banderole: 'Eine Schleife!',
    titel: 'Schleife am Ohr',
    texte: ['grummel_2a', 'grummel_2b'],
    stufe: 2,
  ),
  Veraenderung(
    nummer: 3,
    nachLevel: 6,
    banderole: 'Er winkt!',
    titel: 'Er winkt',
    texte: ['grummel_3a', 'grummel_3b'],
    stufe: 3,
  ),
  Veraenderung(
    nummer: 4,
    nachLevel: 8,
    banderole: 'Mutiger Blick',
    titel: 'Mutiger Blick',
    texte: ['grummel_4a', 'grummel_4b', 'grummel_4c'],
    stufe: 4,
  ),
  Veraenderung(
    nummer: 5,
    nachLevel: 10,
    banderole: 'Hand in Hand',
    titel: 'Hand in Hand',
    texte: ['grummel_5a', 'grummel_5b'],
    stufe: 5,
  ),
  Veraenderung(
    nummer: 6,
    nachLevel: 12,
    banderole: 'Zipfelmütze!',
    titel: 'Zipfelmütze',
    texte: ['grummel_6a', 'grummel_6b'],
    stufe: 6,
  ),
  Veraenderung(
    nummer: 7,
    nachLevel: 14,
    banderole: 'Sternenstaub!',
    titel: 'Sternenstaub',
    texte: ['grummel_7a', 'grummel_7b'],
    stufe: 7,
  ),
];

/// Veränderung 8: der Traumwächter (Finale, 4.7).
const traumwaechterVeraenderung = Veraenderung(
  nummer: 8,
  nachLevel: 16,
  banderole: 'Traumwächter!',
  titel: 'Traumwächter',
  texte: ['finale_4'],
  stufe: 8,
);

/// Zwischensequenz nach [level] oder `null` (4.5: nach 2, 4, 6, 8, 10, 12,
/// 14; nach Level 16 kommt das Finale).
Veraenderung? veraenderungNachLevel(int level) {
  for (final v in veraenderungen) {
    if (v.nachLevel == level) return v;
  }
  return null;
}

/// Alle 8 Veränderungen in Reihenfolge (7 Zwischensequenzen + Finale).
List<Veraenderung> get alleVeraenderungen => [
  ...veraenderungen,
  traumwaechterVeraenderung,
];

/// Banderole der Zwischensequenzen, sobald Grummel Traumwächter ist.
const finaleBanderole = 'Traumwächter!';

/// Finale nach Level 16: 6 Bilder (4.7).
const finaleTexte = [
  'finale_1',
  'finale_2',
  'finale_3',
  'finale_4',
  'finale_5',
  'finale_6',
];

/// Abspann: 6 Bilder, das letzte ist die Schlusskarte (4.8).
const abspannTexte = [
  'abspann_1',
  'abspann_2a',
  'abspann_2b',
  'abspann_3',
  'abspann_4',
  'abspann_5',
];

/// Text zu einer Sprech-ID (leer, wenn unbekannt).
String storyText(String id) => voiceLineText[id] ?? '';
