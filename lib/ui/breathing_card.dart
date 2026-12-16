import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/breathing.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

final _fog = nebelPhasen[nebelTuerkis].fuellung;
final _fogSoft = nebelPhasen[nebelTuerkis].wirbel;
final _ball = hex('#a8d8ff');
final _ballHi = hex('#e6f4ff');
final _ballOl = hex('#3f6f9f');

/// Atemübung „Nebel wegpusten“: die ganze Karte ist die Drückfläche.
/// Halten = einatmen (Atem-Ball wächst), Loslassen = Nebel wegpusten.
class BreathingCard extends StatefulWidget {
  const BreathingCard({
    super.key,
    required this.scale,
    required this.buddy,
    required this.onDone,
    this.breaths = 2,
    this.title = 'Atem-Übung',
    this.topInset = 0,
    this.bottomInset = 0,
    this.start = const [VoiceLine.atemAnleitung],
  });

  /// Zeilen, die 500 ms nach dem Erscheinen der Karte laufen (Spec 6.5.4):
  /// Anleitung, bei der Atem-Pause davor `atem_pause`. Leer = die Karte
  /// spricht am Anfang nicht (der Aufrufer hat schon gesprochen).
  final List<String> start;

  final double scale;
  final Begleiter buddy;
  final VoidCallback onDone;
  final int breaths;
  final String title;
  final double topInset;
  final double bottomInset;

  @override
  State<BreathingCard> createState() => _BreathingCardState();
}

