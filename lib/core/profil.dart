import 'dart:math';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/startschwierigkeit.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/sprites.dart';

/// Anzahl Level (4 Welten à 4 Level).
const anzahlLevel = 16;

/// Aktuelle `schemaVersion` der Profildatei (2 = Items, UX-Spec (Vault)
/// 8.10; 3 = Sternchen-Funde `fundeLevel` und `torHinweise`, 9.7; 4 = 16
/// Minigame-Einträge, `mischSeed`, `durchlauf`, `neueSpieleAb`, D28
/// Nachtrag 1/4; 5 = Schäfchen `schaefchenLevel` und die Zähler
/// `laterneHinweise`, `schafHinweise`, `versteckHinweise`, 11.8). Ältere
/// Schemata werden beim Lesen migriert.
const profilSchemaVersion = 5;

/// Höchstens so viele Sternchen je Level (UX-Spec (Vault) 9.7).
const maxFundeJeLevel = 2;

/// Höchstens so viele Schäfchen je Level (UX-Spec (Vault) 11.8).
const maxSchaefchenJeLevel = 2;

/// Höchstens so viele Mut-Sterne auf der ganzen Reise (11.6): 64 aus Rätseln,
/// 32 Sternchen, 24 Schäfchen (Level 3–6 je 1, ab Level 7 je 2).
const maxMutSterne = 120;

/// Version der Hilfen-Regel in der Profildatei (D16): fehlt die Marke, kommt
/// das Profil aus 1.3.x und wird unter 6 Jahren einmalig auf 4 aufgefüllt.
const hilfenRegelVersion = 2;

/// Größter Wert von `mischSeed` (2³¹ − 1, D28 Nachtrag 1, Festlegung 6).
const maxMischSeed = 0x7FFFFFFF;

/// `mischSeed` eines Profils ohne das Feld (Profil von vor Schema 4):
/// `(angelegtAm in Millisekunden XOR slot × 0x45D9F3B) AND 0x7FFFFFFF`. Aus
/// gespeicherten Werten abgeleitet, also bei jedem Laden gleich.
int mischSeedAusAltenDaten(DateTime angelegtAm, int slot) =>
    (angelegtAm.millisecondsSinceEpoch ^ (slot * 0x45D9F3B)) & maxMischSeed;

/// Höchstens so viele Profile pro Gerät.
const maxProfile = 4;

/// Alter, das ein Profil haben darf.
const minAlter = 4;
const maxAlter = 9;

const _weltNamen = [
  'Wolkenwiese',
  'Spielzimmer',
  'Unterwasser-Traum',
  'Süßigkeitenwald',
];

/// Welt zu einem Level (1–16): je 4 Level pro Welt.
int weltNummer(int level) => ((level.clamp(1, anzahlLevel) - 1) ~/ 4) + 1;

String weltName(int level) => _weltNamen[weltNummer(level) - 1];

