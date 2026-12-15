// GENERIERT von tool/make_descriptions.py — nicht von Hand ändern.
// Quelle: tool/voice_lines.tsv (aus docs/ux-spec.md 6.4), Review R1-05.
import 'package:dreamfall/minigames/puzzle.dart';

/// Erklärung vor jedem Minigame: höchstens 4 Zeilen à 20 Zeichen
/// (Zeilenbudget für „Press Start 2P“, ux-spec 2.4).
String minigameIntro(MinigameType type, int stufe) => switch (type) {
  MinigameType.rechnen => switch (stufe) {
      0 => 'Zähle die Monde und\ndie Sterne zusammen.\nTippe auf die Zahl!',
      1 => 'Plus zählt zusammen.\nMinus nimmt weg.\nTippe auf die Zahl!',
      2 => 'Rechne die Aufgabe\nim Kopf aus. Tippe\nauf die Zahl!',
      _ => 'Rechne die Aufgabe\nim Kopf aus. Tippe\nauf die Zahl!',
    },
  MinigameType.lichterAus => switch (stufe) {
      0 => 'Tippe einen Stern\nan: Er und seine\nNachbarn wechseln.\nAlle ins Bett!',
      1 => 'Tippe einen Stern!\nEr und die Sterne\ndaneben wechseln.\nAlle ins Bett!',
      2 => 'Ganz viele Sterne!\nDenk nach, bevor\ndu tippst. Bring\nalle ins Bett!',
      _ => 'Ganz viele Sterne!\nDenk nach, bevor\ndu tippst. Bring\nalle ins Bett!',
    },
  MinigameType.wasKommt => switch (stufe) {
      0 => 'Schau dir die Reihe\ngut an. Welches\nBild kommt als\nNächstes?',
      1 => 'Die Reihe hat ein\nMuster. Finde es!\nWelches Bild kommt\nals Nächstes?',
      2 => 'Knifflig! Finde das\nMuster in der Reihe.\nWas kommt als\nNächstes?',
      _ => 'Knifflig! Finde das\nMuster in der Reihe.\nWas kommt als\nNächstes?',
    },
  MinigameType.spieluhr => switch (stufe) {
      0 => 'Hör gut zu. Schau,\nwelche Tasten\nleuchten. Spiel die\nMelodie nach!',
      1 => 'Die Melodie ist\nlänger. Hör gut zu\nund spiel sie\ndann nach!',
      2 => 'Noch mehr Töne!\nMerk dir die\nReihenfolge und\nspiel sie nach!',
      _ => 'Noch mehr Töne!\nMerk dir die\nReihenfolge und\nspiel sie nach!',
    },
  MinigameType.wortraten => switch (stufe) {
      0 => 'Das Bild verrät das\nWort. Der erste\nBuchstabe ist da.\nTippe den Rest!',
      1 => 'Das Bild verrät das\nWort. Falscher\nBuchstabe: eine\nKerze geht aus.',
      2 => 'Errate das Wort!\nTippe Buchstaben.\nFalsch: eine Kerze\ngeht aus.',
      _ => 'Errate das Wort!\nTippe Buchstaben.\nFalsch: eine Kerze\ngeht aus.',
    },
  MinigameType.codeKnacker => switch (stufe) {
      0 => 'Drei Steine sind\nversteckt. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
      1 => 'Vier Steine sind\nversteckt. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
      2 => 'Knifflig! Mehr\nFarben. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
      _ => 'Knifflig! Mehr\nFarben. Schwarz:\nalles richtig. Weiß:\nnur die Farbe.',
    },
  MinigameType.sudoku => switch (stufe) {
      0 => 'Jedes Bild darf in\njeder Reihe, Spalte\nund Kasten nur\neinmal sein.',
      1 => 'Fülle die Lücken.\nJedes Bild nur\neinmal pro Reihe,\nSpalte und Kasten.',
      2 => 'Sechs Bilder! Jedes\nnur einmal pro\nReihe, Spalte und\nKasten.',
      _ => 'Sechs Bilder! Jedes\nnur einmal pro\nReihe, Spalte und\nKasten.',
    },
  MinigameType.logik => switch (stufe) {
      0 => 'Schau die Hinweise:\n= wohnt dort,\n≠ wohnt nicht dort.\nTippe das Haus!',
      1 => 'Schau die Hinweise:\n= wohnt dort,\n≠ wohnt nicht dort.\nTippe das Haus!',
      2 => 'Vier Freunde, vier\nHäuser! Schau die\nHinweise: = wohnt\ndort, ≠ nicht dort.',
      _ => 'Vier Freunde, vier\nHäuser! Schau die\nHinweise: = wohnt\ndort, ≠ nicht dort.',
    },
  MinigameType.schiebepuzzle => switch (stufe) {
      0 => 'Schiebe die Teile.\nMach das Bild\nwieder ganz!\nTippe ein Teil an.',
      1 => 'Schiebe die Teile\nin die Lücke, bis\ndas Bild wieder\nganz ist.',
      2 => 'Knifflig! Denk ein\npaar Züge voraus\nund leg das Bild\nwieder ganz.',
      _ => 'Knifflig! Denk ein\npaar Züge voraus\nund leg das Bild\nwieder ganz.',
    },
  MinigameType.rohre => switch (stufe) {
      0 => 'Dreh die Rohre mit\nTippen. Der Strom\nsoll vom Mond ins\nGlas fließen.',
      1 => 'Tippe ein Rohr: es\ndreht sich. Verbinde\nMond und Glas. Nicht\nalle Rohre helfen.',
      2 => 'Viele Rohre! Finde\nden Weg vom Mond\nins Glas. Manche\nRohre sind Umwege.',
      _ => 'Viele Rohre! Finde\nden Weg vom Mond\nins Glas. Manche\nRohre sind Umwege.',
    },
  MinigameType.waage => switch (stufe) {
      0 => 'Die Waage hängt\nschief. Zähle die\nPunkte: Welches\nGewicht fehlt?',
      1 => 'Rechne aus: Welches\nGewicht fehlt, damit\ndie Waage gerade\nhängt?',
      2 => 'Beide Seiten müssen\ngleich viel wiegen.\nRechne und tippe das\nfehlende Gewicht!',
      _ => 'Beide Seiten müssen\ngleich viel wiegen.\nRechne und tippe das\nfehlende Gewicht!',
    },
  MinigameType.memory => switch (stufe) {
      0 => 'Dreh zwei Karten um.\nGleiche Bilder\nsind ein Paar.\nFinde alle!',
      1 => 'Merk dir, wo die\nBilder liegen. Finde\nalle Paare, ehe die\nZeit um ist.',
      2 => 'Viele Karten und\nähnliche Bilder.\nSchau genau hin und\nfinde alle Paare!',
      _ => 'Viele Karten und\nähnliche Bilder.\nSchau genau hin und\nfinde alle Paare!',
    },
  MinigameType.schatten => switch (stufe) {
      0 => 'Wer macht den\nSchatten? Tippe\nauf das Bild!',
      1 => 'Ein Schatten an der\nWand! Wer macht\nihn? Tippe das\nBild an.',
      2 => 'Der Schatten kann\ngedreht sein, oder\nzwei Dinge machen\nihn. Schau genau!',
      _ => 'Der Schatten kann\ngedreht sein, oder\nzwei Dinge machen\nihn. Schau genau!',
    },
  MinigameType.spiegel => switch (stufe) {
      0 => 'Der Teich spiegelt\ndas Bild. Tippe die\nFelder im Wasser!',
      1 => 'Oben ist das Bild,\nunten der Teich.\nMach das Spiegel-\nbild im Wasser!',
      2 => 'Spiegle das Bild!\nNoch mal tippen:\nAus dem Stern wird\nein Mond.',
      _ => 'Spiegle das Bild!\nNoch mal tippen:\nAus dem Stern wird\nein Mond.',
    },
  MinigameType.sternbild => switch (stufe) {
      0 => 'Tippe die Sterne:\nerst einen Punkt,\ndann zwei, dann\ndrei …',
      1 => 'Tippe die Sterne\nvon 1 an der Reihe\nnach. Dann siehst\ndu ein Bild!',
      2 => 'Welche Zahl kommt\nals Nächstes? Mal\nin Zweier-Schritten,\nmal rückwärts!',
      _ => 'Welche Zahl kommt\nals Nächstes? Mal\nin Zweier-Schritten,\nmal rückwärts!',
    },
  MinigameType.wasPasstNicht => switch (stufe) {
      0 => 'Ein Bild passt\nnicht dazu. Tippe\nes an!',
      1 => 'Schau genau: Ein\nBild ist anders.\nTippe es an!',
      2 => 'Eins ist anders:\nArt, Richtung, Zahl\noder Größe. Welches\npasst nicht?',
      _ => 'Eins ist anders:\nArt, Richtung, Zahl\noder Größe. Welches\npasst nicht?',
    },
};
