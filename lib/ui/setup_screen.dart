import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/profile/buehne.dart' show KinderKnopf, KnopfStil;
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:dreamfall/ui/weiter_knopf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

final _dark = hex('#4a2f1b');
final _soft = hex('#8a5a32');
final _gold = hex('#ffd25e');

/// Breite der Mockup-Bühne in Pixeln (v7: 128 × 266).
const _stageW = 128.0;
const _stageH = 266.0;

/// Auswahl vor dem ersten Level: Figur → Begleiter → Intro → Monsterchen taufen.
class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    required this.onDone,
    this.initial = const PlayerSetup(),
    this.introUeberspringbar = false,
  });

  final ValueChanged<PlayerSetup> onDone;
  final PlayerSetup initial;

  /// Ab dem 2. Profil lässt sich das Intro abkürzen (ux-spec 3.5).
  final bool introUeberspringbar;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen>
    with SingleTickerProviderStateMixin {
  late PlayerSetup _setup = widget.initial;
  SetupStep _step = SetupStep.figur;
  int _introPanel = 0;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  late final _nameCtrl = TextEditingController(text: widget.initial.name);
  late final _albCtrl = TextEditingController(
    text: widget.initial.albtraumName,
  );
  final _nameFocus = FocusNode();
  final _albFocus = FocusNode();

  /// Auto-Abspielen 500 ms nach jedem Schritt-/Bildwechsel (ux-spec 6.2).
  Timer? _autoTimer;

  /// `taufe_fertig` spielt über der Blende ins erste Level weiter und darf
  /// beim Verlassen des Screens nicht abgebrochen werden.
  bool _fertigGesagt = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    // ux-spec 2.7 / R2b-09: ohne Animationen steht der Himmel still.
    if (!animationenAus) _ticker.start();
    Sfx.music(Music.menu);
    _autoSprechen();
  }

  /// Haupttext des aktuellen Schritts (ux-spec 6.2, Tabelle „Haupttext je
  /// Screen“): Figur, Begleiter, Intro Bild 1–3, Monsterchen taufen.
  void _sageHaupttext() {
    switch (_step) {
      case SetupStep.figur:
        Sprache.sage(VoiceLine.setupFigurTitel);
      case SetupStep.begleiter:
        Sprache.sage(VoiceLine.setupBegleiterTitel);
      case SetupStep.intro:
        switch (_introPanel) {
          case 0:
            Sprache.sageIntro1(_setup.begleiter);
          case 1:
            Sprache.sage(VoiceLine.intro2);
          default:
            Sprache.sage(VoiceLine.intro3);
        }
      case SetupStep.albtraum:
        Sprache.sage(VoiceLine.taufeTitel);
    }
  }

  void _autoSprechen() {
    _autoTimer?.cancel();
    _autoTimer = Timer(Sprache.autoVerzoegerung, () {
      if (mounted) _sageHaupttext();
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    if (!_fertigGesagt) Sprache.stopp();
    _ticker.dispose();
    _time.dispose();
    _nameCtrl.dispose();
    _albCtrl.dispose();
    _nameFocus.dispose();
    _albFocus.dispose();
    super.dispose();
  }

  void _update(PlayerSetup s) {
    Sfx.play(Sound.tap);
    setState(() => _setup = s);
  }

  void _next() {
    if (!canContinue(_step, _setup)) {
      Sfx.play(Sound.wrong);
      // Spec 6.5.2: „Weiter“ mit leerem Namen; Eingabefehler sagt die
      // eigene Zeile, nie `fehler_*`.
      Sprache.sage(
        _step == SetupStep.figur
            ? VoiceLine.setupFigurFehlt
            : VoiceLine.taufeFehlt,
      );
      return;
    }
    Sfx.play(_step.next == null ? Sound.start : Sound.tap);
    FocusScope.of(context).unfocus();
    if (_step == SetupStep.intro && _introPanel < 2) {
      setState(() => _introPanel++);
      _autoSprechen();
      return;
    }
    final next = _step.next;
    if (next == null) {
      // „Los geht's“ mit gültigem Namen: die Zeile läuft über der Blende ins
      // erste Level weiter.
      _autoTimer?.cancel();
      _fertigGesagt = true;
      Sprache.sage(VoiceLine.taufeFertig);
      widget.onDone(
        _setup.copyWith(
          name: PlayerSetup.cleanName(_setup.name).trim(),
          albtraumName: PlayerSetup.cleanName(_setup.albtraumName).trim(),
        ),
      );
      return;
    }
    setState(() {
      if (_step == SetupStep.figur) {
        _setup = _setup.copyWith(name: PlayerSetup.cleanName(_setup.name));
        _nameCtrl.text = _setup.name;
      }
      _step = next;
      _introPanel = 0;
    });
    _autoSprechen();
  }

  void _introUeberspringen() {
    Sfx.play(Sound.tap);
    setState(() {
      _step = SetupStep.albtraum;
      _introPanel = 0;
    });
    _autoSprechen();
  }

  void _back() {
    Sfx.play(Sound.tap);
    FocusScope.of(context).unfocus();
    if (_step == SetupStep.intro && _introPanel > 0) {
      setState(() => _introPanel--);
      _autoSprechen();
      return;
    }
    final prev = _step.previous;
    if (prev == null) return;
    setState(() {
      _step = prev;
      _introPanel = prev == SetupStep.intro ? 2 : 0;
    });
    _autoSprechen();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final dpr = mq.devicePixelRatio;
    return LayoutBuilder(
      builder: (context, box) {
        // Breite UND Höhe der Mockup-Bühne müssen passen (Fold aufgeklappt).
        final devPx = max(
          1,
          min(
            (box.maxWidth * dpr / _stageW).floor(),
            (box.maxHeight * dpr / _stageH).floor(),
          ),
        );
        final s = devPx / dpr;
        final w = box.maxWidth / s;
        final h = box.maxHeight / s;
        final x0 = ((w - _stageW) / 2).floorToDouble();
        final oy = max(0.0, ((h - _stageH) / 2).floorToDouble());
        final buttonsY = max(_stageH - 44, h - 44).floorToDouble();

        // Tastatur: Bühne so weit hochschieben, dass das Namensfeld frei ist.
        final inset = mq.viewInsets.bottom;
        final fieldBottom = switch (_step) {
          SetupStep.figur => oy + 186,
          SetupStep.albtraum => oy + 164,
          _ => 0.0,
        };
        final shift = inset > 0
            ? max(0.0, (fieldBottom + 6) * s - (box.maxHeight - inset))
            : 0.0;

        final layout = _Layout(s: s, x0: x0, oy: oy, w: w, h: h, by: buttonsY);
        return Transform.translate(
          offset: Offset(0, -shift),
          child: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<double>(
                  valueListenable: _time,
                  builder: (context, t, _) => CustomPaint(
                    painter: _SetupPainter(
                      step: _step,
                      setup: _setup,
                      intro: _introPanel,
                      t: t,
                      l: layout,
                    ),
                  ),
                ),
              ),
              ..._content(layout),
              ..._buttons(layout),
              _vorlesen(layout),
            ],
          ),
        );
      },
    );
  }

  // --------------------------------------------------------------- Inhalte

  List<Widget> _content(_Layout l) => switch (_step) {
    SetupStep.figur => _figur(l),
    SetupStep.begleiter => _begleiter(l),
    SetupStep.intro => _intro(l),
    SetupStep.albtraum => _albtraum(l),
  };

  List<Widget> _figur(_Layout l) => [
    l.text(14, 30, 100, 12, 'Wer bist du?', align: Alignment.center),
    l.tap(4, 52, 58, 82, () => _update(_setup.copyWith(figur: Figur.junge))),
    l.tap(
      66,
      52,
      58,
      82,
      () => _update(_setup.copyWith(figur: Figur.maedchen)),
    ),
    l.text(
      4,
      125,
      58,
      9,
      'Junge',
      align: Alignment.center,
      color: _setup.figur == Figur.junge ? _gold : null,
    ),
    l.text(
      66,
      125,
      58,
      9,
      'Mädchen',
      align: Alignment.center,
      color: _setup.figur == Figur.maedchen ? _gold : null,
    ),
    for (var i = 0; i < Haarfarbe.values.length; i++)
      // R1-10: Trefferfläche 24 × 24 statt 18 × 12 (48 dp bei dpr 2, die
      // Farbfläche selbst bleibt 16 × 10 und wird im Painter gezeichnet).
      l.tap(
        _hairX(i),
        133,
        24,
        24,
        () => _update(_setup.copyWith(haarfarbe: Haarfarbe.values[i])),
      ),
    l.text(14, 158, 100, 9, 'Dein Name', align: Alignment.center),
    l.field(
      16,
      171,
      96,
      15,
      _nameCtrl,
      _nameFocus,
      (v) => _update(_setup.copyWith(name: v)),
    ),
  ];

  static double _hairX(int i) => 19 + i * 24.0;

  List<Widget> _begleiter(_Layout l) => [
    l.text(6, 30, 116, 12, 'Wer kommt mit?', align: Alignment.center),
    for (var i = 0; i < 3; i++) ...[
      l.tap(6, 52 + i * 50.0, 116, 44, () {
        _update(_setup.copyWith(begleiter: Begleiter.values[i]));
        _sageBegleiter(Begleiter.values[i]);
      }),
      l.text(52, 52 + i * 50.0 + 10, 64, 10, _buddyNames[i].$1, dark: true),
      l.text(
        52,
        52 + i * 50.0 + 24,
        64,
        9,
        _buddyNames[i].$2,
        color: _soft,
        size: 0.9,
      ),
    ],
  ];

  /// Tippen auf einen Begleiter (Spec 6.5.2): Satz plus Effekt.
  void _sageBegleiter(Begleiter b) {
    switch (b) {
      case Begleiter.schnuffi:
        Figuren.sounds.begleiterAntippen(b);
        Sprache.sage(VoiceLine.setupBegleiterSchnuffi);
      case Begleiter.baeri:
        Figuren.sounds.begleiterAntippen(b);
        Sprache.sage(VoiceLine.setupBegleiterBaeri);
      case Begleiter.robi:
        Figuren.sounds.begleiterAntippen(b);
        Sprache.sage(VoiceLine.setupBegleiterRobi);
    }
  }

  static const _buddyNames = [
    ('Schnuffi', 'Hund'),
    ('Bäri', 'Teddy'),
    ('Robi', 'Roboter'),
  ];

  /// Überspringen (Z): rechte Kante bei 124, 4 px Rand zur 128er-Spalte.
  static const introUeberspringenBreite = 84.0;
  static const introUeberspringenX = 128.0 - 4 - introUeberspringenBreite;

  List<Widget> _intro(_Layout l) {
    final name = _setup.name.isEmpty ? 'du' : _setup.name;
    final buddy = _setup.begleiterName;
    final texts = [
      'Gute Nacht, $name!\n$buddy kuschelt sich\nganz nah an dich.',
      'Du schläfst ein und\nfällst ganz sanft\nin einen Traum ...',
      'Da! Aus dem Nebel\nschauen zwei Kulleraugen.\nWer ist das?',
    ];
    return [
      l.text(14, 30, 100, 12, 'Traumreise', align: Alignment.center),
      l.tap(0, 0, l.w - 2 * l.x0, l.by - 4, _next),
      // 8.4 (#8): „Überspringen“ ist ein Zweitknopf (Z) mit Holz-Hintergrund,
      // oben rechts, Schrift Stufe 1,0, Höhe ≥ 48 dp.
      if (widget.introUeberspringbar)
        l._at(
          introUeberspringenX,
          4,
          introUeberspringenBreite,
          zweitHoehe(l.s),
          KinderKnopf(
            key: const ValueKey('intro-ueberspringen'),
            s: l.s,
            label: 'Überspringen',
            semantik: 'Überspringen',
            w: introUeberspringenBreite,
            h: zweitHoehe(l.s),
            stil: KnopfStil.holz,
            onTap: _introUeberspringen,
          ),
        ),
      l.text(
        10,
        170,
        108,
        30,
        texts[_introPanel],
        dark: true,
        align: Alignment.center,
        size: 0.8,
        lines: 3,
      ),
    ];
  }

  List<Widget> _albtraum(_Layout l) => [
    // 8.3.4: Box auf 112 px verbreitert, Stufe 1,0.
    l.text(8, 30, 112, 12, 'Dein Monsterchen', align: Alignment.center),
    l.text(14, 133, 100, 9, 'Wie heißt es?', align: Alignment.center),
    l.field(
      16,
      147,
      96,
      15,
      _albCtrl,
      _albFocus,
      (v) => _update(_setup.copyWith(albtraumName: v)),
    ),
    for (var i = 0; i < 4; i++) ...[
      l.tap(_chipX(i), _chipY(i), 56, 15, () {
        final n = PlayerSetup.albtraumChips[i];
        _albCtrl.text = n;
        _update(_setup.copyWith(albtraumName: n));
        // Spec 6.5.12: Chip getippt → Namens-Baustein.
        Sprache.sage(Sprache.namensBaustein(n));
      }),
      l.text(
        _chipX(i) + 3,
        _chipY(i) + 3,
        50,
        9,
        PlayerSetup.albtraumChips[i],
        dark: true,
        align: Alignment.center,
      ),
    ],
  ];

  static double _chipX(int i) => i.isEven ? 6 : 66;
  static double _chipY(int i) => i < 2 ? 172 : 190;

  /// Lautsprecher oben links (die Schritt-Bilder füllen die Mitte, unten
  /// liegen Zurück und Weiter); liest den Haupttext des Schritts von vorn.
  Widget _vorlesen(_Layout l) {
    final vk = vorleseKnopfGroesse(l.s);
    return l._at(6, 6, vk, vk, VorleseKnopf(s: l.s, onTap: _sageHaupttext));
  }

  /// Unterer Knopf („Weiter“ / „Los geht's“): Hauptknopf (H, 8.4 #9/#10) als
  /// echtes Widget mit Hintergrund. Der Zurück-Knopf (26 × 26) bleibt gemalt.
  List<Widget> _buttons(_Layout l) {
    final hasBack = _step.previous != null || _introPanel > 0;
    final ok = canContinue(_step, _setup);
    final label = _step == SetupStep.albtraum ? "Los geht's" : 'Weiter';
    final wx = hasBack ? 38.0 : 6.0;
    final ww = hasBack ? 84.0 : 116.0;
    return [
      if (hasBack) l.tap(6, l.by - l.oy, 26, 26, _back),
      l._at(
        wx,
        l.by - l.oy,
        ww,
        26,
        KinderKnopf(
          key: const ValueKey('setup-weiter'),
          s: l.s,
          label: label,
          w: ww,
          h: 26,
          pfeil: true,
          gedimmt: !ok,
          onTap: _next,
        ),
      ),
    ];
  }
}