/// Ein Kinder-Profil mit Fortschritt (ux-spec 3.11, Abschnitt „Profil“).
/// Unveränderlich; Änderungen über [copyWith].
class Profil {
  Profil({
    required this.slot,
    required this.angelegtAm,
    required this.name,
    required this.albtraumName,
    required this.alter,
    this.figur = Figur.junge,
    this.haarfarbe = Haarfarbe.braun,
    this.begleiter = Begleiter.schnuffi,
    this.gruselstufe = Gruselstufe.kuscheltier,
    Map<MinigameType, int>? schwierigkeit,
    this.naechstesLevel = 1,
    List<bool>? geschafft,
    List<int>? sterneLevel,
    List<int>? fundeLevel,
    this.torHinweise = 0,
    List<int>? schaefchenLevel,
    this.laterneHinweise = 0,
    this.schafHinweise = 0,
    this.versteckHinweise = 0,
    List<String?>? endeLevel,
    ItemBestand? itemBestand,
    this.neuesGezeigt = true,
    this.grummelStufe = 0,
    this.hoechsteGrummelStufe = 0,
    this.reisen = 0,
    this.abspannGesehen = false,
    Map<MinigameType, int>? erklaerungen,
    this.hinweiseGesehen = 0,
    int? hilfen,
    DateTime? zuletztGespieltAm,
    int? mischSeed,
    this.durchlauf = 0,
    int? neueSpieleAb,
  }) : neueSpieleAb = neueSpieleAb != null &&
               neueSpieleAb >= 1 &&
               neueSpieleAb <= anzahlLevel
           ? neueSpieleAb
           : null,
       schwierigkeit = Map.unmodifiable(
         schwierigkeit ?? startSchwierigkeit(alter),
       ),
       geschafft = List.unmodifiable(
         geschafft ?? List<bool>.filled(anzahlLevel, false),
       ),
       sterneLevel = List.unmodifiable(
         sterneLevel ?? List<int>.filled(anzahlLevel, 0),
       ),
       fundeLevel = _jeLevel(fundeLevel, maxFundeJeLevel),
       schaefchenLevel = _jeLevel(schaefchenLevel, maxSchaefchenJeLevel),
       endeLevel = List.unmodifiable(
         endeLevel ?? List<String?>.filled(anzahlLevel, null),
       ),
       itemBestand = itemBestand ?? ItemBestand(),
       erklaerungen = Map.unmodifiable(
         erklaerungen ?? {for (final t in MinigameType.values) t: 0},
       ),
       hilfen = (hilfen ?? hilfenStartFuer(alter)).clamp(0, hilfenObergrenze),
       zuletztGespieltAm = zuletztGespieltAm ?? angelegtAm,
       mischSeed = (mischSeed ?? mischSeedAusAltenDaten(angelegtAm, slot))
           .clamp(0, maxMischSeed);

  /// Genau [anzahlLevel] Werte, je 0 bis [max]; was fehlt, ist 0.
  static List<int> _jeLevel(List<int>? werte, int max) => List.unmodifiable([
    for (var i = 0; i < anzahlLevel; i++)
      werte != null && i < werte.length ? werte[i].clamp(0, max) : 0,
  ]);

  /// Neues Profil aus der Auswahl (nach „Los geht's“). Slot und Zeit
  /// kommen von außen, die Startschwierigkeit aus dem Alter (3.13).
  factory Profil.neu({
    required int slot,
    required PlayerSetup setup,
    required int alter,
    required Gruselstufe gruselstufe,
    required DateTime jetzt,
    int? mischSeed,
  }) => Profil(
    slot: slot,
    angelegtAm: jetzt,
    // Neues Profil: zufällig, danach einmal festgelegt (Schema 4).
    mischSeed: mischSeed ?? Random().nextInt(maxMischSeed + 1),
    name: setup.name.trim(),
    albtraumName: setup.albtraumName.trim(),
    alter: alter,
    figur: setup.figur,
    haarfarbe: setup.haarfarbe,
    begleiter: setup.begleiter,
    gruselstufe: gruselstufe,
  );

  final int slot;
  final DateTime angelegtAm;
  final String name;
  final String albtraumName;
  final int alter;
  final Figur figur;
  final Haarfarbe haarfarbe;
  final Begleiter begleiter;
  final Gruselstufe gruselstufe;

  /// Aktueller Rang 0–6 je Minigame (adaptiv, 16 Einträge, UX-Spec (Vault)
  /// 8.7).
  final Map<MinigameType, int> schwierigkeit;

  /// Wo „Weiter träumen“ startet (1–16).
  final int naechstesLevel;
  final List<bool> geschafft;

  /// Bester Wert je Level (0–4).
  final List<int> sterneLevel;

  /// Gefundene Sternchen, bester Wert je Level (16 Einträge, je 0–2). Bleibt
  /// bei „Nochmal träumen“ erhalten, wie [sterneLevel] (Schema 3, 9.7).
  final List<int> fundeLevel;

  /// Anzahl der Level, in denen `level_tor_auf` gespielt wurde (≥ 0). Wird
  /// erst in Stufe 3 gezählt, steht aber schon im Schema (Schema 3, 9.7).
  final int torHinweise;

  /// Abgegebene Schäfchen, bester Wert je Level (16 Einträge, je 0–2). Bleibt
  /// bei „Nochmal träumen“ erhalten, wie [fundeLevel] (Schema 5, 11.8).
  final List<int> schaefchenLevel;

  /// Anzahl der Level, in denen `level_laterne`, ein `level_schaf_*` bzw.
  /// `versteck_start` gespielt wurde (je ≥ 0, Schema 5, 11.8).
  final int laterneHinweise;
  final int schafHinweise;
  final int versteckHinweise;

