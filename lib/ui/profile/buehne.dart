// Bausteine für die Profil-Screens (A1–A9): Bühne mit ganzzahliger
// Skalierung, Kinder-Look (Pixel-Karten, Banderole, Gold-Knopf) und
// Eltern-Look (grauer Zettel mit orangem Stift, ux-spec 2.3).

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Breite und Höhe der Mockup-Bühne (v7: 128 × 266).
const buehneB = 128.0;
const buehneH = 266.0;

// ----------------------------------------------------------- Eltern-Farben

final elternGrund = hex('#2f2d2b');
final elternKarte = hex('#d8cfc4');
final elternKarteDunkel = hex('#bdb3a7');
final elternRahmen = hex('#6b6259');
final elternText = hex('#2b2420');
final elternOrange = hex('#ff9a5c');
final elternOrangeRand = hex('#8a4a1f');
final elternGefahr = hex('#e0605a');
final elternGefahrRand = hex('#7d2d25');
final elternSpur = hex('#8f857a');
final elternCreme = hex('#fff3d6');
final elternTinte = hex('#2b1c12');
final _dunkelText = hex('#4a2f1b');

/// Maße der Bühne auf dem Bildschirm: [s] logische Pixel pro Bühnenpixel
/// (ganzzahlig in Geräte-Pixeln, scharfe Pixel), [x0]/[oy] Versatz.
class BuehneMass {
  const BuehneMass({
    required this.s,
    required this.x0,
    required this.oy,
    required this.w,
    required this.h,
  });

  /// Wie im Setup-Screen: Breite UND Höhe müssen passen (Fold aufgeklappt).
  factory BuehneMass.von(BoxConstraints box, double dpr) {
    final devPx = max(
      1,
      min(
        (box.maxWidth * dpr / buehneB).floor(),
        (box.maxHeight * dpr / buehneH).floor(),
      ),
    );
    final s = devPx / dpr;
    final w = box.maxWidth / s;
    final h = box.maxHeight / s;
    return BuehneMass(
      s: s,
      x0: ((w - buehneB) / 2).floorToDouble(),
      oy: max(0.0, ((h - buehneH) / 2).floorToDouble()),
      w: w,
      h: h,
    );
  }

  final double s;
  final double x0;
  final double oy;
  final double w;
  final double h;

  /// Kinder-Seite: Position in Bühnen-Pixeln.
  Positioned at(double x, double y, double bw, double bh, Widget child) =>
      Positioned(
        left: (x0 + x) * s,
        top: (oy + y) * s,
        width: bw * s,
        height: bh * s,
        child: child,
      );

  /// Unterkante der Bühne (für Knöpfe am unteren Rand).
  double get unten => max(buehneH, h - 8);
}

/// Trägt die Sollgröße eines [buehnenText] (Stufe laut ux-spec 2.4) durch den
/// Baum, damit der Screenshot-Test die **Sollgröße selbst** absolut gegen
/// Stufe 0,8 prüfen kann statt nur die Schrumpfung (Review R3-04).
class BuehnenTextStufe extends StatelessWidget {
  const BuehnenTextStufe({
    super.key,
    required this.stufe,
    required this.child,
  });

  /// Angeforderte Stufe (1,4 / 1,0 / 0,9 / 0,8).
  final double stufe;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Text in Bühnen-Größe: [size] 1,4 / 1,0 / 0,8 (ux-spec 2.4). Mehrzeilige
/// Texte haben feste Umbrüche; der Text schrumpft, statt überzulaufen.
Widget buehnenText(
  String text,
  double s, {
  double size = 1,
  Color? color,
  bool dunkel = false,
  TextAlign align = TextAlign.center,
  Alignment alignment = Alignment.center,
  bool nurEinZeile = false,
}) {
  final zeilen = text.split('\n').length;
  return BuehnenTextStufe(
    stufe: size,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(
        text,
        textAlign: align,
        maxLines: nurEinZeile ? 1 : zeilen,
        style: pixelText(
          s * size,
          color: color ?? (dunkel ? _dunkelText : null),
        ).copyWith(height: zeilen > 1 ? 1.5 : 1),
      ),
    ),
  );
}

// ----------------------------------------------------------------- Bühne

