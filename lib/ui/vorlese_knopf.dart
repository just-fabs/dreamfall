// Vorlese-Knopf (ux-spec 6.2, Testrunde 2 B14): sichtbares Lautsprecher-
// Symbol 18 × 18 Bühnen-Pixel, unten links, Trefferfläche mindestens 48 dp.
// Zustände (2.6): bereit · spielt (Wellen animieren) · stumm (R3-07/B17).

import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

final _rahmen = hex('#5b3b20');
final _flaeche = hex('#f7e9c6');
final _licht = hex('#ffffff');
final _schatten = hex('#d9c49a');
final _symbol = hex('#4a2f1b');
final _strich = hex('#b8443f');

/// Kantenlänge (Bühnen-Pixel) von Knopf und Layout-Platz: 18, bei kleinen
/// Handys so viel, dass 48 dp erreicht werden.
double vorleseKnopfGroesse(double s) {
  final mindest = mindestTreffer(s);
  return mindest < 18 ? 18 : mindest;
}

/// Lautsprecher auf der Bühne (ux-spec 6.2): Standard unten links bei
/// (6, Höhe − 26). Wo dort ein anderes Element liegt, geben die Screens [x]
/// und [y] (Bühnen-Pixel) vor. Mindestens 48 dp Trefferfläche.
Widget vorleseKnopfAn(
  BuehneMass m,
  VoidCallback onTap, {
  double x = 6,
  double? y,
}) {
  final vk = vorleseKnopfGroesse(m.s);
  return m.at(
    x,
    y ?? buehneH - 8 - vk,
    vk,
    vk,
    VorleseKnopf(s: m.s, onTap: onTap),
  );
}

/// Lautsprecher-Knopf. [onTap] liest den Haupttext des Screens von vorn;
/// bei „Alles stumm“ zeigt der Knopf stattdessen „Ton ist aus“ (6.2).
///
/// R3-07/B17: Solange die Stimme läuft ([Sprache.sprichtWert]), wandern die
/// Wellen; der Knopf trägt dann den Marker `vorlesen-spielt` und die
/// Semantik „Vorlesen, spielt“.
class VorleseKnopf extends StatefulWidget {
  const VorleseKnopf({super.key, required this.s, required this.onTap});

  final double s;
  final VoidCallback onTap;

  @override
  State<VorleseKnopf> createState() => _VorleseKnopfState();
}