  /// Veraltet (Schema 1): gewähltes gutes Ende je Level. Wird nicht mehr
  /// gelesen oder verändert, aber unverändert mitgeschrieben, damit ein
  /// Rückschritt auf die alte Version nichts verliert (8.10).
  final List<String?> endeLevel;

  /// Schatzkästchen, Wahl je Level und getragene Items (Schema 2, 8.10).
  final ItemBestand itemBestand;

  /// Das einmalige Wölkchen „Grummel hat Geschenke bekommen!“ (`items_neu`)
  /// wurde gezeigt. Neues Profil `true`, migriertes `false`.
  final bool neuesGezeigt;
  final int grummelStufe;
  final int hoechsteGrummelStufe;
  final int reisen;
  final bool abspannGesehen;

  /// Zähler „Los!“ getippt je Minigame (F33).
  final Map<MinigameType, int> erklaerungen;
  final int hinweiseGesehen;
  final DateTime zuletztGespieltAm;

  /// Startwert für „Reihenfolge mischen“ (0 bis 2³¹ − 1), einmal festgelegt
  /// und nie geändert (auch nicht bei „Nochmal träumen“, Schema 4).
  final int mischSeed;

  /// Wie oft „Nochmal träumen“ gedrückt wurde (ab 0, Schema 4). Nicht
  /// [reisen]: das zählt beim Abspann, nicht bei „Nochmal träumen“.
  final int durchlauf;

  /// Ab diesem Level (1–16) kommen die neuen Spiele zuerst, `null` = leer.
  /// Wird einmal festgehalten, wenn ein Profil von vor Schema 4 zum ersten
  /// Mal geladen wird (dann `naechstesLevel`, außer die Reise ist fertig),
  /// und bei „Nochmal träumen“ geleert. Neue Profile: leer.
  final int? neueSpieleAb;

  /// Schatzkästchen: alle Items, Reihenfolge = Erhalt (8.10).
  List<String> get items => itemBestand.items;

  /// Gewähltes Item je Level dieser Reise (16 Einträge, `null` = keines).
  List<String?> get itemLevel => itemBestand.itemLevel;

  /// Getragene Items, je Slot höchstens eines.
  Map<ItemSlot, String> get getragen => itemBestand.getragen;

  /// Abgeleitet (nicht gespeichert): Anzahl Items im Schatzkästchen.
  int get itemAnzahl => items.length;

  /// Gibt es für [level] in dieser Reise noch ein Geschenk (nur beim ersten
  /// Schaffen, nicht in Level 16)?
  bool geschenkFaellig(int level) => itemBestand.geschenkFaellig(level);

  /// Hilfen, die für den Rest der Reise übrig sind (D15, 0–2). Gespeichert
  /// im Profil; fehlt das Feld (altes Profil), sind es 2.
  final int hilfen;

  /// Abgeleitet (nicht gespeichert): Summe der besten Rätsel-Sterne, der
  /// besten Sternchen-Funde und der besten Schäfchen (höchstens 8 je Level,
  /// [maxMutSterne] insgesamt).
  int get mutSterne => min(
    maxMutSterne,
    [
      ...sterneLevel,
      ...fundeLevel,
      ...schaefchenLevel,
    ].fold(0, (a, b) => a + b),
  );

  int get anzahlGeschafft => geschafft.where((g) => g).length;

