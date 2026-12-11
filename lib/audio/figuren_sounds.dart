import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Sounds für Begleiter und Grummel (UX-Spec (Vault) 8.6). Reines Dart:
/// welche Datei-Gruppe zu welchem Auslöser gehört, Zufallsauswahl „1 aus N“
/// ohne direkte Wiederholung, Mindestabstand und die Tor-Regeln (Stumm,
/// Lautstärke 0, Erzählstimme, App im Hintergrund). Rng, Uhr und Ausgabe
/// sind einspeisbar, damit alles ohne Audio testbar ist.

/// Mindestabstand zwischen zwei Begleiter-Sounds (8.6).
const begleiterAbstand = Duration(seconds: 3);

/// Mindestabstand zwischen zwei Grummel-Sounds (8.6).
const grummelAbstand = Duration(seconds: 4);

/// Wahrscheinlichkeit, mit der der Begleiter auf ein neues Item reagiert
/// (8.6.3: „50 %: 1 aus 3“).
const begleiterItemChance = 0.5;

/// Level, in denen der Begleiter beim Start „Ich bin dabei“ sagt:
/// Level 1–3 und danach jedes 5. Level (8.6.3).
bool begleiterBeiLevelStart(int level) => level <= 3 || level % 5 == 0;

/// Die drei Varianten eines Begleiters (8.6.1).
List<Sound> begleiterGruppe(Begleiter b) => switch (b) {
  Begleiter.schnuffi => const [Sound.hund1, Sound.hund2, Sound.hund3],
  Begleiter.robi => const [Sound.robi1, Sound.robi2, Sound.robi3],
  Begleiter.baeri => const [Sound.baer1, Sound.baer2, Sound.baer3],
};

/// Freude-Laut des Begleiters (8.6.3): Hund `hund_2`, Robi `robi_3`,
/// Bäri `baer_3`.
Sound begleiterFreude(Begleiter b) => switch (b) {
  Begleiter.schnuffi => Sound.hund2,
  Begleiter.robi => Sound.robi3,
  Begleiter.baeri => Sound.baer3,
};

/// Reaktion des Begleiters in der Zwischensequenz, Bild 2 (8.6.3):
/// Schnuffi wedelt `hund_2`, Bäri wippt `baer_3`, Robi blinkt `robi_2`.
Sound begleiterZwischensequenz(Begleiter b) => switch (b) {
  Begleiter.schnuffi => Sound.hund2,
  Begleiter.baeri => Sound.baer3,
  Begleiter.robi => Sound.robi2,
};

/// Ein Grummel-Laut mit Auswahl-Gewicht.
typedef GewichteterSound = ({Sound sound, double gewicht});

/// Pool der Grummel-Laute je Stufe (8.6.2), **ohne** Schnarchen: Beim
/// Antippen ist Grummel wach. Mit Schnarchen ergibt das nach der Tabelle
/// 7 (Stufe 0–1), 8 (2–4) und 10 (5–8; der Spec-Text nennt für 2–4 „9“), siehe [grummelPoolMitSchlaf].
/// Kichern: Stufe 0–1 selten (Gewicht 0,3), ab Stufe 5 häufig (3).
List<GewichteterSound> grummelPool(int stufe) {
  final s = stufe.clamp(0, 8);
  return [
    (sound: Sound.grummelGluckser, gewicht: 1),
    (sound: Sound.grummelBlorp, gewicht: 1),
    (sound: Sound.grummelHicks, gewicht: 1),
    (sound: Sound.grummelPfffft, gewicht: 1),
    if (s <= 1) (sound: Sound.grummelMuempfel, gewicht: 1),
    (sound: Sound.giggle, gewicht: s <= 1 ? 0.3 : (s >= 5 ? 3 : 1)),
    if (s >= 2) (sound: Sound.grummelQuietsch, gewicht: 1),
    if (s >= 2) (sound: Sound.grummelSeufzer, gewicht: 1),
    if (s >= 5) (sound: Sound.grummelTroet, gewicht: 1),
    if (s >= 5) (sound: Sound.grummelJauchzer, gewicht: 1),
  ];
}

/// Vollständiger Pool der Spec-Tabelle einer Stufe, inklusive Schnarchen
/// (7 / 9 / 10 Laute).
List<Sound> grummelPoolMitSchlaf(int stufe) => [
  ...grummelPool(stufe).map((e) => e.sound),
  Sound.grummelSchnarchen,
];

/// „Rätsel gelöst“ (Schrumpf-Moment): Blörp bis Stufe 3, ab Stufe 4 Kichern.
Sound grummelRaetselGeloest(int stufe) =>
    stufe <= 3 ? Sound.grummelBlorp : Sound.giggle;

