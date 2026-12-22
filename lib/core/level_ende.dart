import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/veraenderungen.dart';

/// Stationen des Levelendes (ux-spec 4.3).
enum EndeStation {
  /// 8.5.4: 3 Item-Karten zur Wahl (nicht in Level 16, nicht bei einem
  /// Level, das in dieser Reise schon ein Geschenk gab).
  itemWahl,

  /// Item-Animation läuft (2,5 s), danach „Weiter“.
  itemAnimation,

  /// 4.5: Zwischensequenz mit 2 (Veränderung 4: 3) Bildern.
  veraenderung,

  /// Geschafft-Karte (Guten Morgen, Mut-Sterne).
  geschafft,

  /// 4.7: Finale mit 6 Bildern (Level 16).
  finale,

  /// 4.8: Abspann mit 6 Bildern.
  abspann,

  /// Abspann vorbei → Mut-Buch.
  fertig,
}

/// Der Ablauf nach dem letzten Rätsel, ohne Grafik und ohne Profil.
/// Reines Dart: die Widgets fragen nur, was als Nächstes dran ist.
class LevelEnde {
  LevelEnde._({
    required this.level,
    required this.sterne,
    required this.funde,
    required this.schaefchen,
    required this.angebot,
    required this.veraenderung,
    required this.station,
    required this.hilfeErstattet,
  });

  /// Startet den Ablauf. [letztesLevel] = Level 16: keine Auswahl, sondern
  /// das Finale (8.5.3/4.7). [angebot] kommt vom Aufrufer (siehe
  /// [zieheItems]). Ist [geschenk] `false` (Level wurde in dieser Reise
  /// schon beschenkt, 4.6) oder das [angebot] leer, entfällt die Wahl: es
  /// geht gleich mit Zwischensequenz bzw. Geschafft weiter, und das Level
  /// wird genau einmal ohne Item gespeichert.
  factory LevelEnde.starte({
    required int level,
    required int sterne,
    int funde = 0,
    int schaefchen = 0,
    required List<Item> angebot,
    required bool letztesLevel,
    bool geschenk = true,
    bool hilfeErstattet = false,
  }) {
    final wahl = !letztesLevel && geschenk && angebot.isNotEmpty;
    final veraenderung = letztesLevel ? null : veraenderungNachLevel(level);
    final e = LevelEnde._(
      level: level,
      sterne: sterne,
      funde: funde.clamp(0, 2),
      schaefchen: schaefchen.clamp(0, 2),
      angebot: wahl ? angebot : const [],
      veraenderung: veraenderung,
      station: letztesLevel
          ? EndeStation.finale
          : wahl
          ? EndeStation.itemWahl
          : veraenderung == null
          ? EndeStation.geschafft
          : EndeStation.veraenderung,
      hilfeErstattet: hilfeErstattet && !letztesLevel,
    );
    if (!letztesLevel && !wahl) e.speichernFaellig = true;
    return e;
  }

  final int level;
  final int sterne;

  /// Gefundene Sternchen dieses Durchgangs (0–2). Wird zusammen mit
  /// [sterne] gespeichert, als bester Wert je Level (`fundeLevel`).
  final int funde;

  /// Schäfchen dieses Durchgangs (0–2), am Tor abgegeben oder mit durch die
  /// Tür gegangen. Wird wie [funde] gespeichert (`schaefchenLevel`).
  final int schaefchen;

  /// Dieses Weltende hat eine Hilfe zurückgegeben (D15): Hinweis auf der
  /// Geschafft-Karte.
  final bool hilfeErstattet;

  /// Die 3 angebotenen Items (leer im Finale und ohne Wahl).
  final List<Item> angebot;

  /// Zwischensequenz nach diesem Level, sonst `null` (4.5).
  final Veraenderung? veraenderung;

  EndeStation station;

  /// Gewähltes Item (8.5.4).
  Item? gewaehlt;

  /// Aktuelles Bild in Zwischensequenz/Finale/Abspann (0-basiert).
  int bild = 0;

  /// Ein Speichervorgang steht an (Level-Ende oder Abspann).
  bool speichernFaellig = false;

  /// Abspann ist zu Ende, das Mut-Buch kommt.
  bool get fertig => station == EndeStation.fertig;

  /// Ab Level 16 gibt es keine Auswahl.
  bool get istFinale =>
      station == EndeStation.finale || station == EndeStation.abspann;

  /// Anzahl Bilder der laufenden Bilder-Folge (0, wenn keine läuft).
  int get bilder => switch (station) {
    EndeStation.veraenderung => veraenderung?.bilder ?? 0,
    EndeStation.finale => finaleTexte.length,
    EndeStation.abspann => abspannTexte.length,
    _ => 0,
  };