/// Eine Bühne: Kinder-Look (Nachthimmel) oder Eltern-Look (flaches Grau).
/// [builder] bekommt die Maße und liefert die Inhalte (Stack-Kinder).
class Buehne extends StatefulWidget {
  const Buehne({super.key, required this.kinder, required this.builder});

  final bool kinder;
  final List<Widget> Function(BuildContext context, BuehneMass m) builder;

  @override
  State<Buehne> createState() => _BuehneState();
}

class _BuehneState extends State<Buehne> with SingleTickerProviderStateMixin {
  final _zeit = ValueNotifier<double>(0);
  Ticker? _ticker;

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: ohne Animationen bleibt der Himmel still (Wolken/Funkeln).
    if (widget.kinder && !animationenAus) {
      _ticker = createTicker((d) => _zeit.value = d.inMicroseconds / 1e6)
        ..start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _zeit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final m = BuehneMass.von(box, dpr);
        return Stack(
          children: [
            Positioned.fill(
              child: widget.kinder
                  ? ValueListenableBuilder<double>(
                      valueListenable: _zeit,
                      builder: (context, t, _) =>
                          CustomPaint(painter: _HimmelPainter(m, t)),
                    )
                  : ColoredBox(color: elternGrund),
            ),
            ...widget.builder(context, m),
          ],
        );
      },
    );
  }
}

class _HimmelPainter extends CustomPainter {
  _HimmelPainter(this.m, this.t);

  final BuehneMass m;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(m.s);
    final g = Px(canvas);
    skyScene(g, m.w, m.h);
    driftingClouds(g, m.w, t);
    twinkle(g, m.w, m.h, t);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HimmelPainter old) => old.t != t || old.m.s != m.s;
}

// ----------------------------------------------------------- Kinder-Look

typedef _PixelMaler = void Function(Px g, double w, double h);

class _PixelPainter extends CustomPainter {
  _PixelPainter(this.s, this.w, this.h, this.maler, this.t);

  final double s;
  final double w;
  final double h;
  final _PixelMaler maler;
  final Object? t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    maler(g, w, h);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PixelPainter old) => old.t != t || old.s != s;
}

/// Pergament-Karte ([w] × [h] Bühnenpixel). Gold-Rahmen bei [gewaehlt].
class PixelKarte extends StatelessWidget {
  const PixelKarte({
    super.key,
    required this.s,
    required this.w,
    required this.h,
    this.gewaehlt = false,
    this.gestrichelt = false,
    this.child,
  });

  final double s;
  final double w;
  final double h;
  final bool gewaehlt;
  final bool gestrichelt;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: w * s,
    height: h * s,
    child: CustomPaint(
      painter: _PixelPainter(
        s,
        w,
        h,
        (g, w, h) {
          card(g, 0, 0, w, h, gewaehlt);
          if (gestrichelt) {
            final c = hex('#8a5a32');
            for (var x = 4.0; x < w - 4; x += 4) {
              g.rect(x, 4, 2, 1, c);
              g.rect(x, h - 5, 2, 1, c);
            }
            for (var y = 4.0; y < h - 4; y += 4) {
              g.rect(4, y, 1, 2, c);
              g.rect(w - 5, y, 1, 2, c);
            }
          }
        },
        '$gewaehlt$gestrichelt',
      ),
      child: child,
    ),
  );
}

/// Rote Banderole mit Creme-Text, ≤ 14 Zeichen bei Stufe 1,0.
class Banderole extends StatelessWidget {
  const Banderole({
    super.key,
    required this.s,
    required this.text,
    this.w = 100,
  });

  final double s;
  final String text;
  final double w;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (w + 12) * s,
    height: 15 * s,
    child: CustomPaint(
      painter: _PixelPainter(s, w + 12, 15, (g, _, _) => ribbon(g, 6, 0, w), w),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 2 * s),
        child: buehnenText(text, s, nurEinZeile: true),
      ),
    ),
  );
}

/// Fokus-fähiger Knopf mit Zuständen (normal, gedrückt, Fokus, deaktiviert).
class FokusKnopf extends StatefulWidget {
  const FokusKnopf({
    super.key,
    required this.label,
    required this.onTap,
    required this.builder,
    this.enabled = true,
    this.autofocus = false,
    this.wackelnBeiDeaktiviert = true,
    this.s,
  });

  final String label;
  final VoidCallback onTap;

