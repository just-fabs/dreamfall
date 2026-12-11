import 'dart:math';

/// Die 7 Slots am Sprite (UX-Spec (Vault) 8.5.1). Je Slot trägt Grummel
/// höchstens ein Item.
enum ItemSlot {
  kopf('Kopf'),
  gesicht('Gesicht'),
  hals('Hals'),
  koerper('Körper'),
  hand('Hand'),
  fuesse('Füße'),
  daneben('Daneben');

  const ItemSlot(this.anzeige);

  /// Anzeigename (Slot-Zeile auf der Karte).
  final String anzeige;

  /// Sprech-ID der Reaktion, wenn ein Item in diesem Slot gewählt wurde
  /// (`item_kopf` … `item_daneben`, 8.9.1).
  String get sprechId => 'item_$name';

  /// Slot zu einem gespeicherten Namen, sonst `null`.
  static ItemSlot? ausName(Object? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    return null;
  }
}

/// Ein Item (Geschenk) aus dem Pool (UX-Spec (Vault) 8.5.2).
class Item {
  const Item(this.id, this.name, this.slot, {this.zeilen = const []});

  /// Stabile ID, z. B. `sonnenbrille`. Wird gespeichert.
  final String id;

  /// Ein Wort für Wölkchen und Sprache (`ilabel_<id>`).
  final String name;

  final ItemSlot slot;

  /// Anzeigename auf der Karte, höchstens 2 Zeilen (leer = [name]).
  final List<String> zeilen;

  /// Sprech-ID des Namens (`ilabel_<id>`); das Nachtlicht hat keine.
  String? get sprechId => id == nachtlichtId ? null : 'ilabel_$id';

  /// Anzeigetext mit Zeilenumbruch.
  String get anzeigeText => zeilen.isEmpty ? name : zeilen.join('\n');

  @override
  String toString() => 'Item($id)';
}

/// ID des 16. Items: wird im Finale geschenkt (keine Wahl, nicht im Pool).
const nachtlichtId = 'nachtlicht';

/// Das Nachtlicht (Slot `hand`), Geschenk im Finale (8.5.1). Gehört zu
/// keiner Auswahl, ist aber ein gültiges Item im Schatzkästchen.
const nachtlicht = Item(nachtlichtId, 'Nachtlicht', ItemSlot.hand);

/// Der Pool: 28 Items, 4 je Slot (8.5.2). Zipfelmütze und Schleife sind
/// Story-Look und gehören nicht hierher (Entscheidung D9).
const itemPool = <Item>[
  Item('krone', 'Krone', ItemSlot.kopf),
  Item('partyhut', 'Partyhut', ItemSlot.kopf),
  Item('kochmuetze', 'Kochmütze', ItemSlot.kopf, zeilen: ['Koch-', 'mütze']),
  Item('eimer', 'Eimer', ItemSlot.kopf),
  Item(
    'sonnenbrille',
    'Sonnenbrille',
    ItemSlot.gesicht,
    zeilen: ['Sonnen-', 'brille'],
  ),
  Item(
    'clownsnase',
    'Clownsnase',
    ItemSlot.gesicht,
    zeilen: ['Clowns-', 'nase'],
  ),
  Item(
    'taucherbrille',
    'Taucherbrille',
    ItemSlot.gesicht,
    zeilen: ['Taucher-', 'brille'],
  ),
  Item('schnuller', 'Schnuller', ItemSlot.gesicht),
  Item('schal', 'Schal', ItemSlot.hals),
  Item('fliege', 'Fliege', ItemSlot.hals),
  Item('medaille', 'Medaille', ItemSlot.hals),
  Item('glocke', 'Glöckchen', ItemSlot.hals),
  Item('rucksack', 'Rucksack', ItemSlot.koerper),
  Item(
    'schwimmring',
    'Schwimmring',
    ItemSlot.koerper,
    zeilen: ['Schwimm-', 'ring'],
  ),
  Item(
    'feenfluegel',
    'Feenflügel',
    ItemSlot.koerper,
    zeilen: ['Feen-', 'flügel'],
  ),
  Item(
    'sternenpulli',
    'Sternenpulli',
    ItemSlot.koerper,
    zeilen: ['Sternen-', 'pulli'],
  ),
  Item('zauberstab', 'Zauberstab', ItemSlot.hand, zeilen: ['Zauber-', 'stab']),
  Item('luftballon', 'Luftballon', ItemSlot.hand, zeilen: ['Luft-', 'ballon']),
  Item('eis', 'Eis', ItemSlot.hand),
  Item('gummiente', 'Gummiente', ItemSlot.hand, zeilen: ['Gummi-', 'ente']),
  Item(
    'gummistiefel',
    'Gummistiefel',
    ItemSlot.fuesse,
    zeilen: ['Gummi-', 'stiefel'],
  ),
  Item('hausschuhe', 'Hausschuhe', ItemSlot.fuesse, zeilen: ['Haus-', 'schuhe']),
  Item('flossen', 'Flossen', ItemSlot.fuesse),
  Item(
    'rollschuhe',
    'Rollschuhe',
    ItemSlot.fuesse,
    zeilen: ['Roll-', 'schuhe'],
  ),
  Item(
    'kuscheltier',
    'Kuscheltier',
    ItemSlot.daneben,
    zeilen: ['Kuschel-', 'tier'],
  ),
  Item(
    'seifenblasen',
    'Seifenblasen',
    ItemSlot.daneben,
    zeilen: ['Seifen-', 'blasen'],
  ),
  Item('drachen', 'Drachen', ItemSlot.daneben, zeilen: ['Papier-', 'drachen']),
  Item(
    'kakaotasse',
    'Kakaotasse',
    ItemSlot.daneben,
    zeilen: ['Kakao-', 'tasse'],
  ),
];

