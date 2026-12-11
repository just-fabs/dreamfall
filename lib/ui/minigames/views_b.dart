// Wortraten, Code-Knacker, Traum-Sudoku, Logikrätsel.

import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/logik.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/minigames/wortraten.dart';
import 'package:dreamfall/pixel/minigame_neu.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/widgets.dart';

// --------------------------------------------------------------- Wortraten

class WortView extends MinigameView {
  const WortView({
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
  State<WortView> createState() => _WortState();
}

class _WortState extends MinigameViewState<WortPuzzle, WortView> {
  static const _rows = ['ABCDEFG', 'HIJKLMN', 'OPQRSTU', 'VWXYZ'];

  /// Kante einer Taste (Tippfläche) in Bühnen-px: 14, mindestens 48 dp
  /// (B20). Die Tasten stoßen aneinander; gezeichnet wird 1 px weniger.
  double get _taste => max(14.0, mindestTreffer(widget.scale));

  /// Oberkante der Tastatur (unter den Buchstabenstrichen bei y 98).
  static const _tastenY = 102.0;

  double get _tastenX0 => (64 - 7 * _taste / 2).floorToDouble();

  /// Unterkante der Tastatur; darunter stehen die zwei Textzeilen.
  double get _tastenEnde => _tastenY + _rows.length * _taste;

  /// Breiter als 112 px (kleines Handy: 7 × 24): das Pergament wächst mit.
  @override
  int get breiteExtra => max(0, ((7 * _taste - 112) / 2).ceil());

  /// Textzeilen enden bei Tastenende + 21; sonst über y 214 → höher.
  @override
  int get hoeheExtra => max(0, (_tastenEnde + 21 - 214).ceil());

  @override
  String get failText => 'Neues Wort!';

  bool get _picture => p.bildErlaubt && wortBild(p.entry.picture) != null;

  double get _candleX0 => _picture ? 34 : 25;
  double get _candleStep => _picture ? 13 : 14;

  /// Platz der Buchstaben: bis 6 Buchstaben 18 px Raster, bis 8 enger
  /// (UX-Spec (Vault) 8.7.2: Feld ≤ 8 × 12 px).
  (double, double) get _slots {
    final n = p.word.length;
    final step = min(18.0, (104 / n).floorToDouble());
    return ((64 - (n * step - 3) / 2).roundToDouble(), step);
  }

  double get _slotBreite => _slots.$2 - 3;

  @override
  void paintGame(Px g, double t) {
    final pic = wortBild(p.entry.picture);
    if (_picture && pic != null) {
      g.rect(12, 58, 20, 20, beigeC);
      g.image(pic.image, 14 + (16 - pic.width) / 2, 60 + (16 - pic.height) / 2);
    }
    for (var i = 0; i < p.candles; i++) {
      final x = _candleX0 + i * _candleStep;
      if (i < p.candlesLeft) {
        g.image(
          candleLit.image,
          x,
          58 - (((t * 4 + i).floor() % 3 == 0) ? 1 : 0),
        );
      } else {
        g.image(candleOut.image, x, 64);
        final ph = (t * 0.8 + i * 0.4) % 1;
        g.px(
          x + 3 + (sin(ph * 6)).round(),
          62 - (ph * 8).round(),
          hex('#b9b0a6'),
        );
      }
    }
    final (x0, step) = _slots;
    for (var i = 0; i < p.word.length; i++) {
      g.rect(x0 + i * step, 98, _slotBreite, 2, inkC);
    }
    for (var r = 0; r < _rows.length; r++) {
      for (var c = 0; c < _rows[r].length; c++) {
        final ch = _rows[r][c];
        stateButton(
          g,
          _tastenX0 + c * _taste,
          _tastenY + r * _taste,
          _taste - 1,
          _taste - 1,
          good: p.guessed.contains(ch) && p.word.contains(ch),
          bad: p.wrongLetters.contains(ch),
          flash: isFlashing(ch),
        );
      }
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final (x0, step) = _slots;
    return [
      for (var i = 0; i < p.word.length; i++)
        if (p.isRevealed(i) || p.failed)
          st.text(
            x0 + i * step,
            83,
            _slotBreite,
            14,
            p.word[i],
            size: p.word.length > 6 ? 1.0 : 1.5,
            color: p.isRevealed(i) ? null : hex('#c9463f'),
          ),
      for (var r = 0; r < _rows.length; r++)
        for (var c = 0; c < _rows[r].length; c++) ...[
          st.tap(
            ValueKey('wort-${_rows[r][c]}'),
            _tastenX0 + c * _taste,
            _tastenY + r * _taste,
            _taste,
            _taste,
            () {
              final ch = _rows[r][c];
              final ok = p.guess(ch);
              changed(
                wrongKey: ok ? null : ch,
                sound: Sound.correct,
                wrongSound: Sound.puff,
              );
            },
          ),
          st.text(
            _tastenX0 + c * _taste + 2,
            _tastenY + r * _taste + 2,
            _taste - 5,
            _taste - 5,
            _rows[r][c],
            size: 1.4,
            color:
                p.guessed.contains(_rows[r][c]) ||
                    p.wrongLetters.contains(_rows[r][c])
                ? dimText
                : null,
          ),
        ],
      st.line(_tastenEnde + 2, 'Rate das Wort'),
      st.line(
        _tastenEnde + 11,
        p.candlesLeft == 1 ? 'Noch 1 Kerze' : 'Noch ${p.candlesLeft} Kerzen',
      ),
    ];
  }
}

// ------------------------------------------------------------ Code-Knacker

class CodeView extends MinigameView {
  const CodeView({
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
  State<CodeView> createState() => _CodeState();
}

class _CodeState extends MinigameViewState<CodePuzzle, CodeView> {
  @override
  String get failText => 'Neuer Code!';

  /// Banderole „Fast!“ statt Titel, solange die Auflösung steht (8.8.2).
  @override
  String get titel => aufloesung ? 'Fast!' : super.titel;

  /// Nach den Versuchen bleibt die Auflösung stehen, bis das Kind
  /// „Neuer Code“ tippt (8.8.2).
  @override
  bool get manuellesEnde => true;

  @override
  void onAufgeloest() {
    Sprache.sageKette([VoiceLine.fehlerCode, VoiceLine.codeAufloesung]);
  }

  /// Pause vor der Auswertung einer vollen Reihe (Spec 8.8.1: 350 ms): der
  /// letzte Stein liegt schon in der Reihe ([_vorschau]), ausgewertet wird
  /// erst danach. Währenddessen ist jede Eingabe gesperrt. Bei „Animationen
  /// entfernen“ gibt es keine Pause (Annahme).
  static const _pauseMs = 350;
  Timer? _auswertung;
  int? _vorschau;

  /// Wartet die Reihe gerade auf ihre Auswertung? Auch für Tests.
  bool get wartet => _auswertung != null;

  @override
  bool get helpBlocked => wartet;

  @override
  void dispose() {
    _auswertung?.cancel();
    super.dispose();
  }

  /// Palette: Stein [k] in die aktuelle Reihe legen.
  void _legen(int k) {
    if (wartet) return;
    final leer = p.slots.indexOf(null);
    final letzter =
        leer >= 0 &&
        p.slots.indexOf(null, leer + 1) < 0 &&
        !p.solved &&
        !p.failed;
    if (!letzter || animationenAus) {
      p.add(k);
      changed(sound: Sound.gem);
      return;
    }
    Sfx.play(Sound.gem);
    setState(() => _vorschau = k);
    _auswertung = Timer(const Duration(milliseconds: _pauseMs), () {
      _auswertung = null;
      if (!mounted) return;
      _vorschau = null;
      p.add(k);
      changed();
    });
  }

  /// Kopf: Legende der Pins (y 56 und 65), Zeilen darunter.
  static const _zeilenTop = 75.0;
  static const _stoneX = 26.0;

  /// Zeilenabstand: bei 10 Zeilen 10 px (Steine teilen sich die Kante), sonst
  /// 11 px. So bleibt unter 10 Zeilen Platz für Palette und „Löschen“ (jeweils
  /// 16 px hoch = 48 dp bei 3×) vor der Hilfe-Leiste (y 216).
  double get _raster => p.maxRows > 8 ? 10.0 : 11.0;

  /// Palette rückt nach oben, wenn es weniger Zeilen gibt (R0–R2).
  double get _paletteY => _zeilenTop + p.maxRows * _raster + 2;

  /// Kantenlänge der Palette-Knöpfe und von „Löschen“: 16, mindestens 48 dp
  /// (B20). Abstand 2 px; die Palette steht in einer Reihe, das Pergament
  /// wird dafür breiter.
  double get _pk => max(16.0, mindestTreffer(widget.scale));

  double get _paletteBreite => p.colors * _pk + (p.colors - 1) * 2;

  @override
  int get breiteExtra => max(0, ((_paletteBreite - 112) / 2).ceil());

  /// „Löschen“ liegt unter der Palette; reicht das nicht bis y 211, wächst
  /// das Pergament.
  @override
  int get hoeheExtra => max(0, (_paletteY + 2 * _pk + 3 + 5 - 216).ceil());

  /// Obere Kante von „Löschen“.
  double get _loeschenY => _paletteY + _pk + 3;

  /// Palette-Knopf k (links oben).
  double _bx(int k) =>
      (64 - _paletteBreite / 2).floorToDouble() + k * (_pk + 2);

  bool get _zeigeCode => aufloesung || p.solved;

  void _stein(Px g, double x, double y, int? farbe, {bool gold = false}) {
    g.rect(x, y, 10, 10, gold ? goldC : inkC);
    g.rect(x + 1, y + 1, 8, 8, farbe == null ? hex('#d8bf91') : inkC);
    // Flache Scheibe, Symbol innerhalb (R4a-01): die Farbe überwiegt.
    if (farbe != null) zeichneCodeStein(g, x + 1, y + 1, farbe);
  }

  /// Ein Pin: [art] 2 = schwarz (richtig), 1 = weiß (nur Farbe), 0 = leer.
  void _pin(Px g, double x, double y, int art) {
    if (art == 2) {
      g.rect(x, y, 4, 4, hex('#111111'));
    } else if (art == 1) {
      g.rect(x, y, 4, 4, hex('#5b3b20'));
      g.rect(x + 1, y + 1, 2, 2, hex('#ffffff'));
    } else {
      g.rect(x + 1, y + 1, 2, 2, hex('#a8875a'));
    }
  }

  void _pins(Px g, double y, CodeFeedback? fb) {
    final fuenf = p.length > 4;
    for (var k = 0; k < p.length; k++) {
      final x = fuenf ? 92.0 + (k % 3) * 5 : 96.0 + (k % 2) * 5;
      final y2 = y + (k ~/ (fuenf ? 3 : 2)) * 5;
      // Wie Mastermind: schwarz = Farbe und Platz richtig, weiß = nur Farbe.
      final art = fb == null
          ? 0
          : (k < fb.exact ? 2 : (k < fb.exact + fb.near ? 1 : 0));
      _pin(g, x, y2, art);
    }
  }

  @override
  void paintGame(Px g, double t) {
    final raster = _raster;
    // Auflösungszeile (8.8.2): Goldrand, „Der Code:“ und die Steine.
    if (_zeigeCode) {
      g.rect(12, 56, 104, 19, goldC);
      g.rect(13, 57, 102, 17, parchC);
      for (var j = 0; j < p.length; j++) {
        _stein(g, _stoneX + 32 + j * 11 - (p.length > 4 ? 6 : 0), 60, p.code[j]);
      }
    } else {
      // Legende der Pins (Spec 8.8.1).
      _pin(g, 13, 58, 2);
      _pin(g, 13, 67, 1);
    }
    for (var i = 0; i < p.maxRows; i++) {
      final y = _zeilenTop + i * raster;
      final aktuell = i == p.rows.length && !p.solved && !p.failed;
      if (aktuell) g.rect(12, y - 1, 98, raster + 1, goldC);
      for (var j = 0; j < p.length; j++) {
        final x = _stoneX + j * 11;
        if (i < p.rows.length) {
          _stein(g, x, y, p.rows[i][j]);
        } else if (aktuell) {
          final leer = p.slots.indexOf(null);
          _stein(g, x, y, p.slots[j] ?? (j == leer ? _vorschau : null));
        } else {
          _stein(g, x, y, null);
        }
      }
      _pins(g, y, i < p.rows.length ? p.feedback[i] : null);
    }
    if (aufloesung) {
      pixelButton(g, 12, _paletteY, 104, 26, fill: '#ffe08a');
    } else if (!p.solved) {
      for (var k = 0; k < p.colors; k++) {
        pixelButton(g, _bx(k), _paletteY, _pk, _pk);
        // Großer Stein im Knopf (11 px bei 16 px): Farbe und Symbol gut lesbar.
        final n = (_pk - 4).floor().isOdd ? (_pk - 4).floor() : (_pk - 5).floor();
        final off = ((_pk - n) / 2).floorToDouble();
        zeichneCodeStein(g, _bx(k) + off, _paletteY + off, k, n: n, rand: true);
      }
      pixelButton(g, 12, _loeschenY, 56, _pk);
    }
  }

  /// Text der Zeile für Screenreader (Spec 8.8, Barrierefreiheit).
  String zeilenLabel(int i) {
    final nr = 'Versuch ${i + 1}';
    if (i < p.rows.length) {
      final fb = p.feedback[i];
      final farben = p.rows[i].map((f) => codeFarbNamen[f]).join(', ');
      return '$nr: $farben. ${fb.exact} richtig, ${fb.near} nur Farbe.';
    }
    if (i == p.rows.length && !p.solved && !p.failed) {
      final gesetzt = [
        for (final s in p.slots)
          if (s != null) codeFarbNamen[s],
        if (_vorschau != null) codeFarbNamen[_vorschau!],
      ];
      return gesetzt.isEmpty
          ? '$nr: jetzt dran, noch leer.'
          : '$nr: jetzt dran. ${gesetzt.join(', ')}.';
    }
    return '$nr: noch leer.';
  }

  Widget _knopf(
    Stage st,
    Key key,
    double x,
    double y,
    double w,
    double h,
    String label,
    VoidCallback f,
  ) => st.at(
    x,
    y,
    w,
    h,
    Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: f,
      child: GestureDetector(key: key, behavior: HitTestBehavior.opaque, onTap: f),
    ),
  );

  @override
  List<Widget> controls(Stage st) {
    final zeile = min(p.rows.length + 1, p.maxRows);
    final raster = _raster;
    return [
      if (aufloesung)
        st.text(14, 61, 44, 9, 'Der Code:', size: 0.8, align: Alignment.centerLeft)
      else if (!p.solved) ...[
        st.text(20, 56, 44, 9, 'richtig', size: 0.8, align: Alignment.centerLeft),
        st.text(20, 65, 60, 9, 'nur Farbe', size: 0.8, align: Alignment.centerLeft),
        st.text(66, 56, 50, 9, '$zeile von ${p.maxRows}', size: 0.8, align: Alignment.centerRight),
      ],
      for (var i = 0; i < p.maxRows; i++) ...[
        st.text(
          13,
          _zeilenTop + i * raster,
          10,
          9,
          '${i + 1}',
          size: 0.8,
          color: i < p.rows.length ? null : dimText,
        ),
        st.at(
          12,
          _zeilenTop + i * raster,
          98,
          raster,
          Semantics(
            container: true,
            label: zeilenLabel(i),
            child: const SizedBox.expand(),
          ),
        ),
      ],
      if (aufloesung) ...[
        _knopf(st, const ValueKey('code-neu'), 12, _paletteY, 104, 26,
            'Neuer Code', beendeGescheitert),
        st.text(14, _paletteY + 6, 100, 14, 'Neuer Code', size: 1.4, semantik: false),
      ] else if (!p.solved) ...[
        for (var k = 0; k < p.colors; k++)
          _knopf(
            st,
            ValueKey('code-$k'),
            _bx(k),
            _paletteY,
            _pk,
            _pk,
            '${codeFarbNamen[k]}, ${codeSymbolNamen[k]}',
            () => _legen(k),
          ),
        _knopf(st, const ValueKey('code-undo'), 12, _loeschenY, 56, _pk,
            'Löschen', () {
          if (wartet) return;
          p.removeLast();
          changed(sound: Sound.tap);
        }),
        st.text(
          14,
          _loeschenY + ((_pk - 12) / 2).floor(),
          52,
          12,
          'Löschen',
          size: 0.8,
          semantik: false,
        ),
      ],
    ];
  }
}

// ------------------------------------------------------------ Traum-Sudoku

class SudokuView extends MinigameView {
  const SudokuView({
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
  State<SudokuView> createState() => _SudokuState();
}

class _SudokuState extends MinigameViewState<SudokuPuzzle, SudokuView> {
  late int _sel = p.cells.indexOf(-1);

  bool get _big => p.size == 6;

  @override
  void onHintApplied() {
    if (_sel < 0 || p.cells[_sel] >= 0) _sel = p.cells.indexOf(-1);
  }

  // Zellen: Kante [_cs] (Tippfläche), mindestens 48 dp (B20). Stößt die Zelle
  // an die 48-dp-Grenze, entfällt die Lücke zum Nachbarn; gezeichnet wird
  // dann 1 px weniger.
  double get _csBasis => _big ? 13 : 16;
  double get _cs => max(_csBasis, mindestTreffer(widget.scale));
  double get _luecke => _cs > _csBasis ? 0 : (_big ? 1 : 2);
  double get _schritt => _cs + _luecke;
  double get _zeichen => _luecke == 0 ? _cs - 1 : _cs;

  /// Symbol-Knöpfe: 16 / 20 px, mindestens 48 dp.
  double get _sbBasis => _big ? 16 : 20;
  double get _sb => max(_sbBasis, mindestTreffer(widget.scale));
  double get _sbLuecke => _sb > _sbBasis ? 0 : (_big ? 1 : 6);

  /// Spaltenmodus (nur 6 × 6 auf kurzen Handys): die Symbole stehen als
  /// Spalte rechts neben dem Raster statt darunter. Ohne Kasten-Abstände.
  bool get _spalte {
    if (!_big) return false;
    final ohneText = _symY(false) + _sb - 214;
    final breit = 7 * _cs;
    return ohneText > maxHoeheExtra && breit <= 112 + 2 * maxBreiteExtra;
  }

  double get _gy => _big ? 58 : 60;

  /// Rasterhöhe samt Kasten-Abstand (2 px zwischen den Kästen).
  double get _gh =>
      p.size * _schritt - _luecke + (p.size ~/ p.boxH - 1) * 2;

  double get _gb =>
      p.size * _schritt - _luecke + (p.size ~/ p.boxW - 1) * 2;

  /// Oberkante der Symbol-Reihe (mit oder ohne die drei Hinweiszeilen).
  double _symY(bool mitText) => _gy + _gh + (mitText ? 5 + 30 + 1 : 6);

  /// Drei Hinweiszeilen nur, wenn das Pergament sie tragen kann.
  bool get _mitText => !_spalte && _symY(true) + _sb - 214 <= maxHoeheExtra;

  double get _textY => _spalte ? _gy + 6 * _cs + 3 : _gy + _gh + 5;

  double get _gx => _spalte
      ? (64 - 7 * _cs / 2).floorToDouble()
      : (64 - _gb / 2).floorToDouble();

  /// Breite des ganzen Blocks (Raster, im Spaltenmodus plus Symbol-Spalte).
  double get _blockBreite => _spalte ? 7 * _cs : max(_gb, _symBreite);

  double get _symBreite => p.size * (_sb + _sbLuecke) - _sbLuecke;

  @override
  int get breiteExtra => max(0, ((_blockBreite - 112) / 2).ceil());

  @override
  int get hoeheExtra {
    final unten = _spalte
        ? _textY + 10
        : (_mitText ? _symY(true) : _symY(false)) + _sb;
    return max(0, (unten - 214).ceil());
  }

  (double, double) _cell(int r, int c) => _spalte
      ? (_gx + c * _cs, _gy + r * _cs)
      : (
          _gx + c * _schritt + (c ~/ p.boxW) * 2,
          _gy + r * _schritt + (r ~/ p.boxH) * 2,
        );

  (double, double, double) _symButton(int i) {
    if (_spalte) return (_gx + 6 * _cs, _gy + i * _cs, _cs);
    final x0 = (64 - _symBreite / 2).floorToDouble();
    return (
      x0 + i * (_sb + _sbLuecke),
      _symY(_mitText),
      _sb,
    );
  }

  @override
  void paintGame(Px g, double t) {
    final (gx, gy) = _cell(0, 0);
    final (ex, ey) = _cell(p.size - 1, p.size - 1);
    if (_spalte) {
      // Dünner Rahmen; die 1-px-Lücken sind Tinte, Kastenränder Holz.
      g.rect(gx - 1, gy - 1, ex + _cs - gx + 2, ey + _cs - gy + 2, inkC);
      for (var k = 1; k < p.size; k++) {
        if (k % p.boxW == 0) {
          g.rect(gx + k * _cs - 1, gy, 1, ey + _cs - gy, hex('#8a5a32'));
        }
        if (k % p.boxH == 0) {
          g.rect(gx, gy + k * _cs - 1, ex + _cs - gx, 1, hex('#8a5a32'));
        }
      }
    } else {
      g.rect(gx - 4, gy - 4, ex + _cs - gx + 8, ey + _cs - gy + 8, inkC);
      g.rect(
        gx - 3,
        gy - 3,
        ex + _cs - gx + 6,
        ey + _cs - gy + 6,
        hex('#8a5a32'),
      );
    }
    final cd = _zeichen;
    for (var r = 0; r < p.size; r++) {
      for (var c = 0; c < p.size; c++) {
        final i = r * p.size + c;
        final (x, y) = _cell(r, c);
        final given = p.given[i];
        final wrong = isFlashing(i);
        g.rect(
          x,
          y,
          cd,
          cd,
          wrong ? hex('#e9c4c0') : (given ? beigeDC : beigeC),
        );
        g.rect(x, y, cd, 1, given ? hex('#f4e2b8') : hex('#ffffff'));
        g.rect(x, y + cd - 1, cd, 1, bevelC);
        final v = p.cells[i];
        if (v >= 0) {
          final off = ((cd - 10) / 2).floorToDouble();
          g.image(symbolSprites[v].image, x + off, y + off);
        }
      }
    }
    if (_sel >= 0 && !p.solved) {
      final (x, y) = _cell(_sel ~/ p.size, _sel % p.size);
      redBrackets(g, x, y, cd, cd, t);
    }
    for (var i = 0; i < p.size; i++) {
      final (x, y, s) = _symButton(i);
      final d = s > _sbBasis && _sbLuecke == 0 ? s - 1 : s;
      pixelButton(g, x, y, d, d);
      final off = ((d - 10) / 2).floorToDouble();
      g.image(symbolSprites[i].image, x + off, y + off - 1);
    }
  }

  @override
  List<Widget> controls(Stage st) {
    return [
      for (var i = 0; i < p.size * p.size; i++)
        if (p.cells[i] < 0)
          st.tap(
            ValueKey('sudoku-cell-$i'),
            _cell(i ~/ p.size, i % p.size).$1,
            _cell(i ~/ p.size, i % p.size).$2,
            _cs,
            _cs,
            () {
              Sfx.play(Sound.tap);
              setState(() => _sel = i);
            },
          ),
      for (var v = 0; v < p.size; v++)
        st.tap(
          ValueKey('sudoku-sym-$v'),
          _symButton(v).$1,
          _symButton(v).$2,
          _symButton(v).$3,
          _symButton(v).$3,
          () {
            if (_sel < 0) return;
            final i = _sel;
            final ok = p.place(i ~/ p.size, i % p.size, v);
            if (ok) _sel = p.cells.indexOf(-1, 0);
            changed(wrongKey: ok ? null : i, sound: Sound.pop);
          },
        ),
      if (_spalte)
        st.line(_textY, 'Jedes Bild nur 1x')
      else if (_mitText) ...[
        st.line(_textY, 'Jedes Bild nur 1x'),
        st.line(_textY + 10, 'pro Reihe, Spalte'),
        st.line(_textY + 20, 'und Kasten.'),
      ],
    ];
  }
}

// ------------------------------------------------------------ Logikrätsel

class LogikView extends MinigameView {
  const LogikView({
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
  State<LogikView> createState() => _LogikState();
}

class _LogikState extends MinigameViewState<LogikPuzzle, LogikView> {
  /// Hinweis-Spalten: 2 (R0–R5). Bei 5 Bewohnern (R6) 3, auf kurzen Handys
  /// bis 5 (je 34 Bühnen-px), damit weniger Hinweis-Zeilen Höhe kosten.
  int get _cols {
    if (p.n != 5) return 2;
    var beste = 3;
    for (final c in [3, 4, 5]) {
      if (c * 34 > 112 + 2 * maxBreiteExtra) break;
      beste = c;
      if (_gitterEndeFuer(c) - 214 <= maxHoeheExtra) return c;
    }
    return beste;
  }

  int _zeilenFuer(int cols) => (p.clues.length / cols).ceil();
  int get _clueRows => _zeilenFuer(_cols);

  /// Unterkante des Rasters bei [cols] Hinweis-Spalten.
  double _gitterEndeFuer(int cols) =>
      58 + _zeilenFuer(cols) * 13 + _hausLuecke + p.n * _cell;

  /// Platz zwischen Hinweisleiste und Raster (Haus-Symbole darin). Bei 5
  /// Bewohnern 1 px weniger, damit R6 auf 360×640 dp ins Bild passt.
  double get _hausLuecke => p.n == 5 ? 13 : 14;

  double get _cellBasis => p.n == 5 ? 13 : (p.n == 4 ? 14 : 16);

  /// Feldkante: 13 / 14 / 16, mindestens 48 dp (B20). Die Felder stoßen
  /// aneinander (jedes zeichnet seinen eigenen 1-px-Rand).
  double get _cell => max(_cellBasis, mindestTreffer(widget.scale));
  double get _gy => 58 + _clueRows * 13 + _hausLuecke;

  /// Block aus Bewohner-Spalte (13 px) und Raster steht mittig.
  double get _gx => (64 - (13 + p.n * _cell) / 2).floorToDouble() + 13;

  @override
  int get breiteExtra => max(
    0,
    ((max(13 + p.n * _cell, _cols > 2 ? _cols * 34.0 : 0) - 112) / 2).ceil(),
  );

  double get _gitterEnde => _gy + p.n * _cell;

  /// Hinweiszeilen unter dem Raster (2, 1 oder 0): so viele, wie das
  /// Pergament tragen darf.
  int get _zeilen {
    for (final z in [2, 1]) {
      if (_gitterEnde + 3 + 10 * z - 214 <= maxHoeheExtra) return z;
    }
    return 0;
  }

  @override
  int get hoeheExtra =>
      max(0, (_gitterEnde + 3 + 10 * _zeilen - 214).ceil());

  @override
  void paintGame(Px g, double t) {
    final x0 = (64 - _cols * 17).floorToDouble() + 1;
    if (_cols == 2) {
      g.rect(16, 55, 96, _clueRows * 13 + 3, parchDC);
    } else {
      g.rect(x0 + 2, 55, _cols * 34 - 6, _clueRows * 13 + 3, parchDC);
    }
    for (var k = 0; k < p.clues.length; k++) {
      final c = p.clues[k];
      final x = _cols == 2
          ? (k.isEven ? 22.0 : 70.0)
          : x0 + (k % _cols) * 34;
      final y = 57 + (k ~/ _cols) * 13.0;
      g.image(symbolSprites[c.item].image, x, y);
      glyph(g, c.equal ? eqGlyph : neqGlyph, x + 13, y + 3, '#2b1c12');
      g.image(houseSprites[c.house].image, x + 23, y);
    }
    final gx = _gx, gy = _gy, cs = _cell;
    for (var h = 0; h < p.n; h++) {
      g.image(houseSprites[h].image, gx + h * cs + (cs - 10) / 2, gy - 11);
    }
    for (var i = 0; i < p.n; i++) {
      g.image(symbolSprites[i].image, gx - 13, gy + i * cs + (cs - 10) / 2);
      for (var h = 0; h < p.n; h++) {
        final x = gx + h * cs, y = gy + i * cs;
        final wrong = isFlashing((i, h));
        g.rect(x, y, cs, cs, hex('#5b3b20'));
        g.rect(x + 1, y + 1, cs - 2, cs - 2, wrong ? hex('#e9c4c0') : beigeC);
        g.rect(x + 1, y + 1, cs - 2, 1, hex('#ffffff'));
        if (p.placed[i] == h) {
          glyph(g, checkGlyph, x + (cs - 7) / 2, y + (cs - 6) / 2, '#3c9f5a');
        } else if (p.crossed.contains((i, h))) {
          glyph(g, crossGlyph, x + (cs - 6) / 2, y + (cs - 6) / 2, '#c9463f');
        }
      }
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final textY = _gitterEnde + 3;
    return [
      for (var i = 0; i < p.n; i++)
        for (var h = 0; h < p.n; h++)
          st.tap(
            ValueKey('logik-$i-$h'),
            _gx + h * _cell,
            _gy + i * _cell,
            _cell,
            _cell,
            () {
              final ok = p.tap(i, h);
              changed(wrongKey: ok ? null : (i, h), sound: Sound.correct);
            },
          ),
      if (_zeilen >= 1) st.line(textY, 'Wer wohnt wo?'),
      if (_zeilen >= 2) st.line(textY + 10, 'Tippe das Haus an!'),
    ];
  }
}
