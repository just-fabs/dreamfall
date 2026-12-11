import 'dart:math';

import 'package:dreamfall/core/items.dart';

/// Anzahl der Level mit Item (1–16, Level 16 = Nachtlicht).
const _itemLevelAnzahl = 16;

/// Alles, was ein Profil an Items besitzt (UX-Spec (Vault) 8.10). Reines
/// Wertobjekt, ohne Profil und ohne Grafik.
class ItemBestand {
  ItemBestand({
    Iterable<String> items = const [],
    List<String?>? itemLevel,
    Map<ItemSlot, String> getragen = const {},
  }) : items = List.unmodifiable(items),
       itemLevel = List.unmodifiable(
         itemLevel ?? List<String?>.filled(_itemLevelAnzahl, null),
       ),
       getragen = Map.unmodifiable(getragen);

  /// Das Schatzkästchen: Reihenfolge = Erhalt, keine Duplikate.
  final List<String> items;

  /// Gewähltes Item je Level dieser Reise (16 Einträge, `null` = keines).
  final List<String?> itemLevel;

  /// Aktuell getragen, je Slot höchstens eines.
  final Map<ItemSlot, String> getragen;

  /// Liest und prüft rohe JSON-Werte (8.10, Punkt 6). Wirft nie: unbekannte
  /// IDs, Duplikate, Slot-Verletzungen und getragene Items ohne Eintrag im
  /// Kästchen fallen weg, der Rest bleibt.
  factory ItemBestand.ausJson(
    Object? items,
    Object? itemLevel,
    Object? getragen,
  ) {
    final kasten = <String>[];
    if (items is List) {
      for (final x in items) {
        final i = itemMitId(x);
        if (i == null || kasten.contains(i.id)) continue;
        if (kasten.length >= maxItems) break;
        kasten.add(i.id);
      }
    }
    final proLevel = <String?>[
      for (var n = 0; n < _itemLevelAnzahl; n++)
        if (itemLevel is List &&
            n < itemLevel.length &&
            itemMitId(itemLevel[n]) != null)
          itemLevel[n] as String
        else
          null,
    ];
    final traegt = <ItemSlot, String>{};
    if (getragen is Map) {
      for (final slot in ItemSlot.values) {
        final i = itemMitId(getragen[slot.name]);
        if (i != null && i.slot == slot && kasten.contains(i.id)) {
          traegt[slot] = i.id;
        }
      }
    }
    return ItemBestand(items: kasten, itemLevel: proLevel, getragen: traegt);
  }

  Map<String, Object?> toJson() => {
    'items': items,
    'itemLevel': itemLevel,
    // Feste Slot-Reihenfolge, damit der gespeicherte Text stabil bleibt.
    'getragen': {
      for (final s in ItemSlot.values)
        if (getragen.containsKey(s)) s.name: getragen[s]!,
    },
  };

  /// Migration Schema 1 → 2 (8.10, Punkt 3). Für jedes geschaffte Level
  /// 1–15 wird deterministisch ein Item gezogen (`Random(slot * 1000 + N)`,
  /// Regeln aus 8.5.3 ohne „voriges Level“); spätere Level überschreiben
  /// frühere im selben Slot, die früheren bleiben im Kästchen. Mit
  /// [reiseFertig] (Level 16 geschafft oder Abspann gesehen) kommt das
  /// Nachtlicht dazu.
  ///
  /// Läuft schon eine **spätere Reise** ([nurKaestchen], D14: mindestens
  /// eine Reise fertig und die laufende nicht), landen die Items nur im
  /// Schatzkästchen. `getragen` und `itemLevel` bleiben leer, damit die
  /// laufende Reise weiter Geschenke vergibt (wie bei „Nochmal träumen“,
  /// 8.5.6). Schema 1 setzte `geschafft` bei „Nochmal träumen“ nie zurück,
  /// die Häkchen gehören also teils zur früheren Reise.
  ///
  /// Gleiche Eingabe ergibt immer dasselbe Ergebnis, [geschafft] darf
  /// beliebig kurz sein.
  factory ItemBestand.migriere({
    required int slot,
    required List<bool> geschafft,
    required bool reiseFertig,
    bool nurKaestchen = false,
  }) {
    final kasten = <String>[];
    final proLevel = List<String?>.filled(_itemLevelAnzahl, null);
    final traegt = <ItemSlot, String>{};
    for (var n = 1; n <= _itemLevelAnzahl - 1; n++) {
      if (n > geschafft.length || !geschafft[n - 1]) continue;
      final rng = Random(slot * 1000 + n);
      // Schon Erhaltenes wird übersprungen: die Migration schenkt nie
      // doppelt (der Pool hat 28 Items, es gibt höchstens 15 Level).
      final wahl = zieheItems(
        rng,
        besitz: kasten.toSet(),
        getragen: traegt,
        ausschluss: kasten.toSet(),
      ).first;
      if (!kasten.contains(wahl.id)) kasten.add(wahl.id);
      proLevel[n - 1] = wahl.id;
      traegt[wahl.slot] = wahl.id;
    }
    final fertig =
        reiseFertig || (geschafft.length >= _itemLevelAnzahl && geschafft[15]);
    if (fertig) {
      kasten.add(nachtlichtId);
      proLevel[_itemLevelAnzahl - 1] = nachtlichtId;
    }
    if (nurKaestchen) return ItemBestand(items: kasten);
    return ItemBestand(items: kasten, itemLevel: proLevel, getragen: traegt);
  }