  Profil copyWith({
    String? albtraumName,
    int? alter,
    Gruselstufe? gruselstufe,
    Map<MinigameType, int>? schwierigkeit,
    int? naechstesLevel,
    List<bool>? geschafft,
    List<int>? sterneLevel,
    List<int>? fundeLevel,
    int? torHinweise,
    List<int>? schaefchenLevel,
    int? laterneHinweise,
    int? schafHinweise,
    int? versteckHinweise,
    List<String?>? endeLevel,
    ItemBestand? itemBestand,
    bool? neuesGezeigt,
    int? grummelStufe,
    int? hoechsteGrummelStufe,
    int? reisen,
    bool? abspannGesehen,
    Map<MinigameType, int>? erklaerungen,
    int? hinweiseGesehen,
    int? hilfen,
    DateTime? zuletztGespieltAm,
    int? durchlauf,
    bool neueSpieleAbLeeren = false,
    int? neueSpieleAb,
  }) => Profil(
    slot: slot,
    angelegtAm: angelegtAm,
    name: name,
    figur: figur,
    haarfarbe: haarfarbe,
    begleiter: begleiter,
    albtraumName: albtraumName ?? this.albtraumName,
    alter: alter ?? this.alter,
    gruselstufe: gruselstufe ?? this.gruselstufe,
    schwierigkeit: schwierigkeit ?? this.schwierigkeit,
    naechstesLevel: naechstesLevel ?? this.naechstesLevel,
    geschafft: geschafft ?? this.geschafft,
    sterneLevel: sterneLevel ?? this.sterneLevel,
    fundeLevel: fundeLevel ?? this.fundeLevel,
    torHinweise: torHinweise ?? this.torHinweise,
    schaefchenLevel: schaefchenLevel ?? this.schaefchenLevel,
    laterneHinweise: laterneHinweise ?? this.laterneHinweise,
    schafHinweise: schafHinweise ?? this.schafHinweise,
    versteckHinweise: versteckHinweise ?? this.versteckHinweise,
    endeLevel: endeLevel ?? this.endeLevel,
    itemBestand: itemBestand ?? this.itemBestand,
    neuesGezeigt: neuesGezeigt ?? this.neuesGezeigt,
    grummelStufe: grummelStufe ?? this.grummelStufe,
    hoechsteGrummelStufe: hoechsteGrummelStufe ?? this.hoechsteGrummelStufe,
    reisen: reisen ?? this.reisen,
    abspannGesehen: abspannGesehen ?? this.abspannGesehen,
    erklaerungen: erklaerungen ?? this.erklaerungen,
    hinweiseGesehen: hinweiseGesehen ?? this.hinweiseGesehen,
    hilfen: hilfen ?? this.hilfen,
    zuletztGespieltAm: zuletztGespieltAm ?? this.zuletztGespieltAm,
    mischSeed: mischSeed,
    durchlauf: durchlauf ?? this.durchlauf,
    neueSpieleAb: neueSpieleAbLeeren
        ? null
        : neueSpieleAb ?? this.neueSpieleAb,
  );

  /// Level [level] (1–16) ist geschafft: Häkchen setzen, Sterne nur
  /// erhöhen (Maximum, nie abziehen), „Weiter träumen“ springt auf das
  /// nächste Level (höchstens 16). Wiederholte Level setzen den Fortschritt
  /// nie zurück.
  Profil mitLevelGeschafft({
    required int level,
    required int sterne,
    int funde = 0,
    int schaefchen = 0,
    required DateTime jetzt,
  }) {
    final i = level.clamp(1, anzahlLevel) - 1;
    final g = [...geschafft]..[i] = true;
    final s = [...sterneLevel];
    s[i] = s[i] > sterne.clamp(0, 4) ? s[i] : sterne.clamp(0, 4);
    final next = (level + 1).clamp(1, anzahlLevel);
    return copyWith(
      geschafft: g,
      sterneLevel: s,
      fundeLevel: _mitBestem(fundeLevel, i, funde),
      schaefchenLevel: _mitBestem(schaefchenLevel, i, schaefchen),
      naechstesLevel: next > naechstesLevel ? next : naechstesLevel,
      hilfen: hilfenNachLevel(level, hilfen, hilfenMaxFuer(alter)),
      zuletztGespieltAm: jetzt,
    );
  }

  /// [werte] mit `max(alt, neu)` an Stelle [i] (0-basiert), nie weniger als
  /// vorher. Den Höchstwert je Level begrenzt der Konstruktor.
  static List<int> _mitBestem(List<int> werte, int i, int neu) =>
      [...werte]..[i] = max(werte[i], neu);

  /// Eine Hilfe wurde verbraucht (D15): Vorrat −1, nie unter 0.
  Profil mitHilfeVerbraucht() => hilfen <= 0 ? this : copyWith(hilfen: hilfen - 1);