class _VorleseKnopfState extends State<VorleseKnopf>
    with SingleTickerProviderStateMixin {
  Timer? _hinweis;
  Timer? _sperre;
  bool _zeigeHinweis = false;

  /// Wandernde Wellen während der Wiedergabe (2.6 „spielt“).
  late final AnimationController _wellen;
  late final ValueListenable<bool> _sprichtWert;

  @override
  void initState() {
    super.initState();
    _wellen = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _sprichtWert = Sprache.sprichtWert;
    _sprichtWert.addListener(_wiedergabePruefen);
    _wellenSteuern(); // noch ohne setState (initState baut gleich neu)
  }

  /// Startet/stoppt die Wellen passend zum Wiedergabezustand.
  void _wellenSteuern() {
    final spielt = _sprichtWert.value && !Sprache.stumm;
    if (spielt && !animationenAus) {
      if (!_wellen.isAnimating) _wellen.repeat();
    } else if (_wellen.isAnimating) {
      _wellen.stop();
      _wellen.value = 0;
    }
  }

  /// Zustandswechsel „bereit“ ↔ „spielt“ neu zeichnen.
  void _wiedergabePruefen() {
    if (!mounted) return;
    _wellenSteuern();
    setState(() {});
  }

  @override
  void dispose() {
    _sprichtWert.removeListener(_wiedergabePruefen);
    _wellen.dispose();
    _hinweis?.cancel();
    _sperre?.cancel();
    super.dispose();
  }

  void _tipp() {
    Sfx.play(Sound.tap);
    if (Sprache.stumm) {
      // Texte bleiben lesbar; das Kind erfährt, warum nichts zu hören ist.
      setState(() => _zeigeHinweis = true);
      _hinweis?.cancel();
      _hinweis = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _zeigeHinweis = false);
      });
      return;
    }
    // Spec 6.2: das gleiche Auslösen innerhalb von 1 s (Doppeltipp) startet
    // nicht neu.
    if (_sperre?.isActive ?? false) return;
    _sperre = Timer(const Duration(seconds: 1), () {});
    // B18: ein noch wartender Auto-Timer darf diese Wiedergabe nicht ein
    // zweites Mal starten.
    AutoVorlesenTakt.manuellGestartet();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final kante = vorleseKnopfGroesse(s);
    final stumm = Sprache.stumm;
    final spielt = !stumm && _sprichtWert.value;
    return Semantics(
      button: true,
      label: stumm
          ? 'Vorlesen, Ton ist aus'
          : (spielt ? 'Vorlesen, spielt' : 'Vorlesen'),
      excludeSemantics: true,
      onTap: _tipp,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('vorlesen'),
              behavior: HitTestBehavior.opaque,
              onTap: _tipp,
              child: AnimatedBuilder(
                animation: _wellen,
                builder: (context, _) => CustomPaint(
                  painter: _LautsprecherPainter(
                    s: s,
                    kante: kante,
                    stumm: stumm,
                    spielt: spielt,
                    t: _wellen.value,
                  ),
                ),
              ),
            ),
          ),
          // Zustandsmarker „spielt“ (2.6) — unsichtbar, aber im Baum prüfbar.
          if (spielt)
            const Positioned(
              left: 0,
              top: 0,
              child: SizedBox.shrink(key: ValueKey('vorlesen-spielt')),
            ),
          if (_zeigeHinweis)
            Positioned(
              left: 0,
              bottom: (kante + 2) * s,
              child: Container(
                key: const ValueKey('vorlesen-hinweis'),
                padding: EdgeInsets.symmetric(
                  horizontal: 3 * s,
                  vertical: 2 * s,
                ),
                color: _flaeche,
                child: Text(
                  'Ton ist aus',
                  style: TextStyle(
                    fontFamily: 'PressStart2P',
                    fontSize: 4.8 * s,
                    height: 1,
                    color: _symbol,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LautsprecherPainter extends CustomPainter {
  _LautsprecherPainter({
    required this.s,
    required this.kante,
    required this.stumm,
    required this.spielt,
    required this.t,
  });

  final double s;
  final double kante;
  final bool stumm;

  /// Läuft gerade eine Wiedergabe? Dann wandern die Wellen.
  final bool spielt;

  /// Phase der Wellen 0…1 (nur bei [spielt] bewegt).
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    // Pergament-Knopf in voller Fläche (Kante ≥ 18).
    g.rect(0, 0, kante, kante, _rahmen);
    g.rect(1, 1, kante - 2, kante - 2, _flaeche);
    g.rect(1, 1, kante - 2, 1, _licht);
    g.rect(1, kante - 3, kante - 2, 2, _schatten);
    // Symbol 18 × 18 mittig.
    final ox = ((kante - 18) / 2).floorToDouble();
    final oy = ox;
    void p(int x, int y, Color c) => g.px(ox + x, oy + y, c);
    g.rect(ox + 4, oy + 7, 3, 4, _symbol);
    for (var i = 0; i < 3; i++) {
      g.rect(ox + 7 + i, oy + 6 - i, 1, 6 + 2 * i, _symbol);
    }
    if (stumm) {
      for (var i = 0; i < 12; i++) {
        p(3 + i, 3 + i, _strich);
        p(4 + i, 3 + i, _strich);
      }
    } else {
      for (final (x, y) in const [(11, 7), (12, 8), (12, 9), (11, 10)]) {
        p(x, y, _symbol);
      }
      // Wellen (2.6): im Zustand „spielt“ wandern sie nach außen.
      final welle = spielt ? (sin(2 * pi * t) + 1) / 2 : 0.0;
      final aussen = spielt ? welle > 0.35 : true;
      final dritte = spielt && welle > 0.7;
      if (aussen) {
        for (final (x, y) in const [
          (13, 5),
          (14, 6),
          (14, 7),
          (14, 8),
          (14, 9),
          (14, 10),
          (14, 11),
          (13, 12),
        ]) {
          p(x, y, _symbol);
        }
      }
      if (dritte) {
        for (final (x, y) in const [
          (15, 4),
          (16, 6),
          (16, 7),
          (16, 8),
          (16, 9),
          (16, 10),
          (15, 13),
        ]) {
          p(x, y, _symbol);
        }
      }
    }
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LautsprecherPainter old) =>
      old.s != s ||
      old.kante != kante ||
      old.stumm != stumm ||
      old.spielt != spielt ||
      old.t != t;
}