  /// Bühnen-Skalierung: gesetzt → Trefferfläche mindestens 48 dp (R2b-06).
  final double? s;
  final bool enabled;
  final bool autofocus;
  final bool wackelnBeiDeaktiviert;

  /// Baut das Aussehen je Zustand.
  final Widget Function(BuildContext context, bool fokus, bool gedrueckt)
  builder;

  @override
  State<FokusKnopf> createState() => _FokusKnopfState();
}

class _FokusKnopfState extends State<FokusKnopf> {
  bool _fokus = false;
  bool _gedrueckt = false;

  void _tipp() {
    if (widget.enabled) {
      widget.onTap();
    } else {
      Sfx.play(Sound.wrong);
    }
  }

  @override
  Widget build(BuildContext context) => _mitTreffer(
    Semantics(
    button: true,
    enabled: widget.enabled,
    label: widget.label,
    onTap: _tipp,
    excludeSemantics: true,
    child: FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (v) => setState(() => _fokus = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _tipp();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tipp,
        onTapDown: (_) => setState(() => _gedrueckt = true),
        onTapUp: (_) => setState(() => _gedrueckt = false),
        onTapCancel: () => setState(() => _gedrueckt = false),
        child: widget.builder(context, _fokus, _gedrueckt),
      ),
    ),
    ),
  );

  /// Trefferfläche ≥ 48 dp (R2b-06). Muss *ganz außen* um den Knopf liegen:
  /// Jede RenderBox darüber (Semantics, Focus, GestureDetector) prüft sonst
  /// selbst, ob der Tipp in ihrer Größe liegt, und schneidet den Rand ab.
  Widget _mitTreffer(Widget kind) =>
      widget.s == null ? kind : Trefferflaeche(s: widget.s!, child: kind);
}

/// Aussehen eines [KinderKnopf] (ux-spec 8.4).
enum KnopfStil {
  /// Hauptknopf (H, 2.6): Gold mit Beigerand.
  haupt,

  /// „Weiter“ kompakt (K): Gold `#ffd25e`, Holzrahmen `#8d6136`, Glanz
  /// `#ffe07a`, Schatten `#74492a`.
  weiter,

  /// Zweitknopf (Z): Holz `#8d6136`, Rand `#74492a`, Text Creme.
  holz,
}

/// Knopf der Kinder (Gold oder Holz, [w] × [h] Bühnenpixel).
class KinderKnopf extends StatelessWidget {
  const KinderKnopf({
    super.key,
    required this.s,
    required this.label,
    required this.onTap,
    this.w = 116,
    this.h = 26,
    this.enabled = true,
    this.groesse = 1,
    this.semantik,
    this.hell = false,
    this.symbol,
    this.stil = KnopfStil.haupt,
    this.pfeil = false,
    this.gedimmt = false,
  });

  final double s;
  final String label;
  final VoidCallback onTap;
  final double w;
  final double h;
  final bool enabled;
  final double groesse;
  final String? semantik;

  /// Pergament statt Gold (Zweitknöpfe).
  final bool hell;

  /// Pixelbild statt Text (Pfeil, Buch).
  final List<String>? symbol;

  /// Aussehen (H, K oder Z), siehe [KnopfStil].
  final KnopfStil stil;

  /// Pfeil-Glyph (4 × 7 px) rechts neben dem Text.
  final bool pfeil;

  /// Nur das Aussehen „deaktiviert“; der Tipp kommt trotzdem an (Setup:
  /// leerer Name → eigene Zeile statt stummem Knopf).
  final bool gedimmt;

  Color get _textFarbe => !enabled || gedimmt
      ? hex('#8f857a')
      : stil == KnopfStil.holz
      ? elternCreme
      : _dunkelText;

