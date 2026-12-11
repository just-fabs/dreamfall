import 'package:dreamfall/pixel/sprites.dart';

/// Alles, was das Kind vor dem ersten Level auswählt
/// (Konzept: Intro & Charakterauswahl, F1, F2, F16).
class PlayerSetup {
  const PlayerSetup({
    this.figur = Figur.junge,
    this.haarfarbe = Haarfarbe.braun,
    this.name = '',
    this.begleiter = Begleiter.schnuffi,
    this.albtraumName = '',
  });

  final Figur figur;
  final Haarfarbe haarfarbe;
  final String name;
  final Begleiter begleiter;
  final String albtraumName;

  /// Lesbarkeits-Regel: Namen höchstens 10 Zeichen, alle Felder, Chips
  /// und Sprechblasen sind darauf ausgelegt.
  static const maxNameLength = 10;

  /// Vorschläge für Kinder, die noch nicht schreiben können (F1).
  static const albtraumChips = ['Grummel', 'Puschel', 'Brumm', 'Wusel'];

  /// Erlaubte Zeichen beim Tippen: Buchstaben inkl. Umlaute, Leerzeichen,
  /// Bindestrich.
  static final allowedChars = RegExp(r"[A-Za-zÄÖÜäöüß \-]");

  /// Bereinigt einen getippten Namen: nur erlaubte Zeichen, keine doppelten
  /// Leerzeichen, höchstens 10 Zeichen, erster Buchstabe groß.
  static String cleanName(String raw) {
    final chars = raw.split('').where(allowedChars.hasMatch).join();
    var s = chars.replaceAll(RegExp(r'\s+'), ' ').trimLeft();
    if (s.length > maxNameLength) s = s.substring(0, maxNameLength);
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  static bool isValidName(String s) {
    final t = s.trim();
    return t.isNotEmpty && t.length <= maxNameLength;
  }

  bool get complete => isValidName(name) && isValidName(albtraumName);

  String get begleiterName => switch (begleiter) {
    Begleiter.schnuffi => 'Schnuffi',
    Begleiter.baeri => 'Bäri',
    Begleiter.robi => 'Robi',
  };

  PlayerSetup copyWith({
    Figur? figur,
    Haarfarbe? haarfarbe,
    String? name,
    Begleiter? begleiter,
    String? albtraumName,
  }) => PlayerSetup(
    figur: figur ?? this.figur,
    haarfarbe: haarfarbe ?? this.haarfarbe,
    name: name ?? this.name,
    begleiter: begleiter ?? this.begleiter,
    albtraumName: albtraumName ?? this.albtraumName,
  );
}

/// Reihenfolge laut Konzept (F2): erst Figur mit Name, dann Begleiter,
/// dann Intro, zum Schluss das Monsterchen taufen.
enum SetupStep {
  figur,
  begleiter,
  intro,
  albtraum;

  SetupStep? get next => index + 1 < values.length ? values[index + 1] : null;
  SetupStep? get previous => index > 0 ? values[index - 1] : null;
}

/// Darf man vom Schritt [step] aus weiter?
bool canContinue(SetupStep step, PlayerSetup s) => switch (step) {
  SetupStep.figur => PlayerSetup.isValidName(s.name),
  SetupStep.begleiter => true,
  SetupStep.intro => true,
  SetupStep.albtraum => PlayerSetup.isValidName(s.albtraumName),
};
