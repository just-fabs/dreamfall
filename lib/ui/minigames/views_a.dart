// Rechenquiz, Was kommt?, Lichter aus, Spieluhr.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/lichter_aus.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/was_kommt.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/widgets.dart';

// ------------------------------------------------------------- Rechenquiz

class RechenView extends MinigameView {
  const RechenView({
    super.key,
    required super.puzzle,
    required super.scale,
    required super.onSolved,
    required super.onFailed,
    super.topInset,
    super.bottomInset,
    super.buddy,
    super.onPause,
    super.hilfen,
    super.hilfenMax,
    super.onHilfeGenutzt,
  });

  @override
  State<RechenView> createState() => _RechenState();
}

class _RechenState extends MinigameViewState<RechenPuzzle, RechenView> {
  static const _btn = [
    (17.0, 116.0),
    (67.0, 116.0),
    (17.0, 146.0),
    (67.0, 146.0),
  ];

  @override
  void paintGame(Px g, double t) {
    final task = p.current;
    if (task.pictures && !p.solved) {
      _row(g, task.a, 0, 78, crossFrom: task.plus ? null : task.a - task.b);
      if (task.plus) _row(g, task.b, 1, 90);
    }
    for (var i = 0; i < 4; i++) {
      final v = task.options[i];
      final (x, y) = _btn[i];
      stateButton(
        g,
        x,
        y,
        44,
        24,
        bad: p.wrong.contains(v),
        flash: isFlashing(v),
      );
    }
  }

  void _row(Px g, int n, int sym, double y, {int? crossFrom}) {
    final step = n > 9 ? 10.0 : 11.0;
    final x0 = (64 - n * step / 2).roundToDouble();
    for (var i = 0; i < n; i++) {
      g.image(symbolSprites[sym].image, x0 + i * step, y);
      if (crossFrom != null && i >= crossFrom) {
        glyph(g, crossGlyph, x0 + i * step + 2, y + 2, '#c9463f');
      }
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final task = p.current;
    return [
      st.line(58, p.solved ? '' : task.text, size: 2),
      st.line(104, 'Aufgabe ${min(p.index + 1, 3)}/3'),
      for (var i = 0; i < 4; i++) ...[
        st.tap(ValueKey('rechnen-$i'), _btn[i].$1, _btn[i].$2, 44, 24, () {
          final v = task.options[i];
          final ok = p.answer(v);
          changed(wrongKey: ok ? null : v, sound: Sound.correct);
        }),
        st.text(
          _btn[i].$1 + 4,
          _btn[i].$2 + 4,
          36,
          16,
          '${task.options[i]}',
          size: 2,
          color: p.wrong.contains(task.options[i]) ? dimText : null,
        ),
      ],
      st.line(180, 'Tippe die Lösung'),
    ];
  }
}

// ------------------------------------------------------------- Was kommt?

class MusterView extends MinigameView {
  const MusterView({
    super.key,
    required super.puzzle,
    required super.scale,
    required super.onSolved,
    required super.onFailed,
    super.topInset,
    super.bottomInset,
    super.buddy,
    super.onPause,
    super.hilfen,
    super.hilfenMax,
    super.onHilfeGenutzt,
  });

  @override
  State<MusterView> createState() => _MusterState();
}

final _starDim = starSprite.recolor({'o': '#9b8462', 'y': '#d8c39a'});

class _MusterState extends MinigameViewState<MusterPuzzle, MusterView> {
  /// Platz des Symbols [i] der Reihe: eine Zeile bis 7 Bilder, sonst zwei
  /// Zeilen. Liefert (x, y, Kantenlänge).
  (double, double, double) _slot(int i) {
    final n = p.current.sequence.length;
    if (n <= 7) {
      final step = min(17.0, (104 / n).floorToDouble());
      final x0 = (64 - (n * step - 2) / 2).roundToDouble();
      return (x0 + i * step, 66, step - 2);
    }
    final spalten = (n / 2).ceil();
    const step = 17.0;
    final x0 = (64 - (spalten * step - 2) / 2).roundToDouble();
    return (x0 + (i % spalten) * step, 60.0 + (i ~/ spalten) * 19, step - 2);
  }

