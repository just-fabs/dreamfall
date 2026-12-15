import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Spiegelbild (ux-spec 10.2, Rang-Tabelle 10.5, D28 Nachtrag 4).
///
/// Nur Logik als reines Dart: Rang-Tabelle, Generator, Regeln, Spielzustand.
/// Die Oberfläche (Teich, Ufer, Felder, Welle, Wackeln) kommt in Schritt 2.
///
/// Aufbau: Oben die **Vorlage** (nur ansehen), unten der **Teich** (tippen).
/// Gespiegelt wird immer an der waagerechten Wasserkante: Reihe `r` der
/// Vorlage ist im Teich Reihe `reihen − 1 − r`, die Spalte bleibt. Teich-Reihe
/// 0 liegt also direkt unter dem Ufer. Alle Felder liegen als flache Liste
/// vor (Index = Reihe · Spalten + Spalte, Reihe 0 oben).

// ===========================================================================
// 1. Felder und Rang-Tabelle
// ===========================================================================

/// Zustand eines Feldes. [stern] = Stern-Feld (Gold, Tinte-Stern), [mond] =
/// Mond-Feld (Orange, Tinte-Mondsichel, erst ab R4).
enum SpiegelFeld { leer, stern, mond }

/// Eine Zeile der Rang-Tabelle 10.5.
class SpiegelRang {
  const SpiegelRang({
    required this.spalten,
    required this.reihen,
    required this.felderAn,
    required this.farben,
  });

  /// Raster je Seite, Spalten × Reihen.
  final int spalten;
  final int reihen;

  /// Felder „an“ in der Vorlage.
  final int felderAn;

  /// 1 = nur Stern, 2 = Stern und Mond.
  final int farben;
}

/// Tabelle 10.5, Index = Rang (R0 bis R6). Startwerte, am Kind nicht
/// gemessen (10.12). 5 × 4 ist das größte Raster (D28 Nachtrag 4).
const spiegelRaenge = <SpiegelRang>[
  SpiegelRang(spalten: 3, reihen: 3, felderAn: 2, farben: 1), // R0
  SpiegelRang(spalten: 3, reihen: 3, felderAn: 3, farben: 1), // R1
  SpiegelRang(spalten: 4, reihen: 3, felderAn: 4, farben: 1), // R2
  SpiegelRang(spalten: 4, reihen: 4, felderAn: 5, farben: 1), // R3
  SpiegelRang(spalten: 4, reihen: 4, felderAn: 5, farben: 2), // R4
  SpiegelRang(spalten: 5, reihen: 4, felderAn: 6, farben: 2), // R5
  SpiegelRang(spalten: 5, reihen: 4, felderAn: 8, farben: 2), // R6
];

/// Wie oft der Generator es höchstens versucht, bevor er aufgibt.
const spiegelMaxVersuche = 200;

/// Gewicht eines Feldes für „Mindest-Tipps“ M (10.5): Stern 1, Mond 2 (der
/// Mond braucht zwei Tipps: leer → Stern → Mond).
int spiegelFeldTipps(SpiegelFeld f) => switch (f) {
  SpiegelFeld.leer => 0,
  SpiegelFeld.stern => 1,
  SpiegelFeld.mond => 2,
};

/// Tipp-Zyklus eines Teich-Feldes (10.2 „Bedienung“): R0–R3 leer → Stern →
/// leer, R4–R6 leer → Stern → Mond → leer.
SpiegelFeld spiegelNaechstesFeld(SpiegelFeld f, int farben) => switch (f) {
  SpiegelFeld.leer => SpiegelFeld.stern,
  SpiegelFeld.stern => farben >= 2 ? SpiegelFeld.mond : SpiegelFeld.leer,
  SpiegelFeld.mond => SpiegelFeld.leer,
};

/// Spiegelbild an der waagerechten Achse: Reihe r → Reihe `reihen − 1 − r`.
/// Das ist die Lösung für eine Vorlage (genau eine, also eindeutig).
List<SpiegelFeld> spiegelBild(
  List<SpiegelFeld> felder,
  int spalten,
  int reihen,
) {
  assert(felder.length == spalten * reihen);
  return List.unmodifiable([
    for (var r = 0; r < reihen; r++)
      for (var c = 0; c < spalten; c++) felder[(reihen - 1 - r) * spalten + c],
  ]);
}

