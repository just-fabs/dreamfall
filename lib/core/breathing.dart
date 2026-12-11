import 'dart:math';

enum BreathPhase { ready, inhaling, exhaling, done }

/// Atemübung „Nebel wegpusten“ (Konzept: Halten = einatmen, Loslassen =
/// Nebel wegpusten). Langsames Ausatmen beruhigt. Ohne Grafik, damit sie
/// sich testen lässt.
class BreathExercise {
  BreathExercise({
    this.breaths = 2,
    this.minInhale = 2.0,
    this.fullInhale = 3.5,
    this.exhaleTime = 2.0,
  });

  final int breaths;

  /// So lange muss mindestens eingeatmet (gehalten) werden.
  final double minInhale;

  /// Ab hier ist der Atem-Ball ganz voll.
  final double fullInhale;

  /// Wie lange das Wegpusten dauert.
  final double exhaleTime;

  BreathPhase phase = BreathPhase.ready;
  int completed = 0;
  double _start = 0;
  double _held = 0;

  /// Zu kurz eingeatmet → freundlicher Hinweis.
  bool tooShort = false;

  void press(double now) {
    if (phase != BreathPhase.ready) return;
    phase = BreathPhase.inhaling;
    _start = now;
    tooShort = false;
  }

  void release(double now) {
    if (phase != BreathPhase.inhaling) return;
    _held = now - _start;
    if (_held >= minInhale) {
      phase = BreathPhase.exhaling;
      _start = now;
    } else {
      phase = BreathPhase.ready;
      tooShort = true;
    }
  }

  void update(double now) {
    if (phase == BreathPhase.exhaling && now - _start >= exhaleTime) {
      completed++;
      phase = completed >= breaths ? BreathPhase.done : BreathPhase.ready;
    }
  }

  bool get done => phase == BreathPhase.done;

  /// Füllstand des Atem-Balls 0–1.
  double fill(double now) => switch (phase) {
    BreathPhase.inhaling => min(1.0, (now - _start) / fullInhale),
    BreathPhase.exhaling => max(
      0.0,
      min(1.0, _held / fullInhale) * (1 - (now - _start) / exhaleTime),
    ),
    _ => 0,
  };

  /// Fortschritt des Wegpustens 0–1 (für die Nebel-Animation).
  double blow(double now) =>
      phase == BreathPhase.exhaling ? min(1.0, (now - _start) / exhaleTime) : 0;
}