  bool get _zweiZeilen => p.current.sequence.length > 7;

  double get _optY => _zweiZeilen ? 112 : 104;

  (double, double) _opt(int k) {
    final n = p.current.options.length;
    final size = _optGroesse(n);
    final step = max((104 - size) / (n - 1), size + 2);
    final breit = (n - 1) * step + size;
    // Breiter als 104 px (B20: 48 dp): mittig, das Pergament wächst mit.
    final x0 = breit <= 104 ? 12.0 : (64 - breit / 2).floorToDouble();
    return (x0 + k * step, size);
  }

  double _optGroesse(int n) => n <= 3
      ? 28.0
      : (n == 4 ? 24.0 : max(19.0, mindestTreffer(widget.scale)));

  @override
  int get breiteExtra {
    final n = p.current.options.length;
    final size = _optGroesse(n);
    final breit = (n - 1) * max((104 - size) / (n - 1), size + 2) + size;
    return max(0, ((breit - 112) / 2).ceil());
  }

  /// Lücke k der Aufgabe, wenn [i] eine Lücke ist, sonst -1.
  int _gapIndex(int i) => p.current.gaps.indexOf(i);

  @override
  void paintGame(Px g, double t) {
    final task = p.current;
    for (var i = 0; i < task.sequence.length; i++) {
      final (x, y, size) = _slot(i);
      final k = _gapIndex(i);
      final offen = k >= 0 && k >= p.filled;
      g.rect(x, y, size, size, hex('#5b3b20'));
      g.rect(x + 1, y + 1, size - 2, size - 2, offen ? beigeDC : beigeC);
      if (!offen && !p.solved) {
        final off = ((size - 10) / 2).floorToDouble();
        g.image(symbolSprites[task.sequence[i]].image, x + off, y + off);
      }
    }
    if (!p.solved) {
      final (x, y, size) = _slot(p.nextGap);
      redBrackets(g, x, y, size, size, t);
    }
    for (var k = 0; k < task.options.length; k++) {
      final (x, size) = _opt(k);
      final v = task.options[k];
      stateButton(
        g,
        x,
        _optY,
        size,
        size,
        bad: p.wrong.contains(v),
        flash: isFlashing(v),
      );
      g.image(
        symbolSprites[v].image,
        x + (size - 10) / 2,
        _optY + (size - 10) / 2,
      );
    }
    for (var i = 0; i < 3; i++) {
      g.image((i < p.index ? starSprite : _starDim).image, 50 + i * 10.0, 144);
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final task = p.current;
    return [
      for (var k = 0; k < task.gaps.length; k++)
        if (k >= p.filled)
          st.text(
            _slot(task.gaps[k]).$1,
            _slot(task.gaps[k]).$2 + 1,
            _slot(task.gaps[k]).$3,
            _slot(task.gaps[k]).$3 - 2,
            '?',
          ),
      st.line(
        _zweiZeilen ? 100 : 88,
        task.gaps.length > 1 ? 'Was fehlt? (2)' : 'Was fehlt?',
      ),
      for (var k = 0; k < task.options.length; k++)
        st.tap(
          ValueKey('muster-$k'),
          _opt(k).$1,
          _optY,
          _opt(k).$2,
          _opt(k).$2,
          () {
            final v = task.options[k];
            final ok = p.answer(v);
            changed(wrongKey: ok ? null : v, sound: Sound.correct);
          },
        ),
      st.line(156, 'Aufgabe ${min(p.index + 1, 3)}/3'),
      st.line(172, 'Tippe das'),
      st.line(182, 'Bild an'),
    ];
  }
}

// ------------------------------------------------------------ Lichter aus

class LichterView extends MinigameView {
  const LichterView({
    super.key,
    required super.puzzle,
    required super.scale,
    required super.onSolved,
    required super.onFailed,
    super.topInset,
    super.bottomInset,
    super.buddy,
    super.onPause,
    super.hilfen,
    super.hilfenMax,
    super.onHilfeGenutzt,
  });