// ===========================================================================
// 2. Aufgabe und Regeln
// ===========================================================================

/// Eine Aufgabe: Raster und Vorlage. Die Lösung ist [loesung].
class SpiegelAufgabe {
  SpiegelAufgabe({
    required this.spalten,
    required this.reihen,
    required this.farben,
    required List<SpiegelFeld> vorlage,
  }) : vorlage = List.unmodifiable(vorlage),
       assert(vorlage.length == spalten * reihen);

  final int spalten;
  final int reihen;
  final int farben;

  /// Die Vorlage (oben), Reihe 0 oben.
  final List<SpiegelFeld> vorlage;

  int get felder => spalten * reihen;

  /// So muss der Teich aussehen (Reihe 0 = unter dem Ufer).
  late final List<SpiegelFeld> loesung = spiegelBild(vorlage, spalten, reihen);

  /// Felder „an“ in der Vorlage (= in der Lösung).
  int get felderAn => vorlage.where((f) => f != SpiegelFeld.leer).length;

  /// Mindest-Tipps M (10.5): je Stern-Feld 1, je Mond-Feld 2.
  int get mindestTipps => vorlage.fold(0, (a, f) => a + spiegelFeldTipps(f));

  /// Felder, in denen das Spiegelbild vom einfachen Abschreiben abweicht
  /// (Regel 2). Immer eine gerade Zahl: Abweichungen kommen paarweise.
  int get abweichungenVomAbschreiben {
    var n = 0;
    for (var i = 0; i < felder; i++) {
      if (loesung[i] != vorlage[i]) n++;
    }
    return n;
  }

  /// Die Vorlage ist in sich spiegelgleich (Regel 1 verbietet das).
  bool get spiegelgleich => abweichungenVomAbschreiben == 0;

  /// Ganz leere Reihen der Vorlage (Regel 3).
  int get leereReihen {
    var n = 0;
    for (var r = 0; r < reihen; r++) {
      var leer = true;
      for (var c = 0; c < spalten; c++) {
        if (vorlage[r * spalten + c] != SpiegelFeld.leer) leer = false;
      }
      if (leer) n++;
    }
    return n;
  }

  /// Wie oft [f] in der Vorlage vorkommt.
  int anzahl(SpiegelFeld f) => vorlage.where((x) => x == f).length;

  @override
  String toString() => [
    for (var r = 0; r < reihen; r++)
      [
        for (var c = 0; c < spalten; c++)
          switch (vorlage[r * spalten + c]) {
            SpiegelFeld.leer => '.',
            SpiegelFeld.stern => '*',
            SpiegelFeld.mond => 'm',
          },
      ].join(),
  ].join('\n');
}

/// Schalter für die Regeln aus 10.2 „Lösbarkeit und Eindeutigkeit“ (für die
/// Gegenversuche: Regel aus → Test rot).
class SpiegelRegeln {
  const SpiegelRegeln({
    this.nichtSpiegelgleich = true,
    this.ab2MindestensZweiAnders = true,
    this.hoechstensEineLeereReihe = true,
    this.farbenMindestensZweimal = true,
  });

  /// (1) Die Vorlage ist nicht in sich spiegelgleich.
  final bool nichtSpiegelgleich;

  /// (2) Ab R2 weicht das Spiegelbild in mindestens 2 Feldern vom
  /// Abschreiben ab.
  final bool ab2MindestensZweiAnders;

  /// (3) Höchstens eine ganz leere Reihe in der Vorlage.
  final bool hoechstensEineLeereReihe;

  /// (4) R4–R6: Jede Farbe kommt mindestens zweimal vor.
  final bool farbenMindestensZweimal;

  static const alle = SpiegelRegeln();
}

