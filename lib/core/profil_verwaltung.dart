import 'dart:async';
import 'dart:math';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/minigames/puzzle.dart';

/// Hält den geladenen Stand im Speicher und schreibt jede Änderung sofort
/// (ux-spec 3.11, Speicherzeitpunkte). Reines Dart, UI ruft nur auf.
///
/// Speicherfehler (3.12): Der Stand im Speicher bleibt gültig, das Spiel
/// läuft weiter. [speicherFehler] merkt den Fehler, bis ihn die UI
/// beim nächsten Wechsel zu A1/A2 oder im Eltern-Bereich abholt.
class ProfilVerwaltung {
  ProfilVerwaltung(this.repo, {DateTime Function()? jetzt})
    : _jetzt = jetzt ?? DateTime.now;

  final ProfilRepository repo;
  final DateTime Function() _jetzt;

  SpielStand _stand = const SpielStand();
  Future<void> _kette = Future.value();

  /// Profildaten waren unlesbar (A1 zeigt „Hoppla“).
  bool datenDefekt = false;

  /// Letzter Speicherversuch ist fehlgeschlagen und noch nicht gemeldet.
  SpeicherFehler? speicherFehler;

  Future<void> laden() async {
    final r = await repo.laden();
    _stand = r.stand;
    datenDefekt = r.datenDefekt;
  }

  List<Profil> get profile => _stand.profile;
  Einstellungen get einstellungen => _stand.einstellungen;
  bool get kannNeuesProfil => profile.length < maxProfile;

  Profil? profil(int slot) {
    for (final p in profile) {
      if (p.slot == slot) return p;
    }
    return null;
  }

  /// Zuletzt gespieltes Profil, falls es das noch gibt.
  Profil? get letztes {
    final s = einstellungen.letztesProfil;
    return s == null ? null : profil(s);
  }

  /// Kleinster freier Slot 1–4 (stabil, Löschen verschiebt nichts).
  int? get naechsterFreierSlot {
    for (var s = 1; s <= maxProfile; s++) {
      if (profil(s) == null) return s;
    }
    return null;
  }

  /// Meldet einen offenen Speicherfehler genau einmal.
  SpeicherFehler? speicherFehlerAbholen() {
    final f = speicherFehler;
    speicherFehler = null;
    return f;
  }

  /// Neues Profil nach „Los geht's“. Gibt es keinen freien Slot, wird
  /// nichts angelegt (null).
  Future<Profil?> anlegen({
    required PlayerSetup setup,
    required int alter,
    required Gruselstufe gruselstufe,
  }) async {
    final slot = naechsterFreierSlot;
    if (slot == null) return null;
    final p = Profil.neu(
      slot: slot,
      setup: setup,
      alter: alter,
      gruselstufe: gruselstufe,
      jetzt: _jetzt(),
    );
    _stand = _stand.copyWith(
      profile: [...profile, p],
      einstellungen: einstellungen.copyWith(letztesProfil: slot),
    );
    await _speichern();
    return p;
  }

  /// Profil ändern und speichern.
  Future<void> aendern(int slot, Profil Function(Profil) fn) async {
    final alt = profil(slot);
    if (alt == null) return;
    _stand = _stand.copyWith(
      profile: [
        for (final p in profile)
          if (p.slot == slot) fn(p) else p,
      ],
    );
    await _speichern();
  }

  /// Ein Kind wählt sein Profil: „zuletzt gespielt“ merken.
  Future<void> waehle(int slot) async {
    if (profil(slot) == null) return;
    _stand = _stand.copyWith(
      einstellungen: einstellungen.copyWith(letztesProfil: slot),
      profile: [
        for (final p in profile)
          if (p.slot == slot) p.copyWith(zuletztGespieltAm: _jetzt()) else p,
      ],
    );
    await _speichern();
  }

  /// Rätsel beendet: Schwierigkeit und Erklärungs-Zähler speichern.
  Future<void> raetselBeendet(int slot, Map<MinigameType, int> schwierigkeit) =>
      aendern(slot, (p) => p.copyWith(schwierigkeit: schwierigkeit));

  /// „Los!“ nach der Erklärung getippt: Zähler hochzählen.
  Future<void> erklaerungGesehen(int slot, MinigameType t) => aendern(
    slot,
    (p) => p.copyWith(
      erklaerungen: {...p.erklaerungen, t: (p.erklaerungen[t] ?? 0) + 1},
    ),
  );

  /// In einem Level war ein Sprach-Hinweis zu hören (ux-spec 6.2: nur die
  /// ersten 3 Level des Profils). R3-03: Der Zähler ist der höchste Level mit
  /// gehörtem Hinweis — ein Neustart desselben Levels zählt nicht doppelt.
  Future<void> hinweiseGezaehlt(int slot, int level) => aendern(
    slot,
    (p) => p.copyWith(
      hinweiseGesehen: p.hinweiseGesehen < level ? level : p.hinweiseGesehen,
    ),
  );

  /// Am Levelende: `level_tor_auf` lief in diesem Level (UX-Spec 9.5, L3-13).
  /// [wert] ist der neue Zählerstand; er wird nie kleiner.
  Future<void> torHinweisGezaehlt(int slot, int wert) => aendern(
    slot,
    (p) => p.copyWith(
      torHinweise: p.torHinweise < wert ? wert : p.torHinweise,
    ),
  );

