import 'dart:convert';

import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/profil.dart';

/// Alles, was gespeichert wird: globale Einstellungen plus 0–4 Profile
/// (Reihenfolge = Anlege-Reihenfolge = Karten-Reihenfolge).
class SpielStand {
  const SpielStand({
    this.einstellungen = const Einstellungen(),
    this.profile = const [],
  });

  final Einstellungen einstellungen;
  final List<Profil> profile;

  SpielStand copyWith({Einstellungen? einstellungen, List<Profil>? profile}) =>
      SpielStand(
        einstellungen: einstellungen ?? this.einstellungen,
        profile: profile ?? this.profile,
      );
}

/// Ergebnis von [ProfilRepository.laden].
class LadeErgebnis {
  const LadeErgebnis(this.stand, {this.datenDefekt = false});

  final SpielStand stand;

  /// Profildaten waren unlesbar (und die Sicherung auch): leerer Stand,
  /// A1 zeigt die „Hoppla“-Karte (ux-spec 3.2).
  final bool datenDefekt;
}

/// Speichern ist fehlgeschlagen. [zuWenigPlatz] steuert den Text (3.12).
class SpeicherFehler implements Exception {
  const SpeicherFehler({this.zuWenigPlatz = false, this.grund = ''});

  final bool zuWenigPlatz;
  final String grund;

  @override
  String toString() => 'SpeicherFehler($grund)';
}

/// Schnittstelle zur Ablage. Implementierungen: [KeyValueProfilRepository]
/// (shared_preferences bzw. In-Memory-Fake).
abstract class ProfilRepository {
  /// Liest alles. Wirft nie: defekte Daten ergeben einen leeren Stand mit
  /// [LadeErgebnis.datenDefekt].
  Future<LadeErgebnis> laden();

  /// Schreibt alles. Wirft [SpeicherFehler].
  Future<void> speichern(SpielStand stand);

  /// „Neu anfangen“ nach unlesbaren Daten: löscht Profile und Sicherung.
  Future<void> alleLoeschen();
}

/// Einfacher String-Speicher hinter dem Repository.
abstract class KeyValueStore {
  Future<String?> lesen(String key);

  /// false, wenn das Schreiben nicht geklappt hat.
  Future<bool> schreiben(String key, String value);

  Future<bool> entfernen(String key);
}

/// Speicher im Arbeitsspeicher für Tests. [schreibenSchlaegtFehl] und
/// [zuWenigPlatz] simulieren Speicherfehler.
class InMemoryStore implements KeyValueStore {
  InMemoryStore([Map<String, String>? start]) : daten = {...?start};

  final Map<String, String> daten;
  bool schreibenSchlaegtFehl = false;
  bool zuWenigPlatz = false;

  @override
  Future<String?> lesen(String key) async => daten[key];

  @override
  Future<bool> schreiben(String key, String value) async {
    if (zuWenigPlatz) throw const SpeicherFehler(zuWenigPlatz: true);
    if (schreibenSchlaegtFehl) return false;
    daten[key] = value;
    return true;
  }

  @override
  Future<bool> entfernen(String key) async {
    if (schreibenSchlaegtFehl) return false;
    daten.remove(key);
    return true;
  }
}

/// Repository nach D4: Schlüssel `dreamfall.profiles.v1` (JSON mit
/// `schemaVersion` und Profil-Liste), `dreamfall.profiles.v1.bak` (vorige
/// Fassung) und `dreamfall.settings.v1`.
class KeyValueProfilRepository implements ProfilRepository {
  KeyValueProfilRepository(this.speicher);

  final KeyValueStore speicher;

  static const profileKey = 'dreamfall.profiles.v1';
  static const sicherungKey = 'dreamfall.profiles.v1.bak';

  /// Dauerhafte Kopie der alten Schema-1-Daten (R4-03). Wird einmal vor der
  /// ersten Migration geschrieben und danach nie überschrieben, anders als
  /// [sicherungKey], den jedes Speichern neu füllt.
  static const schema1SicherungKey = 'dreamfall.profiles.schema1.bak';
  static const einstellungenKey = 'dreamfall.settings.v1';