/// Was an [a] gegen die Rang-Tabelle oder gegen eine Regel verstößt.
/// Leere Liste = Aufgabe in Ordnung. Das Spiegelbild selbst ist immer genau
/// eins (Rechnung in [spiegelBild]).
List<String> spiegelAufgabeProbleme(
  SpiegelAufgabe a,
  int rang, {
  SpiegelRegeln regeln = SpiegelRegeln.alle,
}) {
  final cfg = spiegelRaenge[rang.clamp(0, spiegelRaenge.length - 1)];
  final p = <String>[];
  if (a.spalten != cfg.spalten || a.reihen != cfg.reihen) {
    p.add(
      'Raster ${a.spalten} × ${a.reihen}, erwartet '
      '${cfg.spalten} × ${cfg.reihen}',
    );
  }
  if (a.farben != cfg.farben) {
    p.add('Farben ${a.farben}, erwartet ${cfg.farben}');
  }
  if (a.felderAn != cfg.felderAn) {
    p.add('Felder an ${a.felderAn}, erwartet ${cfg.felderAn}');
  }
  if (a.farben < 2 && a.anzahl(SpiegelFeld.mond) > 0) {
    p.add('Mond-Feld in einem Rang mit einer Farbe');
  }
  if (regeln.nichtSpiegelgleich && a.spiegelgleich) {
    p.add('Regel 1: Vorlage ist in sich spiegelgleich');
  }
  if (regeln.ab2MindestensZweiAnders &&
      rang >= 2 &&
      a.abweichungenVomAbschreiben < 2) {
    p.add(
      'Regel 2: nur ${a.abweichungenVomAbschreiben} Felder anders als '
      'beim Abschreiben',
    );
  }
  if (regeln.hoechstensEineLeereReihe && a.leereReihen > 1) {
    p.add('Regel 3: ${a.leereReihen} ganz leere Reihen');
  }
  if (regeln.farbenMindestensZweimal && rang >= 4) {
    if (a.anzahl(SpiegelFeld.stern) < 2) p.add('Regel 4: Stern weniger als 2×');
    if (a.anzahl(SpiegelFeld.mond) < 2) p.add('Regel 4: Mond weniger als 2×');
  }
  return p;
}

/// Zähler für Berichte und Tests.
class SpiegelStatistik {
  int aufgaben = 0;
  int versuche = 0;
  int verworfen = 0;
  int meisteVersuche = 0;
}

/// Der Generator hat nach [spiegelMaxVersuche] Versuchen nichts Regelgerechtes
/// gefunden.
class SpiegelGeneratorFehler implements Exception {
  SpiegelGeneratorFehler(this.text);
  final String text;
  @override
  String toString() => 'SpiegelGeneratorFehler: $text';
}

/// Erzeugt eine Aufgabe für [rang] (0 bis 6; außerhalb wird begrenzt). Die
/// Vorlage entsteht zufällig (Felderzahl und Farben nach Rang), die Lösung
/// ist ihr Spiegelbild. Verstößt ein Versuch gegen eine Regel, wird er
/// verworfen und neu gezogen. Gleicher Zufallsstart → gleiche Aufgabe.
SpiegelAufgabe spiegelAufgabe(
  int rang,
  Random rng, {
  SpiegelRegeln regeln = SpiegelRegeln.alle,
  SpiegelStatistik? statistik,
}) {
  final r = rang.clamp(0, spiegelRaenge.length - 1);
  final cfg = spiegelRaenge[r];
  final n = cfg.spalten * cfg.reihen;
  statistik?.aufgaben++;
  for (var v = 0; v < spiegelMaxVersuche; v++) {
    statistik?.versuche++;
    if (statistik != null && v + 1 > statistik.meisteVersuche) {
      statistik.meisteVersuche = v + 1;
    }
    // Felder „an“: zufällige Plätze, dann Farben (bei zwei Farben ist die
    // Zahl der Monde zufällig; Regel 4 prüft „mindestens 2 je Farbe“).
    final plaetze = List<int>.generate(n, (i) => i)..shuffle(rng);
    final an = plaetze.take(cfg.felderAn).toList();
    final monde = cfg.farben >= 2 ? rng.nextInt(cfg.felderAn + 1) : 0;
    final vorlage = List<SpiegelFeld>.filled(n, SpiegelFeld.leer);
    for (var k = 0; k < an.length; k++) {
      vorlage[an[k]] = k < monde ? SpiegelFeld.mond : SpiegelFeld.stern;
    }
    final a = SpiegelAufgabe(
      spalten: cfg.spalten,
      reihen: cfg.reihen,
      farben: cfg.farben,
      vorlage: vorlage,
    );
    if (spiegelAufgabeProbleme(a, r, regeln: regeln).isNotEmpty) {
      statistik?.verworfen++;
      continue;
    }
    return a;
  }
  throw SpiegelGeneratorFehler(
    'Spiegelbild R$r: nach $spiegelMaxVersuche Versuchen keine '
    'regelgerechte Aufgabe',
  );
}