  /// Anzeige-Text des aktuellen Bildes.
  String get bildText => switch (station) {
    EndeStation.veraenderung =>
      (veraenderung?.zeilen ?? const []).elementAtOrNull(bild) ?? '',
    EndeStation.finale => storyText(finaleTexte[bild]),
    EndeStation.abspann => storyText(abspannTexte[bild]),
    _ => '',
  };

  /// Banderole: bei der Zwischensequenz ihr Name, im Finale erst ab Bild 4
  /// „Traumwächter!“ (4.7), im Abspann „Ende“ auf der Schlusskarte.
  String get banderole => switch (station) {
    EndeStation.veraenderung => veraenderung?.banderole ?? '',
    EndeStation.finale => bild >= 3 ? traumwaechterVeraenderung.banderole : '',
    EndeStation.abspann => bild == abspannTexte.length - 1 ? 'Ende' : '',
    _ => '',
  };

  /// Bild 3 des Finales: das Kind tippt das Nachtlicht (4.7).
  bool get brauchtNachtlicht => station == EndeStation.finale && bild == 2;

  /// Karte getippt (8.5.4). Nur im Zustand [EndeStation.itemWahl] und nur
  /// für ein angebotenes Item; weitere Tipps werden ignoriert. Mit der Wahl
  /// ist das Speichern fällig (8.10, „Item gewählt“): Level, Sterne und Item
  /// gehen nicht verloren, wenn das Kind die Animation nicht abwartet.
  bool waehlen(String id) {
    if (station != EndeStation.itemWahl) return false;
    for (final e in angebot) {
      if (e.id == id) {
        gewaehlt = e;
        station = EndeStation.itemAnimation;
        speichernFaellig = true;
        return true;
      }
    }
    return false;
  }

  /// Item-Animation vorbei (2,5 s): Zwischensequenz oder Geschafft-Karte.
  /// Gespeichert wurde schon bei [waehlen]; hier kommt kein zweites
  /// Speichern dazu.
  EndeStation animationVorbei() {
    if (station != EndeStation.itemAnimation) return station;
    station = veraenderung == null
        ? EndeStation.geschafft
        : EndeStation.veraenderung;
    bild = 0;
    return station;
  }

  /// Tippen in Zwischensequenz, Finale oder Abspann: nächstes Bild.
  EndeStation weiter() {
    if (bilder == 0) return station;
    bild++;
    // Finale, Bild 3 getippt (Nachtlicht geschenkt): `items += nachtlicht`,
    // `getragen[hand]`, `itemLevel[16]` und Level 16 werden gespeichert
    // (8.10), genau einmal.
    if (station == EndeStation.finale && bild == 3) speichernFaellig = true;
    if (bild < bilder) return station;
    switch (station) {
      case EndeStation.veraenderung:
        station = EndeStation.geschafft;
      case EndeStation.finale:
        station = EndeStation.abspann;
      case EndeStation.abspann:
        station = EndeStation.fertig;
        speichernFaellig = false;
      default:
        return station;
    }
    bild = 0;
    return station;
  }

  /// „Überspringen“ (4.5/4.7): springt ans Ende der laufenden Bilder-Folge.
  ///
  /// Erlaubt ist das nur ab der zweiten Reise (4.9); die Entscheidung trifft
  /// der Aufrufer, hier wird nur der Zustand fortgeschaltet. Im Finale wird
  /// dabei Level 16 gespeichert, damit der Fortschritt nicht verloren geht.
  EndeStation ueberspringen() {
    switch (station) {
      case EndeStation.veraenderung:
        station = EndeStation.geschafft;
      case EndeStation.finale:
        // Wer überspringt, bevor das Nachtlicht getippt wurde, bekommt es
        // trotzdem (gespeichert wird noch nichts, wenn schon gespeichert ist).
        if (bild < 3) speichernFaellig = true;
        station = EndeStation.abspann;
      default:
        // Item-Wahl, Abspann und „fertig“ haben kein Überspringen: dort
        // gehört der Ablauf zum Ritual (8.5.4/4.8).
        return station;
    }
    bild = 0;
    return station;
  }

  /// Schlusskarte getippt (4.8): Abspann vorbei, das Mut-Buch kommt.
  EndeStation beenden() {
    if (station == EndeStation.abspann) {
      station = EndeStation.fertig;
      speichernFaellig = false;
    }
    return station;
  }

  /// ID für `itemLevel[N]`: das gewählte Item, in Level 16 „nachtlicht“,
  /// sonst `null` (Level ohne Geschenk).
  String? get itemId => gewaehlt?.id ?? (level >= 16 ? nachtlichtId : null);
}

extension _ElementAtOrNull<E> on List<E> {
  E? elementAtOrNull(int i) => i >= 0 && i < length ? this[i] : null;
}