/// Grummel-Reaktion auf ein Item (8.6.3). `quietsch`/`jauchzer` für den
/// Kopf: [stufe] bestimmt, was im Pool liegt (Quietsch ab 2, Jauchzer ab 5).
/// Fehlt der Seufzer („daneben“) im Pool, gilt Kichern.
Sound grummelItem(ItemSlot slot, int stufe) => switch (slot) {
  ItemSlot.kopf => stufe >= 5 ? Sound.grummelJauchzer : Sound.grummelQuietsch,
  ItemSlot.gesicht => Sound.grummelHicks,
  ItemSlot.hals => Sound.giggle,
  ItemSlot.hand => Sound.grummelPfffft,
  ItemSlot.koerper => Sound.grummelBlorp,
  ItemSlot.fuesse => Sound.grummelGluckser,
  ItemSlot.daneben => stufe >= 2 ? Sound.grummelSeufzer : Sound.giggle,
};

/// Wählt aus [pool] zufällig nach Gewicht, **nie** [letzter] (keine direkte
/// Wiederholung). Hat der Pool nur diesen einen Eintrag, bleibt er erlaubt.
Sound waehleOhneWiederholung(
  List<GewichteterSound> pool,
  Random rng, {
  Sound? letzter,
}) {
  var kandidaten = pool.where((e) => e.sound != letzter).toList();
  if (kandidaten.isEmpty) kandidaten = pool;
  final summe = kandidaten.fold<double>(0, (a, e) => a + e.gewicht);
  var wurf = rng.nextDouble() * summe;
  for (final e in kandidaten) {
    wurf -= e.gewicht;
    if (wurf < 0) return e.sound;
  }
  return kandidaten.last.sound;
}

/// Spielt Figuren-Sounds nach den Regeln aus 8.6.
class FigurenSounds {
  FigurenSounds({
    required this.spielen,
    required this.effekteLautstaerke,
    required this.stimmeSpricht,
    Random? rng,
    Duration Function()? uhr,
  }) : _rng = rng ?? Random(),
       _uhr = uhr ?? _echteUhr();

  /// Gibt einen Sound aus (in der App [Sfx.play], im Test eine Attrappe).
  final void Function(Sound sound) spielen;

  /// Wirksame Effekt-Lautstärke 0–1 (Stumm = 0). Bei 0 bleibt alles still.
  final double Function() effekteLautstaerke;

  /// Spricht gerade die Erzählstimme? Dann schweigt Grummel (verworfen,
  /// nicht verzögert; 8.6).
  final bool Function() stimmeSpricht;

  Random _rng;
  final Duration Function() _uhr;

  /// Nur für Tests: andere Zufallsquelle (z. B. für die 50 % beim Item).
  @visibleForTesting
  set rng(Random r) => _rng = r;

  /// App im Hintergrund: alles still.
  bool imHintergrund = false;

  Duration? _letzterBegleiter;
  Duration? _letzterGrummel;
  Sound? _zuletztBegleiter;
  Sound? _zuletztGrummel;
  bool _schnarchenGespielt = false;

  static Duration Function() _echteUhr() {
    final w = Stopwatch()..start();
    return () => w.elapsed;
  }

  /// Entprellung und Wiederholungsschutz vergessen (neues Level, Test).
  void zuruecksetzen() {
    _letzterBegleiter = null;
    _letzterGrummel = null;
    _zuletztBegleiter = null;
    _zuletztGrummel = null;
    _schnarchenGespielt = false;
  }

  /// Neues Level: das Schnarchen darf wieder einmal erklingen.
  void neuesLevel() => _schnarchenGespielt = false;

  bool get _still => imHintergrund || effekteLautstaerke() <= 0;

  bool _frei(Duration? letzter, Duration abstand) =>
      letzter == null || _uhr() - letzter >= abstand;

  /// Ein Begleiter-Laut. [fest] = bestimmter Laut, sonst 1 aus 3.
  /// Gibt `true` zurück, wenn er erklang.
  bool _begleiter(Begleiter b, {Sound? fest}) {
    if (_still || !_frei(_letzterBegleiter, begleiterAbstand)) return false;
    final s =
        fest ??
        waehleOhneWiederholung([
          for (final e in begleiterGruppe(b)) (sound: e, gewicht: 1.0),
        ], _rng, letzter: _zuletztBegleiter);
    _letzterBegleiter = _uhr();
    _zuletztBegleiter = s;
    spielen(s);
    return true;
  }

  /// Ein Grummel-Laut. [ohneAbstand]: Mindestabstand ignorieren
  /// (Aufwachen). Die Erzählstimme hat immer Vorrang.
  bool _grummel(Sound? fest, int stufe, {bool ohneAbstand = false}) {
    if (_still || stimmeSpricht()) return false;
    if (!ohneAbstand && !_frei(_letzterGrummel, grummelAbstand)) return false;
    final s =
        fest ??
        waehleOhneWiederholung(
          grummelPool(stufe),
          _rng,
          letzter: _zuletztGrummel,
        );
    _letzterGrummel = _uhr();
    _zuletztGrummel = s;
    spielen(s);
    return true;
  }

  // ---------------------------------------------------------------- Auslöser