/// Das Schatzkästchen fasst höchstens 28 Pool-Items plus Nachtlicht (8.10).
const maxItems = 29;

/// Item zu einer gespeicherten ID (Pool oder Nachtlicht); `null`, wenn
/// unbekannt.
Item? itemMitId(Object? id) {
  if (id is! String) return null;
  if (id == nachtlichtId) return nachtlicht;
  for (final i in itemPool) {
    if (i.id == id) return i;
  }
  return null;
}

/// Alle Pool-Items eines Slots (immer 4).
List<Item> itemsImSlot(ItemSlot slot) => [
  for (final i in itemPool)
    if (i.slot == slot) i,
];

/// Gewicht eines leeren Slots gegenüber einem belegten (8.5.3).
const gewichtSlotLeer = 3.0;

/// Gewicht eines Items, das schon im Schatzkästchen liegt (8.5.3).
const gewichtSchonBesessen = 0.33;

/// Zieht die 3 Items für ein Levelende (8.5.3). Immer 3 verschiedene Items.
///
/// Regeln, in dieser Rangfolge:
/// 1. 3 verschiedene Slots, kein getragenes Item, nichts aus [ausschluss]
///    (die 3 des vorigen Levels).
/// 2. Gewichte: Slot leer ×3, belegt ×1; schon im Kästchen ([besitz]) ×0,33.
/// 3. Wird der Pool knapp, werden die Regeln stufenweise gelockert (erst der
///    Ausschluss, dann die Slot-Vielfalt, zuletzt „getragen“), damit es nie
///    weniger als 3 sind und nie ein Fehlertext nötig ist.
///
/// Deterministisch: gleicher [rng]-Zustand und gleiche Eingaben ergeben
/// dieselbe Auswahl in derselben Reihenfolge.
List<Item> zieheItems(
  Random rng, {
  Set<String> besitz = const {},
  Map<ItemSlot, String> getragen = const {},
  Set<String> ausschluss = const {},
}) {
  final getragenIds = getragen.values.toSet();
  final gewaehlt = <Item>[];

  // (ausschlussBeachten, slotsVerschieden, getragenBeachten)
  const stufen = [
    (true, true, true),
    (false, true, true),
    (true, false, true),
    (false, false, true),
    (false, false, false),
  ];

  for (final (mitAusschluss, verschieden, mitGetragen) in stufen) {
    while (gewaehlt.length < 3) {
      final kandidaten = [
        for (final i in itemPool)
          if (!gewaehlt.contains(i) &&
              (!mitAusschluss || !ausschluss.contains(i.id)) &&
              (!mitGetragen || !getragenIds.contains(i.id)) &&
              (!verschieden || !gewaehlt.any((g) => g.slot == i.slot)))
            i,
      ];
      if (kandidaten.isEmpty) break;
      final gewichte = [
        for (final i in kandidaten)
          (getragen.containsKey(i.slot) ? 1.0 : gewichtSlotLeer) *
              (besitz.contains(i.id) ? gewichtSchonBesessen : 1.0),
      ];
      gewaehlt.add(kandidaten[_gewichtet(rng, gewichte)]);
    }
    if (gewaehlt.length >= 3) break;
  }
  return gewaehlt;
}

/// Index nach Gewicht (alle > 0).
int _gewichtet(Random rng, List<double> gewichte) {
  final summe = gewichte.fold<double>(0, (a, b) => a + b);
  var r = rng.nextDouble() * summe;
  for (var i = 0; i < gewichte.length; i++) {
    r -= gewichte[i];
    if (r < 0) return i;
  }
  return gewichte.length - 1;
}