  /// Level [level] (1–16) ist geschafft, inklusive Geschenk (8.10,
  /// Speicherzeitpunkt „Item gewählt“): Häkchen, Sterne als Maximum,
  /// `items`, `getragen`, `itemLevel[N]`, nächstes Level, `grummelStufe` und
  /// `hoechsteGrummelStufe` (4.1/4.2).
  ///
  /// [itemId] ist in Level 1–15 ein Pool-Item, in Level 16 das Nachtlicht;
  /// `null`, leer oder ungültig ergibt nur den Fortschritt. Ein Geschenk
  /// gibt es nur beim ersten Schaffen je Reise (4.6): Wiederholungen ändern
  /// Kästchen und Getragenes nicht.
  Profil mitLevelEnde({
    required int level,
    required int sterne,
    int funde = 0,
    int schaefchen = 0,
    String? itemId,
    required DateTime jetzt,
  }) {
    final i = level.clamp(1, anzahlLevel) - 1;
    final g = [...geschafft]..[i] = true;
    final s = [...sterneLevel];
    s[i] = s[i] > sterne.clamp(0, 4) ? s[i] : sterne.clamp(0, 4);
    final next = (level + 1).clamp(1, anzahlLevel);
    final stufe = grummelStufe > stufeNachLevel(level)
        ? grummelStufe
        : stufeNachLevel(level);
    return copyWith(
      geschafft: g,
      sterneLevel: s,
      fundeLevel: _mitBestem(fundeLevel, i, funde),
      schaefchenLevel: _mitBestem(schaefchenLevel, i, schaefchen),
      itemBestand: itemId == null
          ? itemBestand
          : itemBestand.mitGeschenk(level, itemId),
      naechstesLevel: next > naechstesLevel ? next : naechstesLevel,
      grummelStufe: stufe,
      hoechsteGrummelStufe: hoechsteGrummelStufe > stufe
          ? hoechsteGrummelStufe
          : stufe,
      hilfen: hilfenNachLevel(level, hilfen, hilfenMaxFuer(alter)),
      zuletztGespieltAm: jetzt,
    );
  }

  /// Schatzkästchen, Tippen (8.5.5): getragenes Item aus-, sonst anziehen.
  /// Ein Item im selben Slot geht ins Kästchen zurück, nichts geht
  /// verloren. Unbekannte oder nicht besessene Items ändern nichts.
  Profil mitItemUmgeschaltet(String itemId, {required DateTime jetzt}) =>
      copyWith(
        itemBestand: itemBestand.umgeschaltet(itemId),
        zuletztGespieltAm: jetzt,
      );

  /// Item anziehen (ersetzt das im selben Slot).
  Profil mitItemAngezogen(String itemId, {required DateTime jetzt}) =>
      copyWith(
        itemBestand: itemBestand.angezogen(itemId),
        zuletztGespieltAm: jetzt,
      );

  /// Slot leeren, das Item bleibt im Kästchen.
  Profil mitItemAusgezogen(ItemSlot slot, {required DateTime jetzt}) =>
      copyWith(
        itemBestand: itemBestand.ausgezogen(slot),
        zuletztGespieltAm: jetzt,
      );

  /// Das einmalige Wölkchen `items_neu` wurde gezeigt.
  Profil mitNeuesGezeigt() => copyWith(neuesGezeigt: true);

  /// Abspann gesehen (4.8/4.9): Reise abgeschlossen, Grummel ist
  /// Traumwächter.
  Profil mitAbspannFertig({required DateTime jetzt}) => copyWith(
    abspannGesehen: true,
    reisen: reisen + 1,
    grummelStufe: traumwaechterStufe,
    hoechsteGrummelStufe: traumwaechterStufe,
    naechstesLevel: anzahlLevel,
    zuletztGespieltAm: jetzt,
  );

  /// „Nochmal träumen“ (4.9, D6, 8.5.6): Level 1, Grummel wieder Schatten
  /// und ohne getragene Items. Mut-Sterne und das Schatzkästchen bleiben,
  /// `abspannGesehen` bleibt; die Wahl je Level beginnt neu.
  Profil nochmalTraeumen({required DateTime jetzt}) => copyWith(
    naechstesLevel: 1,
    grummelStufe: 0,
    hilfen: hilfenStartFuer(alter),
    durchlauf: durchlauf + 1,
    neueSpieleAbLeeren: true,
    itemBestand: itemBestand.nochmalTraeumen(),
    zuletztGespieltAm: jetzt,
  );