  /// Antippen des Begleiters (Setup Schritt 2, Hilfe-Begleiter): 1 aus 3.
  bool begleiterAntippen(Begleiter b) => _begleiter(b);

  /// Antippen von Grummel: 1 aus dem Stufenpool.
  bool grummelAntippen(int stufe) => _grummel(null, stufe);

  /// Level-Start, Nebel steht: Begleiter nur in Level 1–3 und jedes 5.
  /// Level; Grummel schnarcht (leise, Pegel steckt in der Datei) **einmal**.
  void levelStart(Begleiter b, int level) {
    if (begleiterBeiLevelStart(level)) _begleiter(b);
    if (!_schnarchenGespielt &&
        _grummel(Sound.grummelSchnarchen, 0, ohneAbstand: true)) {
      _schnarchenGespielt = true;
    }
  }

  /// Erster Wisch: Grummel wacht auf (Gluckser), ohne Mindestabstand zum
  /// Schnarchen davor.
  bool aufwachen() => _grummel(Sound.grummelGluckser, 0, ohneAbstand: true);

  /// Rätsel gelöst (Schrumpf-Moment): Freude des Begleiters und Grummel
  /// (Blörp bis Stufe 3, ab 4 Kichern).
  void raetselGeloest(Begleiter b, int stufe) {
    _begleiter(b, fest: begleiterFreude(b));
    _grummel(grummelRaetselGeloest(stufe), stufe);
  }

  // „Minigame geschafft“ (8.6.3) ist derselbe Moment wie „Rätsel gelöst“:
  // [raetselGeloest] spielt dort schon die Freude des Begleiters. Ein
  // eigener Auslöser würde nur den Doppel-Lärm erzeugen, den die Spec
  // ausschließt.

  /// Hilfe: Atemübung geschafft, Begleiter kommt (1 aus 3).
  bool hilfeKommt(Begleiter b) => _begleiter(b);

  /// Eingeholt: freundlich, Kichern plus Pfffft (das Kitzeln). Nie gruselig.
  void eingeholt() {
    if (_still || stimmeSpricht()) return;
    if (!_frei(_letzterGrummel, grummelAbstand)) return;
    _grummel(Sound.giggle, 0);
    _letzterGrummel = _uhr();
    _zuletztGrummel = Sound.grummelPfffft;
    spielen(Sound.grummelPfffft);
  }

  /// Ein Item sitzt (8.6.3): die Slot-Reaktion von Grummel, ohne den
  /// Mindestabstand (kommt nach `pling` und Tipp). Die Erzählstimme hat
  /// Vorrang (dann wird der Laut verworfen). Mit [begleiter] reagiert dieser
  /// zusätzlich mit Wahrscheinlichkeit [begleiterItemChance] (1 aus 3).
  /// Gibt `true` zurück, wenn Grummel erklang.
  bool itemBekommen(ItemSlot slot, int stufe, {Begleiter? begleiter}) {
    final grummel = _grummel(grummelItem(slot, stufe), stufe, ohneAbstand: true);
    if (begleiter != null && _rng.nextDouble() < begleiterItemChance) {
      _begleiter(begleiter);
    }
    return grummel;
  }

  /// Zwischensequenz Bild 2: Begleiter-Reaktion; Grummel (Nr. 1 Kichern,
  /// Nr. 3 Jauchzer; Nr. 2 hat keinen).
  void zwischensequenz(Begleiter b, {required int nummer}) {
    _begleiter(b, fest: begleiterZwischensequenz(b));
    final laut = switch (nummer) {
      1 => Sound.giggle,
      3 => Sound.grummelJauchzer,
      _ => null,
    };
    if (laut != null) _grummel(laut, 0);
  }

  /// Finale Bild 4–6: Freude des Begleiters; Bild 4 Jauchzer, Bild 5
  /// Kichern, Bild 6 nur der Begleiter.
  void finale(Begleiter b, {required int bild}) {
    _begleiter(b, fest: begleiterFreude(b));
    final laut = switch (bild) {
      4 => Sound.grummelJauchzer,
      5 => Sound.giggle,
      _ => null,
    };
    if (laut != null) _grummel(laut, 8);
  }

}

/// Die App-Instanz: spielt über [Sfx] mit den Einstellungen (Effekt-
/// Lautstärke, Stumm) und der Erzählstimme. Wechselt die Ausgabe
/// ([Sfx.out], z. B. je Test), beginnt die Entprellung neu.
abstract final class Figuren {
  static Object? _ausgabe;

  static final FigurenSounds _inst = FigurenSounds(
    spielen: Sfx.play,
    effekteLautstaerke: () => Sfx.effekteLautstaerke,
    stimmeSpricht: () => Sfx.stimmeGerade,
  );

  /// Zugriff; vergisst die Entprellung, wenn [Sfx.out] gewechselt hat.
  static FigurenSounds get sounds {
    if (!identical(_ausgabe, Sfx.out)) {
      _ausgabe = Sfx.out;
      _inst.zuruecksetzen();
    }
    return _inst;
  }
}