  @override
  Widget build(BuildContext context) => FokusKnopf(
    s: s,
    label: semantik ?? label,
    onTap: onTap,
    enabled: enabled,
    builder: (context, fokus, gedrueckt) => SizedBox(
      width: w * s,
      height: h * s,
      child: CustomPaint(
        painter: _PixelPainter(
          s,
          w,
          h,
          (g, w, h) {
            if (fokus) {
              g.rect(-3, -3, w + 6, h + 6, elternCreme);
              g.rect(-1, -1, w + 2, h + 2, elternTinte);
            }
            final aus = !enabled || gedimmt;
            switch (stil) {
              case KnopfStil.haupt:
                pixelButton(
                  g,
                  0,
                  0,
                  w,
                  h,
                  pressed: gedrueckt,
                  disabled: !enabled,
                  fill: hell ? null : '#ffd25e',
                );
              case KnopfStil.weiter:
                holzKnopf(
                  g,
                  0,
                  0,
                  w,
                  h,
                  fill: '#ffd25e',
                  rand: '#8d6136',
                  schatten: '#74492a',
                  glanz: '#ffe07a',
                  pressed: gedrueckt,
                  disabled: aus,
                );
              case KnopfStil.holz:
                holzKnopf(
                  g,
                  0,
                  0,
                  w,
                  h,
                  fill: '#8d6136',
                  rand: '#74492a',
                  schatten: '#5b3b20',
                  glanz: '#a47548',
                  pressed: gedrueckt,
                  disabled: aus,
                );
            }
            if (symbol != null) {
              final sw = symbol!.first.length;
              glyph(
                g,
                symbol!,
                ((w - sw) / 2).floorToDouble(),
                ((h - symbol!.length) / 2).floorToDouble() +
                    (gedrueckt ? 1 : 0),
                enabled ? '#4a2f1b' : '#8f857a',
              );
            }
            if (pfeil) {
              glyph(
                g,
                arrowRight,
                w - 11,
                ((h - arrowRight.length) / 2).floorToDouble() +
                    (gedrueckt ? 1 : 0),
                aus
                    ? '#8f857a'
                    : stil == KnopfStil.holz
                    ? '#fff3d6'
                    : '#4a2f1b',
              );
            }
          },
          '$fokus$gedrueckt$enabled$gedimmt$stil$pfeil',
        ),
        child: symbol != null
            ? null
            : Padding(
                padding: EdgeInsets.fromLTRB(
                  4 * s,
                  (gedrueckt ? 2 : 0) * s,
                  (pfeil ? 14 : 4) * s,
                  (gedrueckt ? 0 : 2) * s,
                ),
                child: buehnenText(
                  label,
                  s,
                  size: groesse,
                  nurEinZeile: true,
                  color: _textFarbe,
                ),
              ),
      ),
    ),
  );
}

/// Ein Sprite ([PixelSprite]) in Bühnen-Größe.
class SpriteBild extends StatelessWidget {
  const SpriteBild({
    super.key,
    required this.s,
    required this.sprite,
    this.skala = 1,
  });

  final double s;
  final PixelSprite sprite;
  final double skala;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: sprite.width * skala * s,
    height: sprite.height * skala * s,
    child: CustomPaint(
      painter: _SpritePainter(sprite, s, skala),
    ),
  );
}

class _SpritePainter extends CustomPainter {
  _SpritePainter(this.sprite, this.s, this.skala);

  final PixelSprite sprite;
  final double s;
  final double skala;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    drawPixelImage(canvas, sprite.image, 0, 0, scale: skala);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpritePainter old) =>
      old.sprite != sprite || old.s != s || old.skala != skala;
}

/// Porträt: Figur mit Haarfarbe, Begleiter klein unten rechts davor.
class ProfilPortrait extends StatelessWidget {
  const ProfilPortrait({
    super.key,
    required this.s,
    required this.figur,
    required this.haarfarbe,
    this.begleiter,
    this.groesse = 32,
  });

  final double s;
  final Figur figur;
  final Haarfarbe haarfarbe;
  final Begleiter? begleiter;
  final double groesse;