  /// Reparatur für Profile, die 1.2.0+12 aus einer **späteren Reise** falsch
  /// umgestellt hat (R4-02): volle `itemLevel` und getragene Items, obwohl
  /// die laufende Reise noch Geschenke vergeben soll.
  ///
  /// Sicheres Kennzeichen: `itemLevel` ist **genau** das, was die alte
  /// Migration deterministisch (`Random(slot * 1000 + N)`) für die
  /// geschafften Level ergibt, und das Kästchen enthält diese Items. Ein
  /// Profil, das wirklich gespielt wurde, trifft das nie (die Geschenke
  /// kommen aus anderen Zufallsfolgen und füllen nicht alle Level).
  ///
  /// Gibt bei einem Treffer den reparierten Bestand zurück, sonst `null`.
  /// Das Kästchen bleibt vollständig. `getragen` wird nur geleert, wenn es
  /// unverändert dem Stand der alten Migration entspricht (hat das Kind
  /// selbst umgezogen, bleibt seine Wahl).
  ItemBestand? repariertNachFalscherMigration({
    required int slot,
    required List<bool> geschafft,
    required bool reiseFertig,
  }) {
    final alt = ItemBestand.migriere(
      slot: slot,
      geschafft: geschafft,
      reiseFertig: reiseFertig,
    );
    // Mindestens fünf Level: ein Zufallstreffer bei wenigen ist möglich.
    final zahl = alt.itemLevel.take(_itemLevelAnzahl - 1).nonNulls.length;
    if (zahl < 5) return null;
    for (var n = 0; n < _itemLevelAnzahl; n++) {
      if (itemLevel[n] != alt.itemLevel[n]) return null;
    }
    for (final id in alt.items) {
      if (!items.contains(id)) return null;
    }
    final gleichGetragen =
        getragen.length == alt.getragen.length &&
        alt.getragen.entries.every((e) => getragen[e.key] == e.value);
    return ItemBestand(
      items: items,
      getragen: gleichGetragen ? const {} : getragen,
    );
  }

  /// Gibt es für dieses Level (1–15) in dieser Reise noch ein Geschenk?
  /// Nur beim ersten Schaffen (4.6), Level 16 schenkt das Finale.
  bool geschenkFaellig(int level) =>
      level >= 1 && level < _itemLevelAnzahl && itemLevel[level - 1] == null;

  /// Das Item, das beim Anziehen von [neu] ins Kästchen „zurückwandert“
  /// (Slot war belegt), sonst `null`.
  Item? ersetzt(Item neu) {
    final alt = getragen[neu.slot];
    return alt == null || alt == neu.id ? null : itemMitId(alt);
  }

  bool besitzt(String id) => items.contains(id);

  bool traegtItem(String id) => getragen.values.contains(id);

  /// Geschenk für [level] (1–16): Item ins Kästchen (nie doppelt), im Slot
  /// anziehen, `itemLevel` setzen. Level 1–15 nur mit Pool-Item, Level 16
  /// nur mit dem Nachtlicht, nur beim ersten Mal je Reise. Sonst
  /// unverändert.
  ItemBestand mitGeschenk(int level, String itemId) {
    final item = itemMitId(itemId);
    if (item == null || level < 1 || level > _itemLevelAnzahl) return this;
    if ((level == _itemLevelAnzahl) != (item.id == nachtlichtId)) return this;
    if (itemLevel[level - 1] != null) return this;
    final l = [...itemLevel]..[level - 1] = item.id;
    return ItemBestand(
      items: besitzt(item.id) ? items : [...items, item.id],
      itemLevel: l,
      getragen: {...getragen, item.slot: item.id},
    );
  }

  /// Anziehen im Schatzkästchen: nur Besitz, ersetzt das Item im selben Slot
  /// (das alte bleibt im Kästchen).
  ItemBestand angezogen(String itemId) {
    final item = itemMitId(itemId);
    if (item == null || !besitzt(item.id)) return this;
    return ItemBestand(
      items: items,
      itemLevel: itemLevel,
      getragen: {...getragen, item.slot: item.id},
    );
  }

  /// Ausziehen: der Slot wird leer, das Item bleibt im Kästchen.
  ItemBestand ausgezogen(ItemSlot slot) {
    if (!getragen.containsKey(slot)) return this;
    return ItemBestand(
      items: items,
      itemLevel: itemLevel,
      getragen: {...getragen}..remove(slot),
    );
  }

  /// Tippen im Schatzkästchen (8.5.5): getragen → ausziehen, sonst anziehen.
  ItemBestand umgeschaltet(String itemId) {
    final item = itemMitId(itemId);
    if (item == null) return this;
    return traegtItem(item.id) ? ausgezogen(item.slot) : angezogen(item.id);
  }

  /// „Nochmal träumen“ (8.5.6): Kästchen bleibt, nichts getragen, die Wahl je
  /// Level beginnt neu.
  ItemBestand nochmalTraeumen() => ItemBestand(items: items);
}