  @override
  State<LichterView> createState() => _LichterState();
}

class _LichterState extends MinigameViewState<LichterPuzzle, LichterView> {
  (double, double, double) get _geo {
    final (cell0, step0) = switch (p.n) {
      3 => (26.0, 29.0),
      4 => (20.0, 23.0),
      _ => (16.0, 18.0),
    };
    // B20: Feld mindestens 48 dp, Lücke zum Nachbarn bleibt.
    final cell = max(cell0, mindestTreffer(widget.scale));
    final step = cell + (step0 - cell0);
    final width = p.n * step - (step - cell);
    return ((64 - width / 2).roundToDouble(), cell, step);
  }

  @override
  int get breiteExtra {
    final (_, cell, step) = _geo;
    return max(0, ((p.n * step - (step - cell) + 6 - 112) / 2).ceil());
  }

  /// Unterkante der „Züge“-Zeile (98 + n · Schritt) über y 208 → höher.
  /// Reicht die Höhe nicht (kurzes Handy), entfallen die zwei Hinweiszeilen
  /// und „Züge“ rückt unter das Feld.
  @override
  int get hoeheExtra => max(0, (_unten - 208).ceil());

  bool get _mitHinweis => 98 + p.n * _geo.$3 - 208 <= maxHoeheExtra;

  double get _unten => _mitHinweis ? 98 + p.n * _geo.$3 : 74 + p.n * _geo.$3;

  @override
  void paintGame(Px g, double t) {
    final (x0, cell, step) = _geo;
    const y0 = 60.0;
    final width = p.n * step - (step - cell);
    g.rect(x0 - 3, y0 - 3, width + 6, width + 6, inkC);
    for (var r = 0; r < p.n; r++) {
      for (var c = 0; c < p.n; c++) {
        final i = r * p.n + c;
        final on = p.awake[i];
        final x = x0 + c * step, y = y0 + r * step;
        g.rect(x, y, cell, cell, on ? hex('#3f4f78') : hex('#22324a'));
        g.rect(x, y, cell, 1, on ? hex('#5a6b98') : hex('#2e4060'));
        final off = ((cell - 12) / 2).floorToDouble();
        g.image((on ? starAwake : starAsleep).image, x + off, y + off);
        if (on) {
          final k = (t * 3 + r + c).floor() % 4;
          sparkle(
            g,
            x + [2, cell - 3, cell - 3, 2][k],
            y + [2, 2, cell - 3, cell - 3][k],
            ((t * 4).floor() + c).isOdd,
          );
        } else if ((r + c) % 3 == 0) {
          final ph = (t * 0.5 + r * 0.3 + c * 0.2) % 1;
          glyph(
            g,
            ['##', '.#', '##'],
            x + cell - 5,
            y + 3 - (ph * 3).roundToDouble(),
            '#8fb3d9',
          );
        }
      }
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final (x0, cell, step) = _geo;
    final textY = 60 + p.n * step + 4;
    return [
      for (var i = 0; i < p.n * p.n; i++)
        st.tap(
          ValueKey('licht-$i'),
          x0 + (i % p.n) * step,
          60 + (i ~/ p.n) * step,
          cell,
          cell,
          () {
            p.press(i);
            changed(sound: Sound.pling);
          },
        ),
      if (_mitHinweis) ...[
        st.line(textY, 'Bring alle Sterne'),
        st.line(textY + 10, 'zum Schlafen!'),
        st.line(textY + 24, 'Züge: ${p.moves}'),
      ] else
        st.line(textY, 'Züge: ${p.moves}'),
    ];
  }
}

// --------------------------------------------------------------- Spieluhr

class SpieluhrView extends MinigameView {
  const SpieluhrView({
    super.key,
    required super.puzzle,
    required super.scale,
    required super.onSolved,
    required super.onFailed,
    super.topInset,
    super.bottomInset,
    super.buddy,
    super.onPause,
    super.hilfen,
    super.hilfenMax,
    super.onHilfeGenutzt,
  });