  @override
  Widget build(BuildContext context) {
    final k = groesse / 16;
    return SizedBox(
      width: groesse * s,
      height: groesse * s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: SpriteBild(
              s: s,
              sprite: kidSprite(figur, haarfarbe),
              skala: k,
            ),
          ),
          if (begleiter != null)
            Positioned(
              right: -4 * s,
              bottom: -2 * s,
              width: 12 * s,
              height: 12 * s,
              child: FittedBox(
                child: SpriteBild(s: 1, sprite: buddySprite(begleiter!)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Mut-Stern (9 × 9): gold gefüllt oder leer (graue Kontur).
const mutSternBild = [
  '....#....',
  '....#....',
  '...###...',
  '#########',
  '.#######.',
  '..#####..',
  '..##.##..',
  '.##...##.',
  '.#.....#.',
];

class MutStern extends StatelessWidget {
  const MutStern({super.key, required this.s, this.gefuellt = true});

  final double s;
  final bool gefuellt;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 9 * s,
    height: 9 * s,
    child: CustomPaint(
      painter: _PixelPainter(
        s,
        9,
        9,
        (g, w, h) {
          glyph(g, mutSternBild, 0, 0, gefuellt ? '#ffd25e' : '#8f857a');
          if (gefuellt) {
            g.px(4, 3, hex('#fff6c2'));
            g.px(4, 4, hex('#fff6c2'));
          }
        },
        gefuellt,
      ),
    ),
  );
}

/// Zahnrad-Symbol 14 × 14.
const zahnradBild = [
  '.....##.##.....',
  '....#########..',
  '...##########..',
  '.######..#####.',
  '.#####....####.',
  '######....#####',
  '.#####....####.',
  '.######..#####.',
  '...##########..',
  '....#########..',
  '.....##.##.....',
];

const buchBild = [
  '##########..',
  '#.#####.##..',
  '#.#####.##..',
  '#.#...#.##..',
  '#.#####.##..',
  '#.#...#.##..',
  '#.#####.##..',
  '#.......##..',
  '##########..',
];

/// Kleines Wölkchen (Hinweis, 2 s sichtbar).
class Woelkchen extends StatelessWidget {
  const Woelkchen({super.key, required this.s, required this.text});

  final double s;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: text,
    child: PixelKarte(
      s: s,
      w: 112,
      h: 28,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 7 * s, vertical: 4 * s),
        child: buehnenText(text, s, size: 0.8, dunkel: true),
      ),
    ),
  );
}

// ----------------------------------------------------------- Eltern-Look

enum KnopfArt { primaer, sekundaer, gefahr }

/// Eltern-Knopf (Höhe 20): orange / grau / rot, mit Fokusring.
class ElternKnopf extends StatelessWidget {
  const ElternKnopf({
    super.key,
    required this.s,
    required this.label,
    required this.onTap,
    this.art = KnopfArt.sekundaer,
    this.enabled = true,
    this.autofocus = false,
    this.h = 20,
    this.w,
    this.groesse = 1,
    this.icon,
  });

  final double s;
  final String label;

  /// Symbol statt Text (Stift, Mülleimer); [label] bleibt Semantik-Name.
  final IconData? icon;
  final VoidCallback onTap;
  final KnopfArt art;
  final bool enabled;
  final bool autofocus;
  final double h;
  final double? w;
  final double groesse;

  @override
  Widget build(BuildContext context) {
    final (fill, rand, text) = switch (art) {
      KnopfArt.primaer => (elternOrange, elternOrangeRand, elternTinte),
      KnopfArt.sekundaer => (elternKarteDunkel, elternRahmen, elternText),
      KnopfArt.gefahr => (elternGefahr, elternGefahrRand, elternTinte),
    };
    return FokusKnopf(
      s: s,
      label: label,
      onTap: onTap,
      enabled: enabled,
      autofocus: autofocus,
      builder: (context, fokus, gedrueckt) => Container(
        width: w == null ? null : w! * s,
        height: h * s,
        padding: EdgeInsets.all(fokus ? 1 * s : 0),
        decoration: BoxDecoration(
          border: Border.all(
            color: fokus ? elternCreme : Colors.transparent,
            width: 2 * s,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: enabled ? fill : elternKarteDunkel,
            border: Border.all(
              color: enabled ? (fokus ? elternTinte : rand) : elternRahmen,
              width: 2 * s,
            ),
          ),
          alignment: Alignment.center,
          padding: EdgeInsets.fromLTRB(
            4 * s,
            gedrueckt ? 2 * s : 0,
            4 * s,
            gedrueckt ? 0 : 2 * s,
          ),
          child: icon != null
              ? Icon(icon, size: 10 * s, color: enabled ? text : elternSpur)
              : buehnenText(
                  label,
                  s,
                  size: groesse,
                  color: enabled ? text : elternSpur,
                  nurEinZeile: !label.contains('\n'),
                ),
        ),
      ),
    );
  }
}

/// Eltern-Banderole („Für Eltern“): grau, Creme-Text.
class ElternBanderole extends StatelessWidget {
  const ElternBanderole({
    super.key,
    required this.s,
    required this.text,
    this.breit = false,
  });

  final double s;
  final String text;

  /// Füllt die verfügbare Breite statt fester 100 Pixel.
  final bool breit;

