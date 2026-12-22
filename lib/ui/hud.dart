import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/game/sternchen.dart'
    show sternHuepferMs, sternFlugEndeMs;
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/farben.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/profile/buehne.dart' show KinderKnopf, KnopfStil;
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:dreamfall/ui/weiter_knopf.dart' show zweitHoehe;
import 'package:flutter/material.dart';

final _ink = hex('#2b1c12');
final _wood = KinderFarben.holz; // R1-08: vorher #a0703f (3,90 : 1 mit Creme)
final _woodHi = hex('#c99257');
final _woodLo = hex('#74492a');
final _grain = hex('#8d5f35');
final _nail = hex('#e8d3a8');
final _nailShade = hex('#9b8462');
final _cream = hex('#fff3d6');
final _warn = KinderFarben.status; // R1-08: vorher #ff9a86 (2,09 : 1 auf Holz)
final _darkText = hex('#4a2f1b');

/// Holzschild aus Mockup v4 (`plank`).
void plank(Px g, double x, double y, double w, double h) {
  g.rect(x, y, w, h, _ink);
  g.rect(x + 1, y + 1, w - 2, h - 2, _wood);
  g.rect(x + 1, y + 1, w - 2, 1, _woodHi);
  g.rect(x + 1, y + h - 3, w - 2, 2, _woodLo);
  for (var gy = y + 6; gy < y + h - 4; gy += 6) {
    for (var gx = x + 4; gx < x + w - 4; gx++) {
      if (((gx * 7 + gy * 13).toInt() % 11) < 4) g.px(gx, gy, _grain);
    }
  }
  for (final (nx, ny) in [
    (x + 2, y + 2),
    (x + w - 4, y + 2),
    (x + 2, y + h - 5),
    (x + w - 4, y + h - 5),
  ]) {
    g.rect(nx, ny, 2, 2, _nail);
    g.px(nx + 1, ny + 1, _nailShade);
  }
}

/// Zeitleiste mit 12 Abschnitten (`timerBar` aus v4).
void timerBar(Px g, double x, double y, double w, int lit, bool blinkOff) {
  g.rect(x, y, w, 5, _ink);
  const n = 12;
  final frac = lit / n;
  final col = frac > 0.5
      ? hex('#ffd25e')
      : frac > 0.25
      ? hex('#ff9a5c')
      : hex('#e8504a');
  final seg = (w - 4) / n;
  for (var i = 0; i < n; i++) {
    var c = i < lit ? col : hex('#4a3a30');
    if (blinkOff && i == lit - 1 && frac <= 0.25) c = hex('#4a3a30');
    g.rect(x + 2 + i * seg, y + 1, seg - 1, 3, c);
  }
}

/// Schrifthöhe (1 em) in Welt-Pixeln bei `size` 1. Press Start 2P ist eine
/// Pixelschrift mit quadratischem Raster: jedes Zeichen ist genau 1 em breit
/// (kein Zeichenabstand nötig). 6 Welt-Pixel pro em ergeben ungefähr die
/// Versalhöhe der früheren Monospace-Schrift bei 8, aber mit 6 statt 4,8
/// Pixeln Zeichenbreite. Die Kästen im Layout sind darauf ausgelegt.
const pixelFontEm = 6.0;

TextStyle pixelText(double scale, {Color? color}) => TextStyle(
  fontFamily: 'PressStart2P',
  fontWeight: FontWeight.normal,
  fontSize: pixelFontEm * scale,
  height: 1,
  color: color ?? _cream,
  letterSpacing: 0,
);

/// Text, der in seinen Kasten passt (Lesbarkeits-Regel: nie über den Rand).
Widget fitText(
  String text,
  TextStyle style, {
  Alignment alignment = Alignment.centerLeft,
}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: alignment,
  child: Text(text, style: style, maxLines: 1),
);

class Hud extends StatefulWidget {
  const Hud({super.key, required this.game});

  final DreamfallGame game;

  @override
  State<Hud> createState() => _HudState();
}