  /// Profile aus JSON-Text.
  ///
  /// Tolerant (Review R1-11): Ein einzelnes kaputtes Profil nimmt die anderen
  /// nicht mit — es wird übersprungen. Nur wenn dadurch kein einziges Profil
  /// übrig bleibt, gilt der Text als unbrauchbar ([FormatException]), damit
  /// [laden] die Sicherung versuchen kann.
  ///
  /// `schemaVersion` 1 wird dabei migriert (Items, 8.10), 2, 3 (Funde,
  /// Tor-Hinweise, 9.7), 4 (16 Einträge, Mischfelder) und 5 (Schäfchen, 11.8)
  /// werden gelesen.
  static List<Profil> profileAusText(String text) =>
      _lies(text).profile;

  static ({List<Profil> profile, bool migriert, bool schema1}) _lies(
    String text,
  ) {
    final json = jsonDecode(text);
    if (json is! Map) throw const FormatException('Wurzel ist kein Objekt');
    final version = json['schemaVersion'];
    if (version is! int || version < 1 || version > profilSchemaVersion) {
      throw FormatException('Unbekannte schemaVersion: $version');
    }
    final liste = json['profile'];
    if (liste is! List) throw const FormatException('profile fehlt');
    if (liste.length > maxProfile) {
      // Mehr als vier Profile kann die App nie schreiben: Datei ist fremd/defekt.
      throw const FormatException('Mehr als 4 Profile');
    }
    final gelesen = <Profil>[];
    final slots = <int>{};
    var repariert = false;
    for (final roh in liste) {
      try {
        var p = Profil.fromJson(roh, schema: version);
        // R5-09: Profil ohne Regel-Marke (vor 1.4.0) wurde gerade einmalig
        // aufgefüllt; sofort neu speichern, damit die Marke in der Datei steht.
        if (roh is Map && roh['hilfenRegel'] is! int) repariert = true;
        // Schema 4: Profil ohne `durchlauf` (von vor dem Update): `neueSpieleAb`
        // wurde gerade einmal festgehalten, sofort speichern.
        if (Profil.brauchtFesthalten(roh)) repariert = true;
        if (version >= 2) {
          // Einmalige Reparatur (R4-02): von 1.2.0+12 falsch umgestellte
          // Profile. Danach wird neu gespeichert (`migriert`).
          final r = p.repariertNachFalscherMigration();
          if (!identical(r, p)) {
            repariert = true;
            p = r;
          }
        }
        if (!slots.add(p.slot)) continue; // doppelter Slot: ersten behalten
        gelesen.add(p);
      } on FormatException {
        // Dieses eine Profil überspringen, die Geschwister behalten.
        continue;
      }
    }
    if (gelesen.isEmpty && liste.isNotEmpty) {
      throw const FormatException('Kein lesbares Profil');
    }
    return (
      profile: gelesen,
      migriert: version < profilSchemaVersion || repariert,
      schema1: version == 1,
    );
  }

  static String profileZuText(List<Profil> profile) => jsonEncode({
    'schemaVersion': profilSchemaVersion,
    'profile': [for (final p in profile) p.toJson()],
  });

  @override
  Future<LadeErgebnis> laden() async {
    try {
      final einstellungen = await _einstellungenLesen();
      final haupt = await speicher.lesen(profileKey);
      if (haupt == null) {
        // Noch nie gespeichert (oder gelöscht): leer, kein Fehler. Eine
        // vorhandene Sicherung ist dann ein verlorenes Hauptdokument.
        final bak = await speicher.lesen(sicherungKey);
        final ausBak = bak == null ? null : _versuche(bak);
        return await _migrationSichern(
          LadeErgebnis(
            SpielStand(
              einstellungen: einstellungen,
              profile: ausBak?.profile ?? const [],
            ),
          ),
          ausBak,
          bak,
        );
      }
      final gelesen = _versuche(haupt);
      if (gelesen != null) {
        return await _migrationSichern(
          LadeErgebnis(
            SpielStand(einstellungen: einstellungen, profile: gelesen.profile),
          ),
          gelesen,
          haupt,
        );
      }
      // Hauptdatei kaputt: zuerst die Sicherung versuchen (3.2).
      final bak = await speicher.lesen(sicherungKey);
      final ausBak = bak == null ? null : _versuche(bak);
      if (ausBak != null) {
        return await _migrationSichern(
          LadeErgebnis(
            SpielStand(einstellungen: einstellungen, profile: ausBak.profile),
          ),
          ausBak,
          bak,
        );
      }
      return LadeErgebnis(
        SpielStand(einstellungen: einstellungen),
        datenDefekt: true,
      );
    } catch (_) {
      // Ablage nicht lesbar (z. B. Plattformfehler): wie defekt behandeln.
      return const LadeErgebnis(SpielStand(), datenDefekt: true);
    }
  }