  @override
  Widget build(BuildContext context) => Container(
    height: 14 * s,
    width: breit ? null : 100 * s,
    alignment: Alignment.center,
    padding: EdgeInsets.symmetric(horizontal: 4 * s),
    decoration: BoxDecoration(
      color: elternRahmen,
      border: Border.all(color: elternTinte, width: 1 * s),
    ),
    child: buehnenText(text, s, nurEinZeile: true, color: elternCreme),
  );
}

/// Eltern-Karte (hellgrau) als Flächenhintergrund.
class ElternKarte extends StatelessWidget {
  const ElternKarte({
    super.key,
    required this.s,
    required this.child,
    this.dunkel = false,
    this.padding = 8,
  });

  final double s;
  final Widget child;
  final bool dunkel;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding * s),
    decoration: BoxDecoration(
      color: dunkel ? elternKarteDunkel : elternKarte,
      border: Border.all(color: elternRahmen, width: 2 * s),
    ),
    child: child,
  );
}

/// Auswahlkarte (Alter, Gruselstufe): gewählt = oranger Rand + Häkchen.
class ElternAuswahl extends StatelessWidget {
  const ElternAuswahl({
    super.key,
    required this.s,
    required this.label,
    required this.gewaehlt,
    required this.onTap,
    this.untertext,
    this.groesse = 1,
    this.h = 30,
    this.semantik,
  });