// ===========================================================================
// 3. Spielzustand (ux-spec 10.2, Regel 6 im Nachtrag 4)
// ===========================================================================

/// Ergebnis eines Tipps auf ein Teich-Feld. Es gibt kein „falsch“: Im
/// Spiegelbild ist Ausprobieren erlaubt, nie `wrong` (MG2-2-11).
enum SpiegelTipp {
  /// Das Feld hat weitergeschaltet.
  geaendert,

  /// Das Feld hat weitergeschaltet und der Teich zeigt jetzt genau das
  /// Spiegelbild: Welle, `solved`, „Geschafft!“.
  geloest,

  /// Nichts passiert (Rätsel schon gelöst, Nummer außerhalb).
  nichts,
}

/// Ablauf der Hilfe, wie die Oberfläche ihn zeigt (10.2 „Hilfe“): erst gehen
/// falsche Teich-Felder aus, dann gehen die fehlenden der Reihe nach an
/// (von der Wasserkante weg, Reihe 0 zuerst).
class SpiegelHilfePlan {
  const SpiegelHilfePlan(this.ausschalten, this.anschalten);

  /// Teich-Felder (Index), die gerade an sind, aber im Spiegelbild anders
  /// stehen (falscher Zustand oder falsche Farbe).
  final List<int> ausschalten;

  /// Teich-Felder (Index), die im Spiegelbild an sind und noch nicht so
  /// stehen, aufsteigend (Wasserkante zuerst).
  final List<int> anschalten;
}

/// Spiegelbild: 1 Aufgabe je Rätsel, kein Scheitern, keine eigene Uhr, kein
/// Prüfen-Knopf. Gelöst ist es, sobald der Teich das Spiegelbild zeigt.
///
/// Ablauf für die Oberfläche: [tippe] auf ein Teich-Feld → [SpiegelTipp]; bei
/// [SpiegelTipp.geloest] Welle, `solved`. Danach [wackelFelder] lesen: nicht
/// leer = „voll, aber falsch“, diese Felder wackeln einmal ohne Ton.
class SpiegelPuzzle extends Puzzle {
  SpiegelPuzzle._(this.rang, this.aufgabe)
    : _teich = List<SpiegelFeld>.filled(aufgabe.felder, SpiegelFeld.leer);

  /// Aufgabe für [rang] (0 bis 6). Gleicher Zufallsstart → gleiches Rätsel.
  /// Wirft [SpiegelGeneratorFehler], wenn keine regelgerechte Aufgabe zu
  /// finden ist.
  factory SpiegelPuzzle.generate(
    int rang,
    Random rng, {
    SpiegelRegeln regeln = SpiegelRegeln.alle,
    SpiegelStatistik? statistik,
  }) {
    final r = rang.clamp(0, spiegelRaenge.length - 1);
    return SpiegelPuzzle._(
      r,
      spiegelAufgabe(r, rng, regeln: regeln, statistik: statistik),
    );
  }

  /// Rätsel aus einer fertigen Aufgabe (für Tests und Bilder).
  factory SpiegelPuzzle.ausAufgabe(int rang, SpiegelAufgabe aufgabe) =>
      SpiegelPuzzle._(rang.clamp(0, spiegelRaenge.length - 1), aufgabe);

  @override
  MinigameType get type => MinigameType.spiegel;
  @override
  final int rang;

  final SpiegelAufgabe aufgabe;

  final List<SpiegelFeld> _teich;
  int _tipps = 0;
  bool _geloest = false;
  List<int> _wackel = const [];