/// Umrechnung Bühne (Mockup-Pixel) → Bildschirm.
class _Layout {
  _Layout({
    required this.s,
    required this.x0,
    required this.oy,
    required this.w,
    required this.h,
    required this.by,
  });

  final double s;
  final double x0;
  final double oy;
  final double w;
  final double h;

  /// Oberkante der unteren Knopfreihe (Welt-Pixel, absolut).
  final double by;

  Positioned _at(double x, double y, double bw, double bh, Widget c) =>
      Positioned(
        left: (x0 + x) * s,
        top: (oy + y) * s,
        width: bw * s,
        height: bh * s,
        child: c,
      );

  Widget text(
    double x,
    double y,
    double bw,
    double bh,
    String t, {
    bool dark = false,
    Color? color,
    Alignment align = Alignment.centerLeft,
    double size = 1,
    int lines = 1,
  }) {
    final style = pixelText(
      s * size,
      color: color ?? (dark ? _dark : null),
    ).copyWith(height: lines > 1 ? 1.5 : 1);
    return _at(
      x,
      y,
      bw,
      bh,
      IgnorePointer(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: Text(
            t,
            style: style,
            maxLines: lines,
            textAlign: align == Alignment.center
                ? TextAlign.center
                : TextAlign.left,
          ),
        ),
      ),
    );
  }

  Widget tap(double x, double y, double bw, double bh, VoidCallback onTap) =>
      _at(
        x,
        y,
        bw,
        bh,
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap),
      );

  Widget field(
    double x,
    double y,
    double bw,
    double bh,
    TextEditingController ctrl,
    FocusNode focus,
    ValueChanged<String> onChanged,
  ) => _at(
    x,
    y,
    bw,
    bh,
    Center(
      child: TextField(
        controller: ctrl,
        focusNode: focus,
        onChanged: onChanged,
        textAlign: TextAlign.center,
        textCapitalization: TextCapitalization.words,
        autocorrect: false,
        enableSuggestions: false,
        cursorColor: _dark,
        style: pixelText(s, color: _dark),
        inputFormatters: [
          FilteringTextInputFormatter.allow(PlayerSetup.allowedChars),
          LengthLimitingTextInputFormatter(PlayerSetup.maxNameLength),
        ],
        decoration: const InputDecoration(
          border: InputBorder.none,
          isCollapsed: true,
          counterText: '',
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- Painter

class _SetupPainter extends CustomPainter {
  _SetupPainter({
    required this.step,
    required this.setup,
    required this.intro,
    required this.t,
    required this.l,
  });

  final SetupStep step;
  final PlayerSetup setup;
  final int intro;
  final double t;
  final _Layout l;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(l.s);
    final g = Px(canvas);
    skyScene(g, l.w, l.h);
    driftingClouds(g, l.w, t);
    twinkle(g, l.w, l.h, t);

    canvas.save();
    canvas.translate(l.x0, l.oy);
    switch (step) {
      case SetupStep.figur:
        _figur(g);
      case SetupStep.begleiter:
        _begleiter(g);
      case SetupStep.intro:
        _intro(g, canvas);
      case SetupStep.albtraum:
        _albtraum(g);
    }
    g.flush();
    canvas.restore();

    _bottomButtons(g);
    g.flush();
    canvas.restore();
  }

  void _figur(Px g) {
    ribbon(g, 14, 28, 100);
    final boy = setup.figur == Figur.junge;
    card(g, 4, 52, 58, 70, boy);
    card(g, 66, 52, 58, 70, !boy);
    g.rect(17, 94, 32, 6, hex('#e3cc9a'));
    g.rect(79, 94, 32, 6, hex('#e3cc9a'));
    final bob = (t * 2).floor() % 2;
    g.image(
      kidSprite(Figur.junge, setup.haarfarbe).image,
      17,
      62 - (boy ? bob * 2 : 0),
      scale: 2,
    );
    g.image(
      kidSprite(Figur.maedchen, setup.haarfarbe).image,
      79,
      62 - (!boy ? bob * 2 : 0),
      scale: 2,
    );
    final sx = boy ? 4.0 : 66.0;
    brackets(g, sx, 52, 58, 70, t);
    final k = (t * 3).floor() % 4;
    sparkle(g, sx + [8, 50, 50, 8][k], 52 + [8, 8, 62, 62][k], true);

    // Haarfarben (F2)
    for (var i = 0; i < Haarfarbe.values.length; i++) {
      final x = _SetupScreenState._hairX(i);
      g.rect(x, 139, 18, 12, inkC);
      g.rect(x + 1, 140, 16, 10, hex(Haarfarbe.values[i].hex));
      g.rect(x + 1, 140, 16, 1, hex('#ffffff').withValues(alpha: 0.5));
      if (Haarfarbe.values[i] == setup.haarfarbe) {
        brackets(g, x, 139, 18, 12, t);
      }
    }

    textField(g, 14, 167, 100, 19);
    stepDots(g, 1, 3, _stageW, 196);
  }

  void _begleiter(Px g) {
    ribbon(g, 6, 28, 116);
    for (var i = 0; i < 3; i++) {
      final y = 52 + i * 50.0;
      final selected = setup.begleiter == Begleiter.values[i];
      card(g, 6, y, 116, 44, selected);
      g.rect(11, y + 36, 34, 4, hex('#e3cc9a'));
      final bob = i == 1 ? (t * 2).floor() % 2 : 0;
      final sprite = buddySprite(Begleiter.values[i]);
      g.image(sprite.image, 12, y + 4 - bob, scale: 2);
      if (i == 0) {
        final wag = (t * 6).floor() % 2;
        g.rect(42, y + 28 - wag * 4, 2, 4, hex('#d9a066'));
        g.rect(41, y + 28 - wag * 4, 1, 4, hex(out));
        g.rect(44, y + 28 - wag * 4, 1, 4, hex(out));
      } else if (i == 1) {
        for (var k = 0; k < 3; k++) {
          final ph = (t * 0.7 + k * 0.33) % 1;
          glyph(
            g,
            heart,
            96 + k * 7,
            y + 30 - (ph * 22).roundToDouble(),
            ph < 0.8 ? '#ff8fb0' : '#ffc4d6',
          );
        }
      } else {
        // Robi blinkt
        final on = (t * 3).floor().isOdd;
        g.rect(
          12 + 6 * 2,
          y + 4 + 11 * 2,
          2,
          2,
          hex(on ? '#ffd25e' : '#e8504a'),
        );
        if (sin(t * 4) > 0.9) {
          g.rect(12 + 5 * 2, y + 4 + 6 * 2, 2, 2, hex('#24384a'));
          g.rect(12 + 10 * 2, y + 4 + 6 * 2, 2, 2, hex('#24384a'));
        }
      }
      if (selected) brackets(g, 6, y, 116, 44, t);
    }
    stepDots(g, 2, 3, _stageW, 206);
  }

  void _intro(Px g, Canvas canvas) {
    ribbon(g, 14, 28, 100);
    card(g, 4, 50, 120, 112, false);
    // Bildausschnitt in der Karte
    g.flush();
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(8, 54, 112, 104));
    switch (intro) {
      case 0:
        _bedroom(g);
      case 1:
        _falling(g);
      default:
        _peek(g);
    }
    g.flush();
    canvas.restore();
    card(g, 4, 166, 120, 38, false);
    stepDots(g, intro + 1, 3, _stageW, 210);
  }

  PixelSprite get _kid => kidSprite(setup.figur, setup.haarfarbe);
  PixelSprite get _buddy => buddySprite(setup.begleiter);

  void _bedroom(Px g) {
    g.rect(8, 54, 112, 104, hex('#2a3550'));
    // Fenster mit Mond
    g.rect(20, 62, 30, 26, hex('#5b3b20'));
    g.rect(22, 64, 26, 22, hex('#1a2d45'));
    g.rect(34, 64, 2, 22, hex('#5b3b20'));
    g.rect(22, 74, 26, 2, hex('#5b3b20'));
    g.rect(40, 66, 4, 4, hex('#ffe07a'));
    g.rect(39, 67, 1, 2, hex('#ffe07a'));
    for (var i = 0; i < 4; i++) {
      if (sin(t * 2 + i * 2) > 0.3) {
        g.px(24 + hash2(i, 1) % 9, 66 + hash2(i, 2) % 6, hex('#fff6c2'));
      }
    }
    // Boden
    g.rect(8, 132, 112, 26, hex('#a0703f'));
    for (var x = 8; x < 120; x += 16) {
      g.rect(x, 132, 1, 26, hex('#74492a'));
    }
    g.rect(8, 132, 112, 1, hex('#c99257'));
    // Bett
    g.rect(56, 104, 58, 34, hex('#5b3b20'));
    g.rect(56, 100, 6, 40, hex('#7e4a26'));
    g.rect(108, 108, 6, 32, hex('#7e4a26'));
    g.rect(62, 104, 46, 10, hex('#fdf8ef'));
    // Kopf auf dem Kissen: obere Hälfte des Kind-Sprites
    g.flush();
    g.canvas.save();
    g.canvas.clipRect(const Rect.fromLTWH(60, 90, 30, 15));
    g.image(_kid.image, 67, 96);
    g.flush();
    g.canvas.restore();
    // Decke
    g.rect(62, 112, 46, 22, hex('#6aa6f0'));
    g.rect(62, 112, 46, 2, hex('#a8d0ff'));
    for (var x = 66; x < 106; x += 8) {
      g.rect(x, 118, 3, 3, hex('#fdf8ef'));
      g.rect(x + 4, 126, 3, 3, hex('#ffd25e'));
    }
    // Begleiter am Fußende
    g.image(_buddy.image, 92, 98 + ((t * 2).floor() % 2));
    final ph = (t * 0.6) % 1;
    drawZ(g, 76 + (ph * 4).round(), 92 - (ph * 14).round(), ph > 0.5);
  }

  void _falling(Px g) {
    g.rect(8, 54, 112, 104, hex('#22405c'));
    for (var i = 0; i < 18; i++) {
      final y = (54 + (hash2(i, 9) % 104) - t * 18) % 104 + 54;
      g.px(
        10 + hash2(i, 8) % 108,
        y,
        i % 3 == 0 ? hex('#fff6c2') : hex('#9fb7d4'),
      );
    }
    for (var i = 0; i < 3; i++) {
      final y = (60.0 + i * 40 - t * 12) % 120 + 50;
      g.image(
        cloudSprite.image,
        12 + i * 36 + sin(t + i) * 4,
        y.roundToDouble(),
      );
    }
    final sway = sin(t * 0.9) * 6;
    g.image(_kid.image, 40 + sway, 84 + sin(t * 1.3) * 3, scale: 2);
    g.image(_buddy.image, 82 - sway * 0.6, 100 + cos(t * 1.1) * 3);
    for (var k = 0; k < 4; k++) {
      final a = t * 1.5 + k * 1.57;
      sparkle(
        g,
        (56 + sway + cos(a) * 26).round(),
        (100 + sin(a) * 22).round(),
        ((t * 3).floor() + k).isEven,
      );
    }
  }

  void _peek(Px g) {
    // Wolkenwiese
    g.rect(8, 54, 112, 104, hex('#22405c'));
    for (var y = 120; y < 158; y += 8) {
      for (var x = 8; x < 120; x += 8) {
        g.rect(
          x,
          y,
          8,
          8,
          ((x + y) >> 3).isOdd ? hex('#82c68b') : hex('#89cb91'),
        );
      }
    }
    g.rect(8, 118, 112, 3, hex('#6aa977'));
    // Grummel steigt langsam hoch, nur die Augen und der Kopf
    final rise = min(1.0, t % 6 / 2.5);
    final gy = (146 - rise * 18).round();
    // Nur der Teil über der Pfütze ist sichtbar.
    g.flush();
    g.canvas.save();
    g.canvas.clipRect(const Rect.fromLTWH(8, 54, 112, 80));
    drawGrummel(g, 84, gy, 14, GrummelStufe.schatten, t);
    g.flush();
    g.canvas.restore();
    fogPuddle(g, 84, 130, 24);
    g.image(_kid.image, 18, 96, scale: 2);
    g.image(_buddy.image, 50, 110 + ((t * 3).floor() % 2));
    if ((t * 1.2).floor().isOdd) glyph(g, question, 58, 80, '#fff6c2');
  }

  void _albtraum(Px g) {
    ribbon(g, 8, 28, 112);
    fogPuddle(g, 64, 108, 24, phase: nebelTuerkis);
    drawGrummel(
      g,
      64,
      92 + ((t * 1.5).floor() % 2),
      18,
      GrummelStufe.schatten,
      t,
    );
    g.image(_kid.image, 2, 92, scale: 2);
    g.image(_buddy.image, 94, 96 - ((t * 2).floor() % 2).toDouble(), scale: 2);
    if ((t * 1.2).floor().isOdd) {
      glyph(
        g,
        question,
        40,
        64 - ((t * 0.6) % 1 * 3).roundToDouble(),
        '#fff6c2',
      );
    }
    textField(g, 14, 145, 100, 19);
    for (var i = 0; i < 4; i++) {
      final x = _SetupScreenState._chipX(i), y = _SetupScreenState._chipY(i);
      final sel = setup.albtraumName == PlayerSetup.albtraumChips[i];
      pixelButton(g, x, y, 56, 15, pressed: sel, fill: sel ? '#ffe08a' : null);
      if (sel) brackets(g, x, y, 56, 15, t);
    }
    stepDots(g, 3, 3, _stageW, 210);
  }

  void _bottomButtons(Px g) {
    final hasBack = step.previous != null || intro > 0;
    final by = l.by;
    final x0 = l.x0;
    if (hasBack) {
      pixelButton(g, x0 + 6, by, 26, 26);
      glyph(g, arrowLeft, x0 + 17, by + 9, '#4a2f1b');
    }
  }

  @override
  bool shouldRepaint(_SetupPainter old) => true;
}
