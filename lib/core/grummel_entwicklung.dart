import 'dart:math';

/// Grummels Entwicklung über die Reise (ux-spec 4.1/4.2). Reines Dart,
/// die Grafik fragt nur diese Werte.

/// Entwicklungsstufen 0–8 (4.2).
const grummelStufen = 9;

/// Höchste Stufe: Traumwächter (nur Finale und Mut-Buch).
const traumwaechterStufe = 8;

/// Referenz-Radius R des Grummel-Sprites im Level (heutige Größe).
const grummelReferenzRadius = 14;

/// Untergrenze des Sprite-Radius in Bühnen-Pixeln (4.1: Augen und Mund
/// bleiben sichtbar).
const grummelMinRadius = 6;

/// Stufe eines Levels: Level 1–2 → 0, 3–4 → 1, … 15–16 → 7 (4.1).
int stufeFuerLevel(int level) => ((level.clamp(1, 16) - 1) ~/ 2).clamp(0, 7);

/// Im Level sichtbare Stufe: nie weiter als der gespeicherte Stand.
/// So zeigt ein weitergespieltes Profil keine Stufe, die es noch nicht
/// erreicht hat (deckelt den Level-Wert).
int levelStufe(int level, int gespeichert) =>
    min(stufeFuerLevel(level), gespeichert.clamp(0, traumwaechterStufe));

/// Stufe, die nach dem Abschluss von [level] gespeichert wird (4.2).
/// Nach Level 16 ist Grummel Traumwächter.
int stufeNachLevel(int level) =>
    level >= 16 ? traumwaechterStufe : stufeFuerLevel(level + 1);

/// Startgröße je Stufe: `s(e) = 100 % − 5 % × e` (4.1).
double startGroesse(int stufe) => 1 - 0.05 * stufe.clamp(0, 8);

/// Größe im Level nach [geloeste] Rätseln (0, 1, 2+): 100 %, 70 %, 45 %
/// von `s(e)` (4.1).
double groesseImLevel(int stufe, int geloeste) {
  final basis = startGroesse(stufe);
  return basis *
      switch (geloeste.clamp(0, 2)) {
        0 => 1.0,
        1 => 0.70,
        _ => 0.45,
      };
}

/// Größe an der Tür/Gutes-Ende-Karte: 30 % von `s(e)` (4.1).
double groesseAmAusgang(int stufe) => startGroesse(stufe) * 0.30;

/// Hat das Kind Grummel im Versteck gefunden, ist er bis zum Ende des Levels
/// zusätzlich um diesen Faktor kleiner (11.4).
const fundFaktor = 0.85;

/// Sprite-Radius zu einem Größenanteil, nie unter [grummelMinRadius].
int spriteRadius(double faktor) =>
    max(grummelMinRadius, (grummelReferenzRadius * faktor).round());

/// Dauer der Schrumpf-Animation (4.1: 600 ms, ease-out).
const schrumpfDauerSekunden = 0.6;