  /// Repariert ein Schema-2-Profil, das 1.2.0+12 aus einer späteren Reise
  /// falsch umgestellt hat (R4-02/D14): nur Items im Kästchen, laufende
  /// Reise vergibt wieder Geschenke. Gibt [this] (identisch) zurück, wenn
  /// nichts zu tun ist; löscht nie Items, Sterne oder Häkchen. Nach der
  /// Reparatur trifft das Kennzeichen nicht mehr zu, ein zweiter Aufruf
  /// ändert nichts.
  Profil repariertNachFalscherMigration() {
    if (reisen < 1 || reiseFertig) return this;
    final neu = itemBestand.repariertNachFalscherMigration(
      slot: slot,
      geschafft: geschafft,
      reiseFertig: abspannGesehen,
    );
    return neu == null ? this : copyWith(itemBestand: neu);
  }

  /// Reise fertig, neue noch nicht gestartet (A2/Mut-Buch, 4.9).
  bool get reiseFertig => abspannGesehen && grummelStufe >= traumwaechterStufe;

  Map<String, Object?> toJson() => {
    'slot': slot,
    'angelegtAm': angelegtAm.toUtc().toIso8601String(),
    'name': name,
    'figur': figur.name,
    'haarfarbe': haarfarbe.name,
    'begleiter': begleiter.name,
    'albtraumName': albtraumName,
    'alter': alter,
    'gruselstufe': gruselstufe.name,
    // 7 = Rang-Skala R0–R6 (UX-Spec (Vault) 8.7); ohne Marke sind die Werte
    // alte Stufen 0–2 und werden beim Lesen migriert (8.10, Punkt 1).
    'rangSkala': 7,
    'schwierigkeit': {
      for (final e in schwierigkeit.entries) e.key.name: e.value,
    },
    'naechstesLevel': naechstesLevel,
    'geschafft': geschafft,
    'sterneLevel': sterneLevel,
    'fundeLevel': fundeLevel,
    'torHinweise': torHinweise,
    'schaefchenLevel': schaefchenLevel,
    'laterneHinweise': laterneHinweise,
    'schafHinweise': schafHinweise,
    'versteckHinweise': versteckHinweise,
    'endeLevel': endeLevel,
    ...itemBestand.toJson(),
    'neuesGezeigt': neuesGezeigt,
    'grummelStufe': grummelStufe,
    'hoechsteGrummelStufe': hoechsteGrummelStufe,
    'reisen': reisen,
    'abspannGesehen': abspannGesehen,
    'hilfen': hilfen,
    'hilfenRegel': hilfenRegelVersion,
    'erklaerungen': {for (final e in erklaerungen.entries) e.key.name: e.value},
    'hinweiseGesehen': hinweiseGesehen,
    'zuletztGespieltAm': zuletztGespieltAm.toUtc().toIso8601String(),
    'mischSeed': mischSeed,
    'durchlauf': durchlauf,
    'neueSpieleAb': neueSpieleAb,
  };

