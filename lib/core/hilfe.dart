/// Hilfe-Vorrat der Reise (Entscheidungen D15 und D16). Reines Dart, ohne
/// Grafik.
///
/// Die Hilfe löst ein Rätsel vollständig. Wie viele es für die ganze Reise
/// gibt, hängt am Alter des Profils ([hilfenMaxFuer]); nach jeder Welt kommt
/// eine zurück, wenn der Vorrat unter dem Höchstwert liegt.
library;

/// Höchstwert ab 6 Jahren (D15).
const hilfenNormal = 2;

/// Höchstwert für Kinder unter [hilfenAlterGrenze] (D16).
const hilfenKlein = 4;

/// Unter diesem Alter gilt [hilfenKlein].
const hilfenAlterGrenze = 6;

/// Absolute Obergrenze, nur zum Klemmen unbekannter Werte beim Lesen.
const hilfenObergrenze = hilfenKlein;

/// Höchstwert des Vorrats für ein Kind dieses Alters: unter 6 → 4, sonst 2.
int hilfenMaxFuer(int alter) =>
    alter < hilfenAlterGrenze ? hilfenKlein : hilfenNormal;

/// Start einer Reise (neues Profil, „Nochmal träumen“): der volle Höchstwert.
int hilfenStartFuer(int alter) => hilfenMaxFuer(alter);

/// Weltenden (Wolkenwiese, Spielzimmer, Unterwasser). Level 16 beendet die
/// Reise und erstattet nichts.
const hilfeWeltEnden = {4, 8, 12};

/// Gibt es nach dem Schaffen von [level] eine Hilfe zurück? [max] ist der
/// Höchstwert des Profils ([hilfenMaxFuer]).
bool gibtHilfeZurueck(int level, int hilfen, int max) =>
    hilfeWeltEnden.contains(level) && hilfen < max;

/// Vorrat nach dem Schaffen von [level]: +1 am Weltende, gedeckelt auf [max].
int hilfenNachLevel(int level, int hilfen, int max) =>
    gibtHilfeZurueck(level, hilfen, max) ? hilfen + 1 : hilfen;