  /// Nach einer Migration (Schema 1 → aktuelles Schema) oder Reparatur sofort im neuen
  /// Format speichern (8.10); [speichern] behält dabei die alte Fassung als
  /// `.bak`. Scheitert das Schreiben, bleibt der migrierte Stand im Speicher
  /// und die Migration läuft beim nächsten Start erneut — mit demselben
  /// Ergebnis.
  ///
  /// Kommt der Text aus Schema 1, wird er vorher einmal unter
  /// [schema1SicherungKey] abgelegt (R4-03) und danach nie überschrieben.
  /// Gelingt diese Kopie nicht, bleibt die Datei unverändert in Schema 1:
  /// lieber später migrieren als die Originaldaten ohne Kopie ersetzen.
  Future<LadeErgebnis> _migrationSichern(
    LadeErgebnis ergebnis,
    ({List<Profil> profile, bool migriert, bool schema1})? gelesen,
    String? quelle,
  ) async {
    if (gelesen == null || !gelesen.migriert) return ergebnis;
    try {
      if (gelesen.schema1 && quelle != null) {
        final vorhanden = await speicher.lesen(schema1SicherungKey);
        if (vorhanden == null &&
            !await speicher.schreiben(schema1SicherungKey, quelle)) {
          return ergebnis;
        }
      }
      await speichern(ergebnis.stand);
    } catch (_) {
      // Das Spiel läuft trotzdem weiter.
    }
    return ergebnis;
  }

  ({List<Profil> profile, bool migriert, bool schema1})? _versuche(String text) {
    try {
      return _lies(text);
    } catch (_) {
      return null;
    }
  }

  Future<Einstellungen> _einstellungenLesen() async {
    final text = await speicher.lesen(einstellungenKey);
    if (text == null) return const Einstellungen();
    try {
      return Einstellungen.fromJson(jsonDecode(text));
    } catch (_) {
      return const Einstellungen();
    }
  }

  @override
  Future<void> speichern(SpielStand stand) async {
    try {
      // Vorige gültige Fassung als Sicherung behalten (nie eine kaputte).
      final vorher = await speicher.lesen(profileKey);
      if (vorher != null && _versuche(vorher) != null) {
        if (!await speicher.schreiben(sicherungKey, vorher)) {
          throw const SpeicherFehler(grund: 'Sicherung');
        }
      }
      final ok =
          await speicher.schreiben(
            profileKey,
            profileZuText(stand.profile),
          ) &&
          await speicher.schreiben(
            einstellungenKey,
            jsonEncode(stand.einstellungen.toJson()),
          );
      if (!ok) throw const SpeicherFehler(grund: 'Schreiben');
    } on SpeicherFehler {
      rethrow;
    } catch (e) {
      final text = e.toString().toLowerCase();
      throw SpeicherFehler(
        zuWenigPlatz: text.contains('space') || text.contains('enospc'),
        grund: '$e',
      );
    }
  }

  @override
  Future<void> alleLoeschen() async {
    try {
      await speicher.entfernen(profileKey);
      await speicher.entfernen(sicherungKey);
      // „Neu anfangen“: auch die dauerhafte Schema-1-Kopie, damit keine
      // Namen/Alter alter Profile auf dem Gerät bleiben. Einzelnes Löschen
      // lässt sie bewusst stehen.
      await speicher.entfernen(schema1SicherungKey);
    } catch (e) {
      throw SpeicherFehler(grund: '$e');
    }
  }
}

/// Fake für Tests: [KeyValueProfilRepository] auf einem [InMemoryStore].
class InMemoryProfilRepository extends KeyValueProfilRepository {
  InMemoryProfilRepository([Map<String, String>? start])
    : this._(InMemoryStore(start));

  InMemoryProfilRepository._(this.store) : super(store);

  final InMemoryStore store;
}
