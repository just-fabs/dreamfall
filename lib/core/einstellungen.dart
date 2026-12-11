/// Globale Einstellungen (ux-spec 3.11, Abschnitt „Global“).
class Einstellungen {
  const Einstellungen({
    this.lautstaerkeMusik = 35,
    this.lautstaerkeEffekte = 80,
    this.lautstaerkeSprache = 100,
    this.stumm = false,
    this.letztesProfil,
  });

  static const schemaVersion = 1;

  /// Lautstärken in 10er-Schritten, 0–100.
  final int lautstaerkeMusik;
  final int lautstaerkeEffekte;
  final int lautstaerkeSprache;

  /// Schaltet alles aus, die Reglerwerte bleiben erhalten.
  final bool stumm;

  /// Slot (1–4) des zuletzt gespielten Profils (gold umrahmte Karte).
  final int? letztesProfil;

  /// Auf 0–100 begrenzen und auf 10er-Schritte runden.
  static int rundeStufe(int v) => ((v.clamp(0, 100)) / 10).round() * 10;

  /// Wirksame Lautstärke 0–1 (stumm = 0).
  double get musik => stumm ? 0 : lautstaerkeMusik / 100;
  double get effekte => stumm ? 0 : lautstaerkeEffekte / 100;
  double get sprache => stumm ? 0 : lautstaerkeSprache / 100;

  Einstellungen copyWith({
    int? lautstaerkeMusik,
    int? lautstaerkeEffekte,
    int? lautstaerkeSprache,
    bool? stumm,
    int? letztesProfil,
    bool letztesProfilLoeschen = false,
  }) => Einstellungen(
    lautstaerkeMusik: lautstaerkeMusik == null
        ? this.lautstaerkeMusik
        : rundeStufe(lautstaerkeMusik),
    lautstaerkeEffekte: lautstaerkeEffekte == null
        ? this.lautstaerkeEffekte
        : rundeStufe(lautstaerkeEffekte),
    lautstaerkeSprache: lautstaerkeSprache == null
        ? this.lautstaerkeSprache
        : rundeStufe(lautstaerkeSprache),
    stumm: stumm ?? this.stumm,
    letztesProfil: letztesProfilLoeschen
        ? null
        : (letztesProfil ?? this.letztesProfil),
  );

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'lautstaerkeMusik': lautstaerkeMusik,
    'lautstaerkeEffekte': lautstaerkeEffekte,
    'lautstaerkeSprache': lautstaerkeSprache,
    'stumm': stumm,
    'letztesProfil': letztesProfil,
  };

  /// Einstellungen sind unkritisch: fehlende oder ungültige Felder fallen
  /// einzeln auf den Standardwert zurück (kein Fehler, kein Absturz).
  factory Einstellungen.fromJson(Object? json) {
    if (json is! Map) return const Einstellungen();
    int vol(String key, int def) {
      final v = json[key];
      return v is int && v >= 0 && v <= 100 ? v : def;
    }

    final letztes = json['letztesProfil'];
    return Einstellungen(
      lautstaerkeMusik: vol('lautstaerkeMusik', 35),
      lautstaerkeEffekte: vol('lautstaerkeEffekte', 80),
      lautstaerkeSprache: vol('lautstaerkeSprache', 100),
      stumm: json['stumm'] == true,
      letztesProfil: letztes is int && letztes >= 1 && letztes <= 4
          ? letztes
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Einstellungen &&
      other.lautstaerkeMusik == lautstaerkeMusik &&
      other.lautstaerkeEffekte == lautstaerkeEffekte &&
      other.lautstaerkeSprache == lautstaerkeSprache &&
      other.stumm == stumm &&
      other.letztesProfil == letztesProfil;

  @override
  int get hashCode => Object.hash(
    lautstaerkeMusik,
    lautstaerkeEffekte,
    lautstaerkeSprache,
    stumm,
    letztesProfil,
  );
}