  @override
  State<SpieluhrView> createState() => _SpieluhrState();
}

const _simonColors = [
  ('#d9a93a', '#ffe07a', '#b8892a'),
  ('#d9607e', '#ff9fbe', '#b84a66'),
  ('#4b8fcf', '#9fd0ff', '#3a75ad'),
  ('#5fa872', '#a8e0a6', '#4a8a5c'),
  ('#e0803a', '#ffb878', '#b8602a'),
];
const _simonPos = [(22.0, 70.0), (66.0, 70.0), (22.0, 116.0), (66.0, 116.0)];

/// Tasten bei 5 Tasten (ab R5): 3 oben, 2 unten, je 28 × 28.
const _simonPos5 = [
  (20.0, 72.0),
  (50.0, 72.0),
  (80.0, 72.0),
  (35.0, 104.0),
  (65.0, 104.0),
];

class _SpieluhrState extends MinigameViewState<SpieluhrPuzzle, SpieluhrView> {
  /// Vorspiel-Takt je Rang (UX-Spec (Vault) 8.7.2: 700 ms je Ton in R0 …
  /// 400 ms in R6): drei Viertel Ton, ein Viertel Pause.
  double get _schritt => p.vorspielMs / 1000;
  double get noteOn => _schritt * 0.75;
  double get noteGap => _schritt * 0.25;
  static const leadIn = 0.7;

  (double, double, double) _pad(int i) {
    if (p.pads == 5) return (_simonPos5[i].$1, _simonPos5[i].$2, 28.0);
    return (_simonPos[i].$1, _simonPos[i].$2, 40.0);
  }

  /// Startzeit der aktuellen Vorführung (null = Kind ist dran).
  /// Startet erst nach der Erklärung.
  double? _showStart;
  int? _lastLit;

  @override
  void onIntroDone() => _showStart = t + 0.4;
  int? _pressedPad;
  double _pressedAt = -1;

  bool get showing => _showStart != null;

  @override
  bool get helpBlocked => showing;

  @override
  void onTick(double t) {
    // Spieluhr-Ton, sobald beim Vorspielen eine Taste aufleuchtet.
    final lit = _showStart != null ? _litPad(t) : null;
    if (lit != null && lit != _lastLit) Sfx.play(Sfx.note(lit));
    _lastLit = lit;
    final start = _showStart;
    if (start == null) return;
    // Spec 6.5.5: „Hör gut zu ...“ beim Vorspielen, „Jetzt du!“ danach. Nach
    // dem letzten richtigen Ton gehört die Stimme dem Lob.
    if (!_hoerGesagt && t >= start && !finished) {
      _hoerGesagt = true;
      TonProtokoll.eintrag(
        'Vorspiel',
        'Start runde=${p.round} melodie=${p.melody.join(',')}',
      );
      Sprache.sage(VoiceLine.mgSpieluhrHoer);
    }
    final total = leadIn + p.melody.length * (noteOn + noteGap);
    if (t - start >= total) {
      setState(() => _showStart = null);
      TonProtokoll.eintrag('Vorspiel', 'Ende, Eingabe frei');
      if (_hoerGesagt && !finished) Sprache.sage(VoiceLine.mgSpieluhrDu);
      _hoerGesagt = false;
    }
  }

  bool _hoerGesagt = false;

  int? _litPad(double t) {
    final start = _showStart;
    if (start != null) {
      final rel = t - start - leadIn;
      if (rel < 0) return null;
      final k = (rel / (noteOn + noteGap)).floor();
      if (k >= p.melody.length) return null;
      final inNote = rel - k * (noteOn + noteGap) < noteOn;
      return inNote ? p.melody[k] : null;
    }
    if (_pressedPad != null && t - _pressedAt < 0.25) return _pressedPad;
    return null;
  }