  /// Streng: jeder Verstoß gegen 3.11 wirft eine [FormatException]. Der
  /// Aufrufer behandelt das als defekte Daten.
  ///
  /// [schema] ist die `schemaVersion` des Dokuments. Bei 1 werden die Items
  /// deterministisch aus den geschafften Leveln erzeugt (8.10, Migration),
  /// bei 2 bis 5 gelesen und geprüft (3 kennt zusätzlich Funde und
  /// Tor-Hinweise, 4 die Felder für „Reihenfolge mischen“, 5 Schäfchen und
  /// ihre Hinweis-Zähler; fehlt etwas, gelten die Vorgaben).
  factory Profil.fromJson(Object? json, {int schema = profilSchemaVersion}) {
    if (json is! Map) throw const FormatException('Profil ist kein Objekt');

    T feld<T>(String key) {
      final v = json[key];
      if (v is! T) throw FormatException('Feld $key fehlt oder falscher Typ');
      return v;
    }

    int zahl(String key, int min, int max) {
      final v = feld<int>(key);
      if (v < min || v > max) throw FormatException('Feld $key außerhalb');
      return v;
    }

    E aufzaehlung<E extends Enum>(String key, List<E> values) {
      final v = feld<String>(key);
      for (final e in values) {
        if (e.name == v) return e;
      }
      throw FormatException('Feld $key unbekannt: $v');
    }

    String namen(String key) {
      final v = feld<String>(key);
      if (!PlayerSetup.isValidName(v)) {
        throw FormatException('Name $key ungültig');
      }
      return v;
    }

    DateTime datum(String key) {
      final v = DateTime.tryParse(feld<String>(key));
      if (v == null) throw FormatException('Datum $key ungültig');
      return v;
    }

    /// Review R1-11: Länge wird auf [anzahlLevel] gebracht (zu kurz: mit
    /// [standard] aufgefüllt, zu lang: abgeschnitten), ungültige Einträge
    /// ersetzen den Standardwert. Eine geänderte Level-Anzahl kostet damit
    /// kein Profil.
    List<T> liste<T>(
      String key,
      bool Function(Object?) ok, {
      required T Function() standard,
    }) {
      final roh = json[key];
      final v = roh is List ? roh : const [];
      return [
        for (var i = 0; i < anzahlLevel; i++)
          if (i < v.length && ok(v[i])) v[i] as T else standard(),
      ];
    }

    /// Werte je Level: Fehlt das Feld (altes Profil), sind es lauter 0. Werte
    /// außerhalb 0–[max] werden begrenzt, Unbrauchbares wird 0 (kein Absturz).
    List<int> werteJeLevel(String key, int max) => [
      for (final x in liste<Object?>(key, (_) => true, standard: () => 0))
        x is int ? x.clamp(0, max) : 0,
    ];

    /// Zähler ab 0: fehlt er oder ist er unbrauchbar, ist es 0.
    int zaehler(String key) {
      final v = json[key];
      return v is int ? v.clamp(0, 1 << 30) : 0;
    }

    /// Review R1-11: fehlende Einträge (neues Minigame) bekommen den
    /// Standardwert, unbekannte Einträge fallen weg, Werte werden geklemmt.
    Map<MinigameType, int> zuordnung(String key, int min, int max) {
      final roh = json[key];
      final v = roh is Map ? roh : const {};
      return {
        for (final t in MinigameType.values)
          t: (v[t.name] is int
                  ? v[t.name] as int
                  : min)
              .clamp(min, max),
      };
    }

    // Ränge R0–R6. Fehlende Einträge (neues Minigame) bekommen den Startrang
    // des Alters; Werte ohne Rang-Marke sind alte Stufen 0–2 und werden mit
    // `rangAusAlterStufe` migriert (8.10, Punkt 1).
    Map<MinigameType, int> raenge() {
      final roh = json['schwierigkeit'];
      final v = roh is Map ? roh : const {};
      final neu = json['rangSkala'] == 7;
      final alteTypen = MinigameType.values.take(8).toSet();
      final alterWert = (json['alter'] is int ? json['alter'] as int : minAlter)
          .clamp(minAlter, maxAlter);
      return {
        for (final t in MinigameType.values)
          t: () {
            final start = startRang(t, alterWert);
            final x = v[t.name];
            if (x is! int) return start;
            if (neu) return x.clamp(0, rangMax);
            return alteTypen.contains(t) ? rangAusAlterStufe(x, start) : start;
          }(),
      };
    }

    // Review R1-11: Alter wird geklemmt, nicht verworfen — ein alter Wert
    // (z. B. 3 nach einer Grenzänderung) darf kein Profil kosten.
    final alter = (json['alter'] is int ? json['alter'] as int : minAlter)
        .clamp(minAlter, maxAlter);
    final slotNr = zahl('slot', 1, maxProfile);
    final geschafftListe = liste<bool>(
      'geschafft',
      (x) => x is bool,
      standard: () => false,
    );
    final abspann = feld<bool>('abspannGesehen');
    final migriert = schema < 2;
    final reisenZahl = zahl('reisen', 0, 1 << 30);
    final stufeGelesen = zahl('grummelStufe', 0, 8);
    return Profil(
      slot: slotNr,
      angelegtAm: datum('angelegtAm'),
      name: namen('name'),
      figur: aufzaehlung('figur', Figur.values),
      haarfarbe: aufzaehlung('haarfarbe', Haarfarbe.values),
      begleiter: aufzaehlung('begleiter', Begleiter.values),
      albtraumName: namen('albtraumName'),
      alter: alter,
      gruselstufe: aufzaehlung('gruselstufe', Gruselstufe.values),
      schwierigkeit: raenge(),
      naechstesLevel: zahl('naechstesLevel', 1, anzahlLevel),
      geschafft: geschafftListe,
      sterneLevel: liste<int>(
        'sterneLevel',
        (x) => x is int && x >= 0 && x <= 4,
        standard: () => 0,
      ),
      // Schema 3.
      fundeLevel: werteJeLevel('fundeLevel', maxFundeJeLevel),
      torHinweise: zaehler('torHinweise'),
      // Schema 5.
      schaefchenLevel: werteJeLevel('schaefchenLevel', maxSchaefchenJeLevel),
      laterneHinweise: zaehler('laterneHinweise'),
      schafHinweise: zaehler('schafHinweise'),
      versteckHinweise: zaehler('versteckHinweise'),
      endeLevel: liste<String?>(
        'endeLevel',
        (x) => x == null || x is String,
        standard: () => null,
      ),
      itemBestand: migriert
          ? ItemBestand.migriere(
              slot: slotNr,
              geschafft: geschafftListe,
              reiseFertig: abspann,
              // D14: mindestens eine Reise fertig und die laufende noch
              // nicht: Items nur ins Kästchen.
              nurKaestchen:
                  reisenZahl >= 1 &&
                  !(abspann && stufeGelesen >= traumwaechterStufe),
            )
          : ItemBestand.ausJson(
              json['items'],
              json['itemLevel'],
              json['getragen'],
            ),
      neuesGezeigt: migriert ? false : json['neuesGezeigt'] != false,
      grummelStufe: zahl('grummelStufe', 0, 8),
      hoechsteGrummelStufe: zahl('hoechsteGrummelStufe', 0, 8),
      reisen: zahl('reisen', 0, 1 << 30),
      abspannGesehen: abspann,
      erklaerungen: zuordnung('erklaerungen', 0, 1 << 30),
      hinweiseGesehen: zahl('hinweiseGesehen', 0, 1 << 30),
      // Ohne Schemawechsel: Fehlt `hilfen` oder ist es kaputt, gilt der
      // Höchstwert. D16: Ein Profil ohne `hilfenRegel` (vor 1.4.0) unter 6
      // wird einmalig auf 4 aufgefüllt; danach steht die Marke in der Datei.
      hilfen: json['hilfen'] is int && json['hilfenRegel'] is int
          ? (json['hilfen'] as int).clamp(0, hilfenMaxFuer(alter))
          : (json['hilfen'] is int && alter >= hilfenAlterGrenze
                ? (json['hilfen'] as int).clamp(0, hilfenMaxFuer(alter))
                : hilfenStartFuer(alter)),
      zuletztGespieltAm: datum('zuletztGespieltAm'),
      // Schema 4: fehlt das Feld (Profil von vor dem Update), wird der Wert
      // aus gespeicherten Werten abgeleitet; Zahlen außerhalb werden begrenzt.
      mischSeed: json['mischSeed'] is int
          ? (json['mischSeed'] as int).clamp(0, maxMischSeed)
          : null,
      durchlauf: json['durchlauf'] is int
          ? (json['durchlauf'] as int).clamp(0, 1 << 30)
          : 0,
      // Ohne `durchlauf` (Profil von vor dem Update) einmal festhalten: bei
      // laufender Reise das nächste Level, bei fertiger Reise leer. Der
      // Aufrufer speichert dann sofort ([profilBrauchtSpeichern]).
      neueSpieleAb: json['durchlauf'] is int
          ? (json['neueSpieleAb'] is int ? json['neueSpieleAb'] as int : null)
          : (abspann && stufeGelesen >= traumwaechterStufe
                ? null
                : zahl('naechstesLevel', 1, anzahlLevel)),
    );
  }

  /// Das Roh-Dokument eines Profils kommt von vor Schema 4 (ohne
  /// `durchlauf`): [Profil.fromJson] hat `mischSeed` und `neueSpieleAb`
  /// abgeleitet, das Profil muss sofort neu gespeichert werden.
  static bool brauchtFesthalten(Object? json) =>
      json is Map && json['durchlauf'] is! int;
}