  /// Der Teich, Reihe 0 unter dem Ufer (unveränderliche Sicht).
  List<SpiegelFeld> get teich => List.unmodifiable(_teich);

  SpiegelFeld feld(int i) => _teich[i];

  /// Alle Tipps auf den Teich bis zum Lösen (T in 10.5).
  int get tipps => _tipps;

  /// Mindest-Tipps M (10.5).
  int get mindestTipps => aufgabe.mindestTipps;

  /// Teich-Felder, die der letzte Tipp „voll, aber falsch“ gelassen hat und
  /// die nun einmal wackeln sollen (10.2 „Hinweis“). Leer nach jedem anderen
  /// Tipp; das Wackeln wiederholt sich erst nach dem nächsten Tipp.
  List<int> get wackelFelder => _wackel;

  /// „Fehler“ für den Rang (10.5): T ≤ M + 2 → 0; ≤ 2·M + 2 → 1;
  /// ≤ 3·M + 2 → 2; sonst 3. Die Hilfe zählt `fehlerFuerRang` dazu.
  @override
  int get mistakes {
    final m = mindestTipps;
    if (_tipps <= m + 2) return 0;
    if (_tipps <= 2 * m + 2) return 1;
    if (_tipps <= 3 * m + 2) return 2;
    return 3;
  }

  @override
  bool get solved => _geloest;

  /// Zeigt der Teich genau das Spiegelbild?
  bool get teichStimmt {
    for (var i = 0; i < _teich.length; i++) {
      if (_teich[i] != aufgabe.loesung[i]) return false;
    }
    return true;
  }

  /// Teich-Felder, die nicht so stehen wie im Spiegelbild.
  List<int> get falscheFelder => [
    for (var i = 0; i < _teich.length; i++)
      if (_teich[i] != aufgabe.loesung[i]) i,
  ];

  /// Felder „an“ im Teich.
  int get felderAnImTeich => _teich.where((f) => f != SpiegelFeld.leer).length;

  /// Darf das Teich-Feld [i] jetzt getippt werden? (Nach dem Lösen nicht
  /// mehr: gelöst zählt immer.)
  bool kannTippen(int i) => !_geloest && i >= 0 && i < _teich.length;

  /// Tipp auf Teich-Feld [i] (Index = Reihe · Spalten + Spalte). Ein Tipp auf
  /// die Vorlage ist Sache der Oberfläche und tut nichts.
  SpiegelTipp tippe(int i) {
    if (!kannTippen(i)) return SpiegelTipp.nichts;
    _wackel = const [];
    _tipps++;
    _teich[i] = spiegelNaechstesFeld(_teich[i], aufgabe.farben);
    if (teichStimmt) {
      _geloest = true;
      return SpiegelTipp.geloest;
    }
    // „Voll, aber falsch“: so viele Felder an wie in der Vorlage.
    if (felderAnImTeich == aufgabe.felderAn) _wackel = falscheFelder;
    return SpiegelTipp.geaendert;
  }

  /// Was die Hilfe zeigt, vom jetzigen Teich aus (vor [stelleLoesungHer]
  /// lesen).
  SpiegelHilfePlan hilfePlan() {
    final aus = <int>[];
    final an = <int>[];
    for (var i = 0; i < _teich.length; i++) {
      final soll = aufgabe.loesung[i];
      if (_teich[i] == soll) continue;
      if (_teich[i] != SpiegelFeld.leer) aus.add(i);
      if (soll != SpiegelFeld.leer) an.add(i);
    }
    return SpiegelHilfePlan(aus, an);
  }

  /// Hilfe (D15): der Teich zeigt das ganze Spiegelbild, das Rätsel ist
  /// gelöst. Die Tipps zählen nicht weiter (den „1 Fehler“ der Hilfe zählt
  /// `fehlerFuerRang`).
  @override
  bool stelleLoesungHer() {
    if (_geloest) return false;
    for (var i = 0; i < _teich.length; i++) {
      _teich[i] = aufgabe.loesung[i];
    }
    _wackel = const [];
    _geloest = true;
    return true;
  }
}