  void _press(int pad) {
    if (showing || finished) {
      TonProtokoll.eintrag(
        'Tipp',
        'pad=$pad ignoriert (${finished ? 'Spiel zu Ende' : 'Vorspiel läuft'})',
      );
      return;
    }
    _pressedPad = pad;
    _pressedAt = t;
    TonProtokoll.eintrag(
      'Tipp',
      'pad=$pad erwartet=${p.sequence[p.inputPos]} runde=${p.round} '
          'pos=${p.inputPos}',
    );
    Sfx.play(Sfx.note(pad));
    final r = p.press(pad);
    TonProtokoll.eintrag(
      'Wertung',
      '${r.name} runde=${p.round} pos=${p.inputPos} fehler=${p.mistakes}',
    );
    if (r == SpieluhrResult.wrong || r == SpieluhrResult.roundComplete) {
      // Nach kurzer Pause die (nächste) Melodie vorspielen.
      _showStart = t + 0.4;
    }
    changed(wrongKey: r == SpieluhrResult.wrong ? pad : null);
  }

  void _octa(Px g, double x, double y, double s, String fill, String hi) {
    g.rect(x + 4, y, s - 8, s, inkC);
    g.rect(x, y + 4, s, s - 8, inkC);
    g.rect(x + 2, y + 2, s - 4, s - 4, inkC);
    final f = hex(fill), h = hex(hi);
    g.rect(x + 4, y + 1, s - 8, s - 2, f);
    g.rect(x + 1, y + 4, s - 2, s - 8, f);
    g.rect(x + 3, y + 3, s - 6, s - 6, f);
    g.rect(x + 4, y + 1, s - 8, 2, h);
    g.rect(x + 1, y + 4, 2, s - 12, h);
  }

  @override
  void paintGame(Px g, double t) {
    g.rect(18, 66, 92, 94, hex('#8a5a32'));
    g.rect(19, 67, 90, 92, hex('#a0703f'));
    g.rect(19, 67, 90, 1, hex('#c99257'));
    // Logik, keine Zier: immer die echte Zeit (R2b-09: `t` ist die Zierzeit).
    final lit = _litPad(time.value);
    for (var i = 0; i < p.pads; i++) {
      final (x, y, sz) = _pad(i);
      final on = lit == i;
      final (base, light, dark) = _simonColors[i];
      final wrong = isFlashing(i);
      if (on) {
        final glow = hex('#fff6c2');
        g.rect(x + 3, y - 2, sz - 6, sz + 4, glow);
        g.rect(x - 2, y + 3, sz + 4, sz - 6, glow);
        g.rect(x, y, sz, sz, glow);
      }
      _octa(
        g,
        x,
        y,
        sz,
        wrong ? '#e9c4c0' : (on ? light : base),
        on ? '#ffffff' : light,
      );
      if (!on && !wrong) {
        final d = hex(dark);
        for (var yy = y + 3; yy < y + sz - 3; yy++) {
          for (var xx = x + 3; xx < x + sz - 3; xx++) {
            if (((xx + yy).toInt() & 3) == 0) g.px(xx, yy, d);
          }
        }
      }
      g.image(symbolSprites[i].image, x + (sz - 10) / 2, y + (sz - 10) / 2);
      if (on) {
        sparkle(g, x + 7, y + 8, true);
        final ph = (t * 1.6) % 1;
        glyph(
          g,
          noteGlyph,
          x + sz - 10,
          y - 2 - (ph * 6).roundToDouble(),
          '#4a2f1b',
        );
      }
    }
    final n = p.rounds;
    final x0 = 64 - (n * 10 - 4) / 2;
    for (var i = 0; i < n; i++) {
      g.rect(x0 + i * 10, 166, 6, 6, i < p.round - 1 ? hex('#e0605a') : bevelC);
    }
  }

  @override
  List<Widget> controls(Stage st) => [
    st.line(56, showing ? 'Hör gut zu ...' : 'Jetzt du!'),
    for (var i = 0; i < p.pads; i++)
      // D18: Tasten werten beim Aufsetzen, nicht beim Abheben.
      st.tapAufsetzen(
        ValueKey('spieluhr-$i'),
        _pad(i).$1,
        _pad(i).$2,
        _pad(i).$3,
        _pad(i).$3,
        'pad=$i',
        () => _press(i),
        label: 'Ton ${i + 1} von ${p.pads}',
      ),
    // B8: 24 Zeichen passten nicht in die 104er-Zeile (75 % statt ≥ 80 %).
    st.line(180, 'Spiel sie nach!'),
  ];
}