class _BreathingCardState extends State<BreathingCard>
    with SingleTickerProviderStateMixin, AutoSprechen<BreathingCard> {
  late final ex = BreathExercise(breaths: widget.breaths);

  /// `atem_fertig` läuft über das Schließen der Karte hinaus weiter.
  @override
  bool get stoppBeimVerlassen => false;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  double? _doneAt;
  bool _reported = false;
  BreathPhase _lastPhase = BreathPhase.ready;

  double get t => _time.value;

  @override
  void initState() {
    super.initState();
    if (widget.start.isNotEmpty) {
      autoSprechen(() {
        if (widget.start.length == 1) {
          Sprache.sage(widget.start.first);
        } else {
          Sprache.sageKette(widget.start, pausenMs: const [300]);
        }
      });
    }
    _ticker = createTicker((d) {
      _time.value = d.inMicroseconds / 1e6;
      ex.update(t);
      if (ex.phase != _lastPhase) {
        _lastPhase = ex.phase;
        _sagePhase();
        _neuZeichnen(() {});
      }
      if (ex.done) {
        if (_doneAt == null) Sfx.play(Sound.chime);
        _doneAt ??= t;
        if (!_reported && t - _doneAt! > 0.8) {
          _reported = true;
          widget.onDone();
        }
      }
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  /// Sprache beim Phasenwechsel (Spec 6.5.4): lang genug gehalten → „Puste den
  /// Nebel weg!“, zu kurz → „Etwas länger einatmen!“, nächster Atemzug →
  /// „Noch einmal …“, alle geschafft → „Super gemacht!“.
  void _sagePhase() {
    switch (ex.phase) {
      case BreathPhase.exhaling:
        Sprache.sage(VoiceLine.atemPuste);
      case BreathPhase.ready:
        if (ex.tooShort) {
          Sprache.sage(VoiceLine.atemZuKurz);
        } else if (ex.completed > 0) {
          Sprache.sage(VoiceLine.atemNochmal);
        }
      case BreathPhase.done:
        Sprache.sage(VoiceLine.atemFertig);
      case BreathPhase.inhaling:
        break;
    }
  }

  /// `setState` nur, solange die Karte noch im Baum steht: Der Ticker meldet
  /// `onDone`, die Karte wird abgebaut, und ein Zeiger-Ereignis oder das
  /// nächste Bild darf dann nicht mehr setzen (Review Teil 1).
  void _neuZeichnen(VoidCallback f) {
    if (!mounted) return;
    setState(f);
  }

  void _release() {
    final was = ex.phase;
    ex.release(t);
    if (was == BreathPhase.inhaling) {
      Sfx.play(ex.phase == BreathPhase.exhaling ? Sound.exhale : Sound.tap);
    }
  }

  String get _instruction {
    switch (ex.phase) {
      case BreathPhase.ready:
        if (ex.tooShort) return 'Etwas länger einatmen!';
        return ex.completed == 0
            ? 'Drück und halte fest'
            : 'Noch einmal: drück';
      case BreathPhase.inhaling:
        return 'Einatmen ...';
      case BreathPhase.exhaling:
        return 'Puste den Nebel weg!';
      case BreathPhase.done:
        return 'Super gemacht!';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth / s;
        final h = box.maxHeight / s;
        final freeTop = widget.topInset / s + 32;
        final freeBottom = h - widget.bottomInset / s - 42;
        final x0 = ((w - 128) / 2).floorToDouble();
        final oy =
            (freeTop +
                    max(0, (freeBottom - freeTop - panelHeight) / 2) -
                    panelTop)
                .floorToDouble();
        final st = Stage(s, x0, oy);
        return Listener(
          key: const ValueKey('atem-flaeche'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _neuZeichnen(() {
            if (ex.phase == BreathPhase.ready) Sfx.play(Sound.inhale);
            ex.press(t);
          }),
          onPointerUp: (_) => _neuZeichnen(_release),
          onPointerCancel: (_) => _neuZeichnen(_release),
          child: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<double>(
                  valueListenable: _time,
                  builder: (context, t, _) => CustomPaint(
                    painter: _BreathPainter(
                      this,
                      t,
                      s,
                      x0,
                      oy,
                      w,
                      freeTop,
                      freeBottom,
                    ),
                  ),
                ),
              ),
              st.text(15, 41, 98, 11, widget.title, dark: false),
              st.line(62, _instruction, color: hex('#fff6c2')),
              st.line(
                200,
                'Atemzug ${min(ex.completed + 1, widget.breaths)}/${widget.breaths}',
                color: hex('#fff6c2'),
              ),
              st.line(
                226,
                ex.phase == BreathPhase.inhaling
                    ? 'Halten ...'
                    : 'Hier drücken',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BreathPainter extends CustomPainter {
  _BreathPainter(
    this.state,
    this.t,
    this.s,
    this.x0,
    this.oy,
    this.w,
    this.freeTop,
    this.freeBottom,
  );

  final _BreathingCardState state;
  final double t;
  final double s;
  final double x0;
  final double oy;
  final double w;
  final double freeTop;
  final double freeBottom;

  @override
  void paint(Canvas canvas, Size size) {
    final ex = state.ex;
    canvas.save();
    canvas.scale(s);
    canvas.drawRect(
      Rect.fromLTRB(0, freeTop - 2, w, freeBottom + 1),
      Paint()..color = const Color(0x8C0E0C12),
    );
    canvas.translate(x0, oy);
    final g = Px(canvas);
    final bottom = panelTop + panelHeight;
    // Rahmen wie das Pergament, innen Nachthimmel.
    g.rect(6, 33, 116, panelHeight, inkC);
    g.rect(7, 34, 114, panelHeight - 2, hex('#8a5a32'));
    g.rect(7, 34, 114, 1, hex('#b07a48'));
    g.rect(10, 37, 108, panelHeight - 8, inkC);
    g.rect(11, 38, 106, panelHeight - 10, hex('#22405c'));
    for (var i = 0; i < 30; i++) {
      final on = sin(t * 2 + i * 1.3) > 0.3;
      g.px(
        12 + hash2(i, 3) % 104,
        56 + hash2(i, 4) % 130,
        on ? hex('#fff6c2') : hex('#4a6a8a'),
      );
    }
    final red = hex('#b8443f');
    g.rect(10, 42, 6, 12, red);
    g.rect(112, 42, 6, 12, red);
    g.rect(14, 39, 100, 15, inkC);
    g.rect(15, 40, 98, 13, hex('#e0605a'));
    g.rect(15, 40, 98, 1, hex('#f08a82'));
    g.rect(15, 51, 98, 2, red);

    // Nebelwolke: kleiner mit jedem Atemzug, beim Pusten weggeweht.
    final blow = ex.blow(t);
    final left = 1 - (ex.completed + blow) / ex.breaths;
    final rx = 10 + 26 * max(0.0, left), ry = 6 + 14 * max(0.0, left);
    final cx = 64 + blow * 20, cy = 104 - blow * 6;
    for (var yy = -ry; yy <= ry; yy++) {
      for (var xx = -rx; xx <= rx; xx++) {
        final wob = sin((xx + t * 6) / 4) * 1.5;
        final d = pow(xx / rx, 2) + pow((yy + wob) / ry, 2);
        if (d > 1) continue;
        final x = (cx + xx).round(), y = (cy + yy).round();
        final dens = (1 - d) * 22 * (1 - blow * 0.7);
        if (d < 0.35 * (1 - blow)) {
          g.px(x, y, _fog);
        } else if (bayer[y & 3][x & 3] < dens) {
          g.px(x, y, d < 0.7 ? _fog : _fogSoft);
        }
      }
    }
    if (left > 0.05) {
      // Grummel guckt verschlafen aus der Wolke.
      g.rect(cx - 6, cy - 2, 4, 1, hex('#2b2420'));
      g.rect(cx + 3, cy - 2, 4, 1, hex('#2b2420'));
    }
    // Pust-Linien
    if (ex.phase == BreathPhase.exhaling) {
      for (var k = 0; k < 4; k++) {
        final ph = (t * 2 + k * 0.25) % 1;
        final y = 128.0 + k * 5;
        g.rect(40 + ph * 30, y, 6, 1, hex('#e6f4ff'));
      }
    }

    // Begleiter atmet mit
    final fill = ex.fill(t);
    final buddy = buddySprite(state.widget.buddy);
    g.image(buddy.image, 14, 140 - (fill * 3).roundToDouble(), scale: 2);

    // Atem-Ball
    final r = 5 + fill * 15;
    const bx = 86.0, by = 158.0;
    for (var yy = -r - 1; yy <= r + 1; yy++) {
      for (var xx = -r - 1; xx <= r + 1; xx++) {
        final d = sqrt(xx * xx + yy * yy);
        if (d > r + 1) continue;
        final x = bx + xx, y = by + yy;
        if (d > r) {
          g.px(x, y, _ballOl);
        } else if (xx < -r * 0.3 && yy < -r * 0.3) {
          g.px(x, y, _ballHi);
        } else {
          g.px(x, y, _ball);
        }
      }
    }
    if (ex.phase == BreathPhase.done) {
      for (var k = 0; k < 6; k++) {
        final a = t * 2 + k * pi / 3;
        sparkle(
          g,
          (64 + cos(a) * 40).round(),
          (110 + sin(a) * 30).round(),
          ((t * 4).floor() + k).isEven,
        );
      }
    }

    // Drück-Fläche
    pixelButton(
      g,
      16,
      bottom - 25,
      96,
      20,
      pressed: ex.phase == BreathPhase.inhaling,
      fill: '#ffe08a',
    );
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BreathPainter old) => true;
}