  final double s;
  final String label;
  final String? untertext;
  final bool gewaehlt;
  final VoidCallback onTap;
  final double groesse;
  final double h;
  final String? semantik;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: gewaehlt,
    child: FokusKnopf(
      label: semantik ?? label,
      onTap: onTap,
      builder: (context, fokus, gedrueckt) => Container(
        height: h * s,
        padding: EdgeInsets.all(fokus ? 1 * s : 0),
        decoration: BoxDecoration(
          border: Border.all(
            color: fokus ? elternCreme : Colors.transparent,
            width: 2 * s,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: gedrueckt ? elternKarte : elternKarteDunkel,
            border: Border.all(
              color: gewaehlt ? elternOrange : elternRahmen,
              width: 2 * s,
            ),
          ),
          padding: EdgeInsets.symmetric(horizontal: 4 * s, vertical: 2 * s),
          child: Stack(
            children: [
              Center(
                child: untertext == null
                    ? buehnenText(
                        label,
                        s,
                        size: groesse,
                        color: elternText,
                        nurEinZeile: true,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: buehnenText(
                              label,
                              s,
                              size: groesse,
                              color: elternText,
                              nurEinZeile: true,
                            ),
                          ),
                          SizedBox(height: 3 * s),
                          Flexible(
                            child: buehnenText(
                              untertext!,
                              s,
                              size: 0.8,
                              color: elternText,
                            ),
                          ),
                        ],
                      ),
              ),
              if (gewaehlt)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    width: 8 * s,
                    height: 8 * s,
                    color: elternOrange,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check,
                      size: 7 * s,
                      color: elternText,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Schalter 32 × 14: aus grau, an orange.
class ElternSchalter extends StatelessWidget {
  const ElternSchalter({
    super.key,
    required this.s,
    required this.label,
    required this.wert,
    required this.onChanged,
  });

  final double s;
  final String label;
  final bool wert;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: wert,
    child: FokusKnopf(
      label: label,
      onTap: () => onChanged(!wert),
      builder: (context, fokus, gedrueckt) => SizedBox(
        height: 18 * s,
        child: Row(
          children: [
            Expanded(
              child: buehnenText(
                label,
                s,
                size: 0.8,
                color: elternText,
                alignment: Alignment.centerLeft,
                nurEinZeile: true,
              ),
            ),
            SizedBox(width: 4 * s),
            Container(
              width: 32 * s,
              height: 14 * s,
              padding: EdgeInsets.all(2 * s),
              decoration: BoxDecoration(
                color: wert ? elternOrange : elternSpur,
                border: Border.all(
                  color: fokus ? elternCreme : elternTinte,
                  width: (fokus ? 2 : 1) * s,
                ),
              ),
              alignment: wert ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 10 * s,
                color: elternTinte,
                child: wert
                    ? Icon(Icons.check, size: 8 * s, color: elternOrange)
                    : null,
              ),
            ),
            SizedBox(width: 2 * s),
            SizedBox(
              width: 14 * s,
              child: buehnenText(
                wert ? 'an' : 'aus',
                s,
                size: 0.8,
                color: elternText,
                nurEinZeile: true,
                alignment: Alignment.centerLeft,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Regler 0–100 in 10er-Schritten, Zahl rechts.
class ElternRegler extends StatelessWidget {
  const ElternRegler({
    super.key,
    required this.s,
    required this.label,
    required this.wert,
    required this.onChanged,
    this.onChangeEnd,
  });

  final double s;
  final String label;
  final int wert;
  final ValueChanged<int> onChanged;
  final ValueChanged<int>? onChangeEnd;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 20 * s,
    child: Row(
      children: [
        SizedBox(
          width: 40 * s,
          child: buehnenText(
            label,
            s,
            size: 0.8,
            color: elternText,
            alignment: Alignment.centerLeft,
            nurEinZeile: true,
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 6 * s,
              activeTrackColor: elternOrange,
              inactiveTrackColor: elternSpur,
              thumbColor: elternOrange,
              overlayColor: elternCreme.withValues(alpha: 0.3),
              activeTickMarkColor: Colors.transparent,
              inactiveTickMarkColor: Colors.transparent,
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              value: wert.toDouble(),
              max: 100,
              divisions: 10,
              semanticFormatterCallback: (v) => '${v.round()} Prozent',
              label: label,
              onChanged: (v) => onChanged(v.round()),
              onChangeEnd: (v) => onChangeEnd?.call(v.round()),
            ),
          ),
        ),
        SizedBox(
          width: 28 * s,
          child: buehnenText(
            '$wert %',
            s,
            size: 0.8,
            color: elternText,
            alignment: Alignment.centerRight,
            nurEinZeile: true,
          ),
        ),
      ],
    ),
  );
}

/// Eltern-Seite: scrollbare Spalte in Bühnenbreite; [unten] klebt am
/// unteren Rand (Hauptknopf im Daumenbereich), wenn Platz ist.
class ElternSeite extends StatelessWidget {
  const ElternSeite({
    super.key,
    required this.m,
    required this.oben,
    this.unten = const [],
  });

  final BuehneMass m;
  final List<Widget> oben;
  final List<Widget> unten;

  @override
  Widget build(BuildContext context) {
    final s = m.s;
    return Positioned(
      left: m.x0 * s,
      top: 0,
      width: buehneB * s,
      bottom: 0,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              6 * s,
              0,
              6 * s,
              MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: 10 * s),
                    ...oben,
                    const Spacer(),
                    ...unten,
                    SizedBox(height: 8 * s),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog in Eltern-Grau über einem Dimmer (60 % schwarz).
class ElternDialog extends StatelessWidget {
  const ElternDialog({
    super.key,
    required this.m,
    required this.titel,
    required this.inhalt,
    required this.knoepfe,
  });

  final BuehneMass m;
  final String titel;
  final List<Widget> inhalt;
  final List<Widget> knoepfe;

  @override
  Widget build(BuildContext context) {
    final s = m.s;
    return Positioned.fill(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: titel,
        child: Stack(
          children: [
            const ModalBarrier(color: Color(0x99000000), dismissible: false),
            Center(
              child: SizedBox(
                width: 116 * s,
                child: FocusScope(
                  child: ElternKarte(
                    s: s,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 12 * s,
                          child: buehnenText(
                            titel,
                            s,
                            color: elternText,
                            nurEinZeile: true,
                          ),
                        ),
                        SizedBox(height: 6 * s),
                        ...inhalt,
                        SizedBox(height: 8 * s),
                        for (final k in knoepfe) ...[
                          k,
                          SizedBox(height: 4 * s),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Abschnitts-Überschrift im Eltern-Menü (Stufe 1,0, linksbündig).
Widget elternUeberschrift(String text, double s) => SizedBox(
  height: 14 * s,
  child: buehnenText(
    text,
    s,
    color: elternCreme,
    alignment: Alignment.centerLeft,
    nurEinZeile: true,
  ),
);

/// Fließtext (Stufe 0,8) in Eltern-Farben auf dem Grund.
Widget elternInfo(String text, double s, {Color? color}) => buehnenText(
  text,
  s,
  size: 0.8,
  color: color ?? elternKarte,
  align: TextAlign.center,
);