  /// Am Levelende: `level_laterne` lief in diesem Level (UX-Spec 11.8). Wie
  /// [torHinweisGezaehlt], ebenso die beiden nächsten.
  Future<void> laterneHinweisGezaehlt(int slot, int wert) => aendern(
    slot,
    (p) => p.copyWith(laterneHinweise: max(p.laterneHinweise, wert)),
  );

  /// Am Levelende: Ein `level_schaf_*` lief in diesem Level.
  Future<void> schafHinweisGezaehlt(int slot, int wert) => aendern(
    slot,
    (p) => p.copyWith(schafHinweise: max(p.schafHinweise, wert)),
  );

  /// Am Levelende: `versteck_start` lief in diesem Level.
  Future<void> versteckHinweisGezaehlt(int slot, int wert) => aendern(
    slot,
    (p) => p.copyWith(versteckHinweise: max(p.versteckHinweise, wert)),
  );

  /// Level geschafft (vorerst beim „Geschafft“, gutes Ende kommt später).
  Future<void> levelGeschafft(
    int slot,
    int level,
    int sterne, {
    int funde = 0,
    int schaefchen = 0,
  }) => aendern(
    slot,
    (p) => p.mitLevelGeschafft(
      level: level,
      sterne: sterne,
      funde: funde,
      schaefchen: schaefchen,
      jetzt: _jetzt(),
    ),
  );

  /// Item gewählt (8.10, Speicherzeitpunkt „Item gewählt“): Häkchen,
  /// Sterne-Maximum, `items`, `getragen`, `itemLevel`, `naechstesLevel`,
  /// `grummelStufe`. Ein Speichervorgang je Level. [itemId] ist `null` bei
  /// einem Level ohne Geschenk.
  Future<void> levelEnde(
    int slot,
    int level,
    int sterne,
    String? itemId, {
    int funde = 0,
    int schaefchen = 0,
  }) =>
      aendern(
        slot,
        (p) => p.mitLevelEnde(
          level: level,
          sterne: sterne,
          funde: funde,
          schaefchen: schaefchen,
          itemId: itemId,
          jetzt: _jetzt(),
        ),
      );

  /// Eine Hilfe wurde verbraucht (D15): Vorrat des Profils −1 und gleich
  /// speichern, damit er einen Neustart überlebt.
  Future<void> hilfeVerbraucht(int slot) =>
      aendern(slot, (p) => p.mitHilfeVerbraucht());

  /// Schatzkästchen (8.5.5): Item tippen = anziehen (ersetzt das im selben
  /// Slot) oder ausziehen; `getragen` wird sofort gespeichert.
  Future<void> itemUmschalten(int slot, String itemId) => aendern(
    slot,
    (p) => p.mitItemUmgeschaltet(itemId, jetzt: _jetzt()),
  );

  /// Das einmalige Wölkchen `items_neu` wurde gezeigt (8.10).
  Future<void> neuesGezeigt(int slot) =>
      aendern(slot, (p) => p.mitNeuesGezeigt());

  /// Abspann zu Ende (4.9): `abspannGesehen`, `reisen + 1`, Stufe 8.
  Future<void> abspannFertig(int slot) =>
      aendern(slot, (p) => p.mitAbspannFertig(jetzt: _jetzt()));

  /// „Nochmal träumen“ (4.9): Level 1, Grummel wieder Schatten.
  Future<void> nochmalTraeumen(int slot) =>
      aendern(slot, (p) => p.nochmalTraeumen(jetzt: _jetzt()));

  Future<void> setzeEinstellungen(Einstellungen e) async {
    _stand = _stand.copyWith(einstellungen: e);
    await _speichern();
  }

  /// Löschen: Profil und Slot weg. Gibt false zurück, wenn das Speichern
  /// scheitert; dann ist das Profil wieder da (A7: Dialog „Nochmal“).
  Future<bool> loeschen(int slot) async {
    final vorher = _stand;
    if (profil(slot) == null) return true;
    final e = einstellungen;
    _stand = SpielStand(
      einstellungen: e.letztesProfil == slot
          ? e.copyWith(letztesProfilLoeschen: true)
          : e,
      profile: [
        for (final p in profile)
          if (p.slot != slot) p,
      ],
    );
    final ok = await _speichern();
    if (!ok) {
      _stand = vorher;
      speicherFehler = null;
    }
    return ok;
  }

  /// Nach einem Fehler noch einmal schreiben („Nochmal“ im Dialog).
  Future<bool> erneutSpeichern() => _speichern();

  /// „Neu anfangen“ nach unlesbaren Daten.
  Future<bool> neuAnfangen() async {
    try {
      await repo.alleLoeschen();
    } on SpeicherFehler catch (f) {
      speicherFehler = f;
      return false;
    }
    _stand = SpielStand(einstellungen: einstellungen);
    datenDefekt = false;
    return true;
  }

  /// Schreibt den aktuellen Stand; Schreibzugriffe laufen nacheinander.
  Future<bool> _speichern() {
    final snapshot = _stand;
    final completer = Completer<bool>();
    _kette = _kette.then((_) async {
      try {
        await repo.speichern(snapshot);
        speicherFehler = null;
        completer.complete(true);
      } on SpeicherFehler catch (f) {
        speicherFehler = f;
        completer.complete(false);
      } catch (e) {
        speicherFehler = SpeicherFehler(grund: '$e');
        completer.complete(false);
      }
    });
    return completer.future;
  }
}