class _HudState extends State<Hud> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: Blinken der Zeitleiste ruht bei „Animationen entfernen“.
    if (!animationenAus) _ticker.repeat();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    return SafeArea(
      child: AnimatedBuilder(
        animation: Listenable.merge([game.hud, game.pixelScale]),
        builder: (context, _) {
          final d = game.hud.value;
          final s = game.pixelScale.value;
          final rand = MediaQuery.paddingOf(context);
          game.sicherheitsRand = rand;
          return LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth / s; // Breite in Welt-Pixeln
              final h = box.maxHeight / s;
              final leftW = (w * 0.52).floorToDouble();
              final rightX = leftW + 6;
              final rightW = w - rightX - 2;
              final bottomY = h - 40;
              final mm = d.seconds ~/ 60;
              final ss = (d.seconds % 60).toString().padLeft(2, '0');
              final status = !d.started
                  ? 'Wisch los!'
                  : d.solved == d.total
                  ? 'Tür offen!'
                  : 'Nebel kommt!';

              Widget at(
                double x,
                double y,
                double bw,
                double bh,
                Widget c, {
                Key? key,
              }) =>
                  Positioned(
                    key: key,
                    left: x * s,
                    top: y * s,
                    width: bw * s,
                    height: bh * s,
                    child: c,
                  );

              return Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _ticker,
                        builder: (context, _) => CustomPaint(
                          painter: _HudPainter(
                            data: d,
                            scale: s,
                            leftW: leftW,
                            rightX: rightX,
                            rightW: rightW,
                            bottomY: bottomY,
                            width: w,
                            blink: _ticker.value < 0.5,
                            // Sicherheitsabstand in Welt-Pixeln: Der Flug
                            // rechnet vom Bildschirm ins HUD um.
                            ursprung: Offset(rand.left / s, rand.top / s),
                          ),
                        ),
                      ),
                    ),
                  ),
                  at(
                    7,
                    7,
                    leftW - 12,
                    12,
                    fitText('Level ${d.level}', pixelText(s)),
                  ),
                  // Zähler „Mut-Sterne unterwegs“ (9.3, 11.6): Sternchen und
                  // abgegebene Schäfchen. Zahl rechts im Schild, erst ab dem ersten Fund; nie die Gesamtzahl.
                  if (d.sterne > 0)
                    at(
                      leftW - 24,
                      7,
                      20,
                      12,
                      Semantics(
                        container: true,
                        label: 'Mut-Sterne unterwegs: ${d.sterne}',
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: EdgeInsets.only(left: 11 * s),
                            child: fitText('${d.sterne}', pixelText(s)),
                          ),
                        ),
                      ),
                    ),
                  // Wegweiser (9.4): gezeichnet wird er im Spiel (unter dem
                  // HUD); hier steht nur die Ansage, neu nur bei Änderung.
                  if (d.wegweiser != null)
                    at(
                      key: const ValueKey('semantik-wegweiser'),
                      d.wegweiserOrt.dx - rand.left / s,
                      d.wegweiserOrt.dy - rand.top / s,
                      15,
                      15,
                      Semantics(
                        container: true,
                        liveRegion: true,
                        label: d.wegweiser,
                        // Leer und ohne Tipp-Behandlung: nimmt keine Eingabe an.
                        child: const SizedBox.expand(),
                      ),
                    ),
                  // Tor (9.5): nur die Ansage, neu bei „zu“ → „offen“ (L3-18).
                  if (d.tor != null)
                    at(
                      key: const ValueKey('semantik-tor'),
                      d.torOrt.dx - rand.left / s,
                      d.torOrt.dy - rand.top / s,
                      16,
                      16,
                      Semantics(
                        container: true,
                        liveRegion: true,
                        label: d.tor,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  // Laternen, Schäfchen, Versteck (11.2 bis 11.4): nur die Ansage, wie
                  // beim Tor.
                  for (final (art, liste, b, h) in [
                    ('laterne', d.laternen, 8.0, 14.0),
                    ('schaefchen', d.schaefchen, 16.0, 10.0),
                    ('versteck', [d.versteck], 16.0, 16.0),
                  ])
                    for (final (i, l) in liste.indexed)
                      if (l != null)
                        at(
                          key: ValueKey('semantik-$art-$i'),
                          l.ort.dx - rand.left / s,
                          l.ort.dy - rand.top / s,
                          b,
                          h,
                          Semantics(
                            container: true,
                            liveRegion: l.ansagen,
                            label: l.text,
                            child: const SizedBox.expand(),
                          ),
                        ),
                  at(
                    rightX + 13,
                    7,
                    rightW - 17,
                    12,
                    fitText('$mm:$ss', pixelText(s)),
                  ),
                  at(
                    4 + d.total * 17.0 + 4,
                    bottomY + 8,
                    40,
                    12,
                    fitText('${d.solved}/${d.total}', pixelText(s)),
                  ),
                  // Atem-Pause, einmal pro Level
                  at(
                    w - 52,
                    bottomY + 4,
                    46,
                    18,
                    GestureDetector(
                      key: const ValueKey('atem-pause'),
                      behavior: HitTestBehavior.opaque,
                      onTap: game.startBreathPause,
                      child: Padding(
                        padding: EdgeInsets.only(left: 15 * s, right: 2 * s),
                        child: fitText(
                          'Atmen',
                          pixelText(
                            s,
                            color: d.atemAvailable ? _darkText : hex('#8f857a'),
                          ),
                          alignment: Alignment.center,
                        ),
                      ),
                    ),
                  ),
                  at(
                    8,
                    bottomY + 24,
                    w - 16,
                    11,
                    fitText(
                      status,
                      pixelText(s, color: _warn),
                      alignment: Alignment.center,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _HudPainter extends CustomPainter {
  _HudPainter({
    required this.data,
    required this.scale,
    required this.leftW,
    required this.rightX,
    required this.rightW,
    required this.bottomY,
    required this.width,
    required this.blink,
    this.ursprung = Offset.zero,
  });

  final HudData data;
  final double scale;
  final double leftW;
  final double rightX;
  final double rightW;
  final double bottomY;
  final double width;
  final bool blink;

  /// Sicherheitsabstand (links, oben) in Welt-Pixeln.
  final Offset ursprung;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final g = Px(canvas);
    plank(g, 2, 2, leftW, 22);
    plank(g, rightX, 2, rightW, 22);
    g.image(hourglassSprite.image, rightX + 5, 8);
    timerBar(g, 2, 25, width - 4, data.segments, blink);
    plank(g, 2, bottomY, width - 4, 38);
    for (var i = 0; i < data.total; i++) {
      final sprite = i < data.solved ? crystalDone : crystalGrey;
      g.image(sprite.image, 6 + i * 17.0, bottomY + 4);
    }
    // Mini-Grummel mit der aktuellen Entwicklungsstufe (ux-spec 4.2).
    drawGrummelMini(g, width - 64, bottomY + 6, data.grummelStufe);
    final ax = width - 52;
    pixelButton(
      g,
      ax,
      bottomY + 4,
      46,
      18,
      disabled: !data.atemAvailable,
      fill: data.atemAvailable
          ? KinderFarben.aktionHex
          : null, // R1-09: kein Blau als Akzent
    );
    g.image(cloudSprite.image, ax + 3, bottomY + 9);
    _zeichneSternchenZaehler(g);
    g.flush();
    canvas.restore();
  }

  /// Zähler im linken Schild (Stern bei `leftW − 24, 8`) und die Sterne im
  /// Flug dorthin (9.3). Die Zahl selbst steht als Text im Widget-Baum.
  void _zeichneSternchenZaehler(Px g) {
    final sx = leftW - 24, sy = 8.0;
    if (data.sterne > 0) {
      final ms = data.zaehlerMs;
      final hupf = ms != null && ms < 100 ? 2 : 0;
      g.image(sternchenSprite.image, sx, sy - hupf);
      if (ms != null) {
        // Phase 3: 4 Funkel-Pixel um den Zähler.
        final hell = hex('#fff6c2');
        for (final (dx, dy) in [(-2, 1), (10, -1), (-1, 11), (10, 10)]) {
          g.px(sx + dx, sy + dy, hell);
        }
      }
    }
    // Phase 2: Bogen mit Kontrollpunkt 24 px über der Streckenmitte, dahinter
    // 3 Funkel-Kreuze im Abstand von je 40 ms.
    const flugMs = sternFlugEndeMs - sternHuepferMs;
    for (final f in data.fluege) {
      final p0 = Offset(f.startX, f.startY) - ursprung;
      final p2 = Offset(sx, sy);
      final ctrl = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2 - 24);
      Offset at(double t) {
        final u = 1 - t;
        return p0 * (u * u) + ctrl * (2 * u * t) + p2 * (t * t);
      }

      for (var k = 3; k >= 1; k--) {
        final t = (f.ms - sternHuepferMs - k * 40) / flugMs;
        if (t < 0) continue;
        final p = at(t.clamp(0.0, 1.0));
        funkelKreuz(g, p.dx.round() + 4, p.dy.round() + 4);
      }
      final p = at(((f.ms - sternHuepferMs) / flugMs).clamp(0.0, 1.0));
      g.image(sternchenSprite.image, p.dx.round(), p.dy.round());
    }
  }

  @override
  bool shouldRepaint(_HudPainter old) =>
      old.data != data ||
      old.scale != scale ||
      old.blink != blink ||
      old.width != width;
}

// ---------------------------------------------------------------------------

final _parch = hex('#f7e9c6');
final _parchD = hex('#efdcb1');
final _frame = hex('#8a5a32');
final _frameHi = hex('#b07a48');
final _ribbon = KinderFarben.banderole; // R1-08: vorher #e0605a (3,18 : 1)
final _ribbonHi = hex('#c9564f');
final _ribbonLo = hex('#b8443f');

/// Pergament-Karte im Mockup-Stil für „eingeholt“ und „geschafft“.
class MessageCard extends StatefulWidget {
  const MessageCard({
    super.key,
    required this.game,
    required this.title,
    required this.text,
    required this.button,
    required this.onPressed,
    this.grummelStufe = 0,
    this.grummelSize = 16,
    this.sprechen,
    this.aufwachen = false,
    this.zweiterKnopf,
    this.onZweit,
    this.sterne,
    this.zusatzzeile,
  });

  final DreamfallGame game;
  final String title;
  final String text;
  final String button;
  final VoidCallback onPressed;

  /// Entwicklungsstufe 0–8 (ux-spec 4.2).
  final int grummelStufe;
  final int grummelSize;

  /// Sprechtext-Id (ux-spec 6); `null` = Karte spricht nicht.
  /// Liest den Haupttext der Karte (beim Öffnen und per Vorlese-Knopf).
  final VoidCallback? sprechen;

  /// Testrunde 1 (B2): Die Geschafft-Karte zeigt das Aufwach-Bild (Kind im
  /// Bett, Morgensonne, Begleiter) statt Grummel (ux-spec 4.3).
  final bool aufwachen;

  /// Zweiter Knopf (ux-spec 4.3: „Nächste Nacht“ **und** „Mut-Buch“).
  /// `null` = nur ein Knopf, wie auf der „eingeholt“-Karte.
  final String? zweiterKnopf;
  final VoidCallback? onZweit;

  /// Geschafft-Karte (4.3, 11.6): Sternzeile mit Rätsel-Sternen (`raetsel`),
  /// gefundenen Sternen (`gefunden`) und Schäfchen-Sternen (`schaefchen`).
  /// Dann steht [text] nur für die Zeilen unter dem Banner („Du hast es
  /// geschafft!“); Summe, „davon gefunden“, „Schäfchen im Bett“ und
  /// [zusatzzeile] haben feste Plätze.
  final ({int raetsel, int gefunden, int schaefchen})? sterne;

  /// Letzte feste Zeile der Geschafft-Karte, z. B. „+1 Hilfe zurück!“
  /// (`null` = Platz bleibt leer, nichts rückt nach).
  final String? zusatzzeile;

  @override
  State<MessageCard> createState() => _MessageCardState();
}

class _MessageCardState extends State<MessageCard>
    with TickerProviderStateMixin, AutoSprechen<MessageCard> {
  late final AnimationController _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: ohne Animationen bleibt das Funkeln stehen.
    if (!animationenAus) _ticker.repeat();
    final st = widget.sterne;
    if (st != null) {
      final n = st.raetsel + st.gefunden + st.schaefchen;
      _auftritt = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: sternAuftrittDauerMs(n)),
      );
      if (animationenAus) {
        // Alles sofort da, ohne Ton.
        _auftritt!.value = 1;
        _plingGespielt = st.gefunden + st.schaefchen;
      } else {
        _auftritt!.addListener(_plinge);
        _auftritt!.forward();
      }
    }
    // Spec 6.2: Auto-Abspielen 500 ms nach dem Erscheinen der Karte.
    autoSprechen(() => widget.sprechen?.call());
  }

  /// Auftritt der Sternzeile (4.3): 300 ms nach dem Öffnen, alle 150 ms einer.
  AnimationController? _auftritt;
  int _plingGespielt = 0;

  int get _auftrittMs => _auftritt == null
      ? 0
      : (_auftritt!.value * _auftritt!.duration!.inMilliseconds).round();

  /// Zu jedem gefundenen und jedem Schäfchen-Stern spielt `pling` mit 60 %
  /// Lautstärke, wenn er erscheint. Sie stehen rechts der Rätsel-Sterne.
  void _plinge() {
    final st = widget.sterne;
    if (st == null) return;
    while (_plingGespielt < st.gefunden + st.schaefchen &&
        _auftrittMs >= sternErscheintMs(st.raetsel + _plingGespielt)) {
      _plingGespielt++;
      Sfx.play(Sound.pling, volume: 0.6);
    }
  }

  @override
  void dispose() {
    _auftritt?.dispose();
    _ticker.dispose();
    super.dispose();
  }

  /// Feste Textplätze der Geschafft-Karte (4.3, 11.6), y in Karten-Pixeln:
  /// 65/74 „Du hast es geschafft!“, 97 Summe, 106 „davon gefunden“ (nur bei
  /// Fund), 115 „Schäfchen im Bett“ (nur mit Schäfchen), 124 Zusatzzeile. Der
  /// Platz bleibt auch leer; nichts rückt nach.
  List<Widget> _geschafftTexte(
    double s,
    double w,
    Widget Function(double, double, double, double, Widget) at,
  ) {
    final st = widget.sterne!;
    final stil = pixelText(s * 0.8, color: _darkText);
    Widget zeile(double y, String text, {bool semantik = true}) {
      final t = fitText(text, stil, alignment: Alignment.center);
      return at(10, y, w - 20, 9, semantik ? t : ExcludeSemantics(child: t));
    }

    final zeilen = widget.text.split('\n');
    return [
      for (var i = 0; i < zeilen.length; i++) zeile(65.0 + 9 * i, zeilen[i]),
      // Sternzeile als ein Semantik-Knoten mit Summe (4.3).
      at(
        0,
        sternZeileY - 1.0,
        w,
        sternGroesse + 2.0,
        Semantics(
          container: true,
          label: sternSemantik(st.raetsel, st.gefunden, s: st.schaefchen),
          excludeSemantics: true,
          child: const SizedBox.expand(),
        ),
      ),
      zeile(
        97,
        sternSumme(st.raetsel, st.gefunden, s: st.schaefchen),
        semantik: false,
      ),
      if (st.gefunden >= 1)
        zeile(106, sternGefundenText(st.gefunden), semantik: false),
      if (st.schaefchen >= 1)
        zeile(115, sternSchaefchenText(st.schaefchen), semantik: false),
      if (widget.zusatzzeile != null) zeile(124, widget.zusatzzeile!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.game.pixelScale.value;
    return LayoutBuilder(
      builder: (context, box) {
        final w = min(box.maxWidth / s - 12, 140.0).floorToDouble();
        // Zwei Knöpfe brauchen eine Zeile mehr (4.3), die Schäfchen noch eine
        // (11.6); 8.4: H 26 hoch, Z ≥ 20.
        final h = widget.zweiterKnopf == null ? 150.0 : 205.0;
        final zh = zweitHoehe(s);
        final hh = knopfKante(26, s);
        final vk = vorleseKnopfGroesse(s);
        // Hauptknopf rückt rechts neben den Lautsprecher (6.2).
        final bx = widget.sprechen != null ? 8 + vk : 8.0;
        Widget at(double x, double y, double bw, double bh, Widget c) =>
            Positioned(
              left: x * s,
              top: y * s,
              width: bw * s,
              height: bh * s,
              child: c,
            );
        return ColoredBox(
          color: const Color(0x99000000),
          child: Center(
            child: SizedBox(
              width: w * s,
              height: h * s,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _ticker,
                        ?_auftritt,
                      ]),
                      builder: (context, _) => CustomPaint(
                        painter: _CardPainter(
                          sterne: widget.sterne,
                          sterneMs: _auftrittMs,
                          sterneSofort: animationenAus,
                          scale: s,
                          w: w,
                          h: h,
                          t: _ticker.value * 60,
                          grummelStufe: widget.grummelStufe,
                          grummelSize: widget.grummelSize,
                          aufwachen: widget.aufwachen,
                          zweiterKnopf: widget.zweiterKnopf != null,
                          hauptX: bx,
                          figur: widget.game.figur,
                          haarfarbe: widget.game.haarfarbe,
                          begleiter: widget.game.begleiter,
                        ),
                      ),
                    ),
                  ),
                  at(
                    14,
                    9,
                    w - 28,
                    11,
                    fitText(
                      widget.title,
                      pixelText(s),
                      alignment: Alignment.center,
                    ),
                  ),
                  if (widget.sterne == null)
                    at(
                      10,
                      68,
                      w - 20,
                      44,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.text,
                          textAlign: TextAlign.center,
                          style: pixelText(
                            s * 0.8,
                            color: _darkText,
                          ).copyWith(height: 1.5),
                        ),
                      ),
                    )
                  else
                    ..._geschafftTexte(s, w, at),
                  // B14 / ux-spec 6.2: Lautsprecher unten links, links neben dem
                  // Hauptknopf (Zeile des Hauptknopfs: h - 30 … h - 8).
                  if (widget.sprechen != null)
                    at(
                      6,
                      h - 8 - vk,
                      vk,
                      vk,
                      VorleseKnopf(s: s, onTap: widget.sprechen!),
                    ),
                  // Zweiter Weg (4.3): „Mut-Buch“ unter „Nächste Nacht“ als
                  // Zweitknopf (Z, 8.4 #7) mit Holz-Hintergrund, Schrift 1,0.
                  if (widget.zweiterKnopf != null)
                    at(
                      (w - min(112.0, w - 16)) / 2,
                      h - 8 - hh - 4 - zh,
                      min(112.0, w - 16),
                      zh,
                      KinderKnopf(
                        key: const ValueKey('karte-zweit'),
                        s: s,
                        label: widget.zweiterKnopf!,
                        w: min(112.0, w - 16),
                        h: zh,
                        stil: KnopfStil.holz,
                        onTap: () {
                          Sfx.play(Sound.tap);
                          widget.onZweit?.call();
                        },
                      ),
                    ),
                  // Hauptknopf (H, 8.4 #6): 26 hoch, echter Knopf.
                  at(
                    bx,
                    h - 8 - hh,
                    w - 8 - bx,
                    hh,
                    KinderKnopf(
                      key: const ValueKey('karte-haupt'),
                      s: s,
                      label: widget.button,
                      w: w - 8 - bx,
                      h: hh,
                      onTap: () {
                        Sfx.play(Sound.tap);
                        widget.onPressed();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardPainter extends CustomPainter {
  _CardPainter({
    this.sterne,
    this.sterneMs = 0,
    this.sterneSofort = false,
    required this.scale,
    required this.w,
    required this.h,
    required this.t,
    required this.grummelStufe,
    required this.grummelSize,
    this.aufwachen = false,
    this.zweiterKnopf = false,
    this.hauptX = 8,
    this.figur = Figur.junge,
    this.haarfarbe = Haarfarbe.braun,
    this.begleiter = Begleiter.schnuffi,
  });

  final ({int raetsel, int gefunden, int schaefchen})? sterne;
  final int sterneMs;
  final bool sterneSofort;

  final double scale;
  final double w;
  final double h;
  final double t;
  final int grummelStufe;
  final int grummelSize;

  /// Testrunde 1 (B2): Aufwach-Bild statt Grummel (ux-spec 4.3).
  final bool aufwachen;
  final bool zweiterKnopf;

  /// Linke Kante des Hauptknopfs (rechts vom Lautsprecher).
  final double hauptX;
  final Figur figur;
  final Haarfarbe haarfarbe;
  final Begleiter begleiter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final g = Px(canvas);
    g.rect(0, 0, w, h, _ink);
    g.rect(1, 1, w - 2, h - 2, _frame);
    g.rect(1, 1, w - 2, 1, _frameHi);
    g.rect(4, 4, w - 8, h - 8, _ink);
    g.rect(5, 5, w - 10, h - 10, _parch);
    for (var i = 0; i < 60; i++) {
      g.px(
        6 + hash2(i, 1) % (w - 12).toInt(),
        6 + hash2(i, 2) % (h - 12).toInt(),
        _parchD,
      );
    }
    // Banderole
    g.rect(8, 6, w - 16, 15, _ink);
    g.rect(9, 7, w - 18, 13, _ribbon);
    g.rect(9, 7, w - 18, 1, _ribbonHi);
    g.rect(9, 18, w - 18, 2, _ribbonLo);
    if (aufwachen) {
      _aufwachSzene(g);
    } else {
      // Grummel
      final cx = (w / 2).round();
      drawGrummelStufe(g, cx, 44, grummelSize, grummelStufe, t);
      if (grummelStufe == 0) {
        // kitzelnde Händchen
        final wig = (t * 6).floor() % 2;
        final arm = hex('#6b7599'), ol = hex('#2b2420');
        for (final sd in [-1, 1]) {
          final ax = sd < 0 ? cx - grummelSize - 4 : cx + grummelSize;
          final ay = 47 + (sd < 0 ? -wig : wig - 1);
          g.rect(ax - 1, ay - 1, 7, 5, ol);
          g.rect(ax, ay, 5, 3, arm);
        }
      }
    }
    final st = sterne;
    if (st != null) {
      zeichneSternzeile(
        g,
        sternZeile(st.raetsel, st.gefunden, w, s: st.schaefchen),
        sterneMs,
        sofort: sterneSofort,
      );
    }
    if (!zweiterKnopf) {
      g.image(starSprite.image, hauptX + 2, h - 44);
      g.image(starSprite.image, w - 17, h - 44);
    }
    g.flush();
    canvas.restore();
  }

  /// Aufwach-Bild (4.3): Kind im Bett, Morgensonne im Fenster, Begleiter
  /// daneben. Ersetzt absichtlich den Grummel der „eingeholt“-Karte — die
  /// Geschafft-Karte ist der Morgen danach.
  void _aufwachSzene(Px g) {
    // Fenster mit Morgensonne (rechts).
    final wx = w - 40;
    g.rect(wx - 1, 25, 34, 30, _ink);
    g.rect(wx, 26, 32, 28, hex('#ffe9a8'));
    g.rect(wx + 15, 26, 1, 28, _ink);
    g.rect(wx, 39, 32, 1, _ink);
    // Sonne: 10 × 10 mit abgerundeten Ecken, dazu vier Strahlen.
    for (var dy = 0; dy < 10; dy++) {
      final breite = dy == 0 || dy == 9
          ? 6.0
          : dy == 1 || dy == 8
          ? 8.0
          : 10.0;
      g.rect(wx + 3 + (10 - breite) / 2, 29 + dy, breite, 1, hex('#ffd25e'));
    }
    final strahl = (t * 2).floor().isEven;
    if (strahl) {
      g.rect(wx + 7, 27, 2, 2, hex('#fff6c2'));
      g.rect(wx + 7, 39, 2, 2, hex('#fff6c2'));
      g.rect(wx + 1, 33, 2, 2, hex('#fff6c2'));
      g.rect(wx + 13, 33, 2, 2, hex('#fff6c2'));
    }
    // Bett (links): Kopfteil, Rahmen, Matratze, Kissen.
    g.rect(7, 36, 4, 24, _ink);
    g.rect(8, 37, 2, 22, hex('#8a5a32'));
    g.rect(9, 51, 58, 12, _ink);
    g.rect(10, 52, 56, 10, hex('#a0703f'));
    g.rect(10, 45, 56, 7, _ink);
    g.rect(11, 46, 54, 5, hex('#fff3d6'));
    g.rect(11, 45, 12, 4, hex('#fdf8ef'));
    // Kind (Kopf schaut über die Decke).
    g.image(kidSprite(figur, haarfarbe).image, 16, 30);
    // Decke über dem Körper.
    g.rect(27, 43, 38, 10, hex('#e0605a'));
    g.rect(27, 43, 38, 1, hex('#ff8f8a'));
    g.rect(31, 46, 6, 4, hex('#ffd25e'));
    // Begleiter am Bett.
    g.image(buddySprite(begleiter).image, 68, 39);
  }

  @override
  bool shouldRepaint(_CardPainter old) => true;
}
