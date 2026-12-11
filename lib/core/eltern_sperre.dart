import 'dart:math';

/// Rechenaufgabe der Eltern-Sperre (ux-spec 3.4): zweistellig × einstellig,
/// vier Antworten, eine richtig.
class SperrAufgabe {
  SperrAufgabe._(this.a, this.b, this.antworten);

  /// Zufällige Aufgabe: `a ∈ 13…19`, `b ∈ 6…9`, Ergebnis kein Vielfaches
  /// von 10 (sonst erratbar). Falsche Werte: Ergebnis ± 10, ± b, ± 2
  /// (alle > 0, alle verschieden, Position zufällig).
  factory SperrAufgabe.zufall(Random rng) {
    int a, b;
    do {
      a = 13 + rng.nextInt(7);
      b = 6 + rng.nextInt(4);
    } while ((a * b) % 10 == 0);
    final richtig = a * b;
    final falsch = <int>{
      richtig - 10,
      richtig + 10,
      richtig - b,
      richtig + b,
      richtig - 2,
      richtig + 2,
    }.where((v) => v > 0 && v != richtig).toList()..shuffle(rng);
    final antworten = [richtig, ...falsch.take(3)]..shuffle(rng);
    return SperrAufgabe._(a, b, antworten);
  }

  final int a;
  final int b;

  /// Vier Antworten in Anzeige-Reihenfolge.
  final List<int> antworten;

  int get ergebnis => a * b;

  String get text => '$a × $b = ?';

  /// Für TalkBack.
  String get semantik => 'Rechenaufgabe: $a mal $b';
}

enum SperrErgebnis { richtig, falsch, gesperrt }

/// Zustand der Eltern-Sperre: neue Aufgabe bei jedem Öffnen ([neueAufgabe])
/// und nach jeder falschen Antwort, nach 3 Fehlern in Folge 30 Sekunden Pause.
///
/// Die Sperre merkt sich den *Zeitpunkt* ihres Endes ([gesperrtBis]), nicht
/// einen Zähler: Sie läuft also auch weiter, solange kein Bildschirm offen
/// ist (Review R2b-02). Die Uhr ist injizierbar, damit die Logik testbar ist.
class ElternSperre {
  ElternSperre({Random? rng, DateTime Function()? jetzt})
    : _rng = rng ?? Random(),
      _jetzt = jetzt ?? DateTime.now {
    aufgabe = SperrAufgabe.zufall(_rng);
  }

  static const maxFehler = 3;
  static const sperrSekunden = 30;

  final Random _rng;
  final DateTime Function() _jetzt;
  late SperrAufgabe aufgabe;
  int fehlerInFolge = 0;

  /// Ende der laufenden Sperre, `null` = frei.
  DateTime? gesperrtBis;

  /// Verbleibende Sekunden der Sperre (aufgerundet), 0 = frei.
  int get restSekunden {
    final bis = gesperrtBis;
    if (bis == null) return 0;
    final ms = bis.difference(_jetzt()).inMilliseconds;
    if (ms <= 0) {
      gesperrtBis = null;
      return 0;
    }
    return (ms / 1000).ceil();
  }

  bool get gesperrt => restSekunden > 0;

  /// Frische Aufgabe mit neuer Antwort-Reihenfolge, ohne den Sperr-Zustand
  /// anzutasten (bei jedem Öffnen des Bildschirms, ux-spec 3.4).
  void neueAufgabe() => aufgabe = SperrAufgabe.zufall(_rng);

  SperrErgebnis antworte(int wert) {
    if (gesperrt) return SperrErgebnis.gesperrt;
    if (wert == aufgabe.ergebnis) {
      fehlerInFolge = 0;
      return SperrErgebnis.richtig;
    }
    fehlerInFolge++;
    aufgabe = SperrAufgabe.zufall(_rng);
    if (fehlerInFolge >= maxFehler) {
      gesperrtBis = _jetzt().add(const Duration(seconds: sperrSekunden));
      fehlerInFolge = 0;
    }
    return SperrErgebnis.falsch;
  }

  /// Eine Sekunde ist vergangen (Testhilfe: rückt das Sperrende vor).
  void tick() {
    final bis = gesperrtBis;
    if (bis != null) gesperrtBis = bis.subtract(const Duration(seconds: 1));
  }
}
