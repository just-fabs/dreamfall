// Kinder-Screens des Levelendes (ux-spec 4.3–4.9, 8.5): Item wählen,
// Zwischensequenz, Finale, Abspann. Alles auf der Bühne 128 × 266 im
// bestehenden Pixelstil, Texte wörtlich aus der Spec (6.5).

import 'dart:async';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/pixel/ende_bilder.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:dreamfall/ui/weiter_knopf.dart';
import 'package:flutter/material.dart';

// Item-Auswahl (8.5.4) liegt in item_auswahl.dart; hier weiter erreichbar.
export 'package:dreamfall/ui/item_auswahl.dart' show EndeAuswahlScreen;

/// Zeichnet eine Szene in ein CustomPaint (Bühnen-Pixel).
class SzenenBild extends StatelessWidget {
  const SzenenBild({
    super.key,
    required this.s,
    required this.w,
    required this.h,
    required this.malen,
  });

  final double s;
  final double w;
  final double h;
  final void Function(Px g, int w, int h, double t) malen;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: w * s,
    height: h * s,
    child: _SzenenTicker(s: s, w: w, h: h, malen: malen),
  );
}

class _SzenenTicker extends StatefulWidget {
  const _SzenenTicker({
    required this.s,
    required this.w,
    required this.h,
    required this.malen,
  });

  final double s;
  final double w;
  final double h;
  final void Function(Px g, int w, int h, double t) malen;

  @override
  State<_SzenenTicker> createState() => _SzenenTickerState();
}

class _SzenenTickerState extends State<_SzenenTicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: bei „Animationen entfernen“ steht die Szene still.
    if (!animationenAus) _ticker.repeat();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ticker,
    builder: (context, _) => CustomPaint(
      painter: _SzenenPainter(
        s: widget.s,
        w: widget.w.round(),
        h: widget.h.round(),
        t: _ticker.value * 60,
        malen: widget.malen,
      ),
    ),
  );
}

class _SzenenPainter extends CustomPainter {
  _SzenenPainter({
    required this.s,
    required this.w,
    required this.h,
    required this.t,
    required this.malen,
  });

  final double s;
  final int w;
  final int h;
  final double t;
  final void Function(Px g, int w, int h, double t) malen;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    malen(g, w, h, t);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SzenenPainter old) => old.t != t || old.w != w;
}

/// Schritt-Punkte (2 oder 3 Bilder).
class _SchrittPunkte extends StatelessWidget {
  const _SchrittPunkte({
    required this.s,
    required this.bild,
    required this.von,
  });

  final double s;
  final int bild;
  final int von;

  @override
  Widget build(BuildContext context) => SzenenBild(
    s: s,
    w: (von * 11).toDouble(),
    h: 8,
    malen: (g, w, h, t) {
      stepDots(g, bild + 1, von, w.toDouble() - 2, 1);
    },
  );
}

/// „Überspringen“ (ux-spec 4.5/4.7, 8.4): Zweitknopf (Z) oben rechts mit
/// Holz-Hintergrund und Creme-Schrift Stufe 1,0. Erscheint nur, wenn das
/// Profil die Reise schon einmal beendet hat (4.9).
class _UeberspringenKnopf extends StatelessWidget {
  const _UeberspringenKnopf({required this.s, required this.onTap});

  final double s;
  final VoidCallback onTap;

  /// Maße in Bühnen-Pixeln: „Überspringen“ = 12 Zeichen × 6 px + 4 px Rand
  /// je Seite = 80; 84 breit. Die rechte Kante liegt bei 124 und damit in der
  /// 128er-Spalte (R3-01/B16: nie über den Rand ragen). Höhe ≥ 48 dp (2.5).
  static const breite = 84.0;
  static const x = 128.0 - 4 - breite;
  static double hoehe(double s) => zweitHoehe(s);

  @override
  Widget build(BuildContext context) => KinderKnopf(
    key: const ValueKey('ueberspringen'),
    s: s,
    label: 'Überspringen',
    semantik: 'Überspringen',
    w: breite,
    h: hoehe(s),
    stil: KnopfStil.holz,
    onTap: onTap,
  );
}

// ------------------------------------------------------- 4.5 Veränderung

/// Zwischensequenz nach jedem zweiten Level. Tippen = weiter.
class ZwischensequenzScreen extends StatefulWidget {
  const ZwischensequenzScreen({super.key, required this.game});

  final DreamfallGame game;

  @override
  State<ZwischensequenzScreen> createState() => _ZwischensequenzScreenState();
}

class _ZwischensequenzScreenState extends State<ZwischensequenzScreen>
    with AutoSprechen<ZwischensequenzScreen> {
  int get _bild => widget.game.levelEnde?.bild ?? 0;

  @override
  void initState() {
    super.initState();
    _ton();
    autoSprechen(_sage);
  }

  /// Spricht die Zeile des aktuellen Bildes (ux-spec 4.5/6.5).
  void _sage() {
    final ids = widget.game.levelEnde?.veraenderung?.texte ?? const <String>[];
    final i = _bild < ids.length ? _bild : ids.length - 1;
    if (i >= 0 && ids.isNotEmpty) Sprache.sage(ids[i]);
  }

  /// Bild 2 (Veränderung) erscheint: Begleiter-Reaktion, Grummel bei Nr. 1
  /// und 3 (UX-Spec (Vault) 8.6.3).
  void _ton() {
    final nummer = widget.game.levelEnde?.veraenderung?.nummer;
    if (_bild != 1 || nummer == null) return;
    Figuren.sounds.zwischensequenz(widget.game.begleiter, nummer: nummer);
  }

  void _weiter() {
    Sfx.play(Sound.tap);
    widget.game.zwischensequenzWeiter();
    if (mounted) setState(() {});
    _ton();
    autoSprechen(_sage);
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final v = game.levelEnde?.veraenderung;
    if (v == null) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _weiter,
      child: Buehne(
        kinder: true,
        builder: (context, m) {
          final s = m.s;
          return [
            m.at(8, 10, 112, 15, Banderole(s: s, text: v.banderole)),
            m.at(
              0,
              28,
              128,
              124,
              SzenenBild(
                s: s,
                w: 128,
                h: 124,
                malen: (g, w, h, t) => zeichneVeraenderungBild(
                  g,
                  w,
                  h,
                  v,
                  _bild,
                  t,
                  begleiter: game.begleiter,
                  figur: game.figur,
                  haarfarbe: game.haarfarbe,
                  items: game.getragen,
                ),
              ),
            ),
            m.at(
              8,
              158,
              112,
              44,
              PixelKarte(
                s: s,
                w: 112,
                h: 44,
                child: Padding(
                  padding: EdgeInsets.all(6 * s),
                  child: buehnenText(
                    storyText(v.texte[_bild]),
                    s,
                    size: 0.8,
                    dunkel: true,
                  ),
                ),
              ),
            ),
            m.at(
              53,
              206,
              24,
              8,
              _SchrittPunkte(s: s, bild: _bild, von: v.bilder),
            ),
            weiterKnopfAn(m, onTap: _weiter),
            vorleseKnopfAn(m, _sage),
            // B3: „Überspringen“ zuletzt, damit es über der Szene liegt.
            if (widget.game.ueberspringbar)
              m.at(
                _UeberspringenKnopf.x,
                27,
                _UeberspringenKnopf.breite,
                _UeberspringenKnopf.hoehe(s),
                _UeberspringenKnopf(
                  s: s,
                  onTap: () {
                    Sfx.play(Sound.tap);
                    widget.game.zwischensequenzUeberspringen();
                    if (mounted) setState(() {});
                  },
                ),
              ),
          ];
        },
      ),
    );
  }
}

// ------------------------------------------------------- 4.7 Finale

/// Finale nach Level 16: 6 Bilder, Bild 3 verlangt einen Tipp auf das
/// Nachtlicht.
class FinaleScreen extends StatefulWidget {
  const FinaleScreen({super.key, required this.game});

  final DreamfallGame game;

  @override
  State<FinaleScreen> createState() => _FinaleScreenState();
}

class _FinaleScreenState extends State<FinaleScreen>
    with AutoSprechen<FinaleScreen> {
  int get _bild => widget.game.levelEnde?.bild ?? 0;

  bool get _nachtlicht => _bild == 2;

  /// Wartezeit, nach der `finale_3` einmal wiederholt wird (Spec 6.2),
  /// gerechnet ab dem ersten Sprechen.
  static const wiederholungNach = Duration(seconds: 8);

  Timer? _wiederholung;

  @override
  void initState() {
    super.initState();
    _sageAuto();
  }

  @override
  void dispose() {
    _wiederholung?.cancel();
    super.dispose();
  }

  /// Bild erscheint: nach 500 ms sprechen; bei „Schenk es ihm!“ wiederholt
  /// die Stimme nach 8 s ohne Antippen einmal (Spec 6.2/6.5.9).
  void _sageAuto() {
    // Bild 4–6 (Index 3–5): Freude, Bild 4 Jauchzer, Bild 5 Kichern (8.6.3).
    if (_bild >= 3) {
      Figuren.sounds.finale(widget.game.begleiter, bild: _bild + 1);
    }
    autoSprechen(_sage);
    _wiederholung?.cancel();
    if (_nachtlicht) {
      _wiederholung = Timer(Sprache.autoVerzoegerung + wiederholungNach, () {
        if (mounted && _nachtlicht) _sage();
      });
    }
  }

  void _sage() {
    final i = _bild.clamp(0, finaleTexte.length - 1);
    // Bild 4 nach dem Nachtlicht: Hat es ein Hand-Item ersetzt, folgt
    // `item_ersetzt` (8.5.7).
    if (i == 3 && widget.game.nachtlichtErsetzt != null) {
      Sprache.sageKette([finaleTexte[i], VoiceLine.itemErsetzt]);
      return;
    }
    Sprache.sage(finaleTexte[i]);
  }

  void _weiter() {
    Sfx.play(Sound.tap);
    widget.game.finaleWeiter();
    if (mounted) setState(() {});
    _sageAuto();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _nachtlicht ? null : _weiter,
      child: Buehne(
        kinder: true,
        builder: (context, m) {
          final s = m.s;
          return [
            if (_bild >= 3)
              m.at(8, 10, 112, 15, Banderole(s: s, text: finaleBanderole)),
            m.at(
              0,
              24,
              128,
              132,
              SzenenBild(
                s: s,
                w: 128,
                h: 132,
                malen: (g, w, h, t) => zeichneFinaleBild(
                  g,
                  w,
                  h,
                  _bild,
                  t,
                  begleiter: game.begleiter,
                  figur: game.figur,
                  haarfarbe: game.haarfarbe,
                  items: game.getragen,
                ),
              ),
            ),
            m.at(
              8,
              160,
              112,
              44,
              PixelKarte(
                s: s,
                w: 112,
                h: 44,
                child: Padding(
                  padding: EdgeInsets.all(6 * s),
                  child: buehnenText(
                    storyText(finaleTexte[_bild]),
                    s,
                    size: 0.8,
                    dunkel: true,
                  ),
                ),
              ),
            ),
            if (_nachtlicht)
              // Trefferfläche 60 × 60, pulsiert sanft (4.7).
              m.at(
                22,
                80,
                60,
                60,
                GestureDetector(
                  key: const ValueKey('finale-nachtlicht'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _weiter,
                  child: const SizedBox.expand(),
                ),
              ),
            if (!_nachtlicht) weiterKnopfAn(m, onTap: _weiter),
            vorleseKnopfAn(m, _sage),
            // B3: „Überspringen“ im Finale erst ab der zweiten Reise (4.7).
            if (widget.game.ueberspringbar)
              m.at(
                _UeberspringenKnopf.x,
                27,
                _UeberspringenKnopf.breite,
                _UeberspringenKnopf.hoehe(s),
                _UeberspringenKnopf(
                  s: s,
                  onTap: () {
                    Sfx.play(Sound.tap);
                    widget.game.finaleUeberspringen();
                    if (mounted) setState(() {});
                  },
                ),
              ),
          ];
        },
      ),
    );
  }
}

// ------------------------------------------------------- 4.8 Abspann

/// Abspann: 6 Bilder, das letzte ist die Schlusskarte (4.8).
class AbspannScreen extends StatefulWidget {
  const AbspannScreen({super.key, required this.game, this.mutSterne = 0});

  final DreamfallGame game;

  /// Mut-Sterne des Profils (nur die eigenen, 4.8).
  final int mutSterne;

  @override
  State<AbspannScreen> createState() => _AbspannScreenState();
}

class _AbspannScreenState extends State<AbspannScreen>
    with AutoSprechen<AbspannScreen> {
  int get _bild => widget.game.levelEnde?.bild ?? 0;

  bool get _schlusskarte => _bild == abspannTexte.length - 1;

  /// Testrunde 1 (B4): Jedes Abspann-Bild bleibt mindestens 3 s stehen.
  static const bildMindestdauer = Duration(seconds: 3);

  Timer? _freigabe;
  bool _darfWeiter = false;

  @override
  void initState() {
    super.initState();
    autoSprechen(_sage);
    _bildFreigeben();
  }

  void _bildFreigeben() {
    _freigabe?.cancel();
    _darfWeiter = false;
    _freigabe = Timer(bildMindestdauer, () {
      if (mounted) setState(() => _darfWeiter = true);
    });
  }

  @override
  void dispose() {
    _freigabe?.cancel();
    super.dispose();
  }

  /// Spricht das aktuelle Bild; die Schlusskarte sagt `abspann_5` („Ende.
  /// Danke fürs Träumen!“, Spec 6.5.10).
  void _sage() =>
      Sprache.sage(abspannTexte[_bild.clamp(0, abspannTexte.length - 1)]);

  void _weiter() {
    if (_schlusskarte || !_darfWeiter) return;
    Sfx.play(Sound.tap);
    widget.game.abspannWeiter();
    if (mounted) setState(() {});
    autoSprechen(_sage);
    if (!_schlusskarte) _bildFreigeben();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _weiter,
      child: Buehne(
        kinder: true,
        builder: (context, m) {
          final s = m.s;
          if (_schlusskarte) {
            return [
              m.at(8, 40, 112, 15, Banderole(s: s, text: 'Ende')),
              m.at(
                6,
                66,
                116,
                104,
                PixelKarte(
                  s: s,
                  w: 116,
                  h: 104,
                  child: Padding(
                    padding: EdgeInsets.all(8 * s),
                    child: Column(
                      children: [
                        Expanded(
                          child: buehnenText(
                            'Danke fürs\nTräumen!',
                            s,
                            size: 1.0,
                            dunkel: true,
                          ),
                        ),
                        SizedBox(
                          height: 18 * s,
                          child: Semantics(
                            label: '${widget.mutSterne} Mut-Sterne',
                            excludeSemantics: true,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                MutStern(s: s),
                                SizedBox(width: 4 * s),
                                buehnenText(
                                  '${widget.mutSterne}',
                                  s,
                                  size: 1.4,
                                  dunkel: true,
                                  nurEinZeile: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Testrunde 1 (B1): Die dekorative Szene lag über der
              // Mut-Sterne-Zeile und hat die Zahl verdeckt. Sie entfällt, damit
              // die Sterne sichtbar bleiben.
              m.at(
                6,
                buehneH - 34,
                116,
                26,
                KinderKnopf(
                  key: const ValueKey('abspann-mutbuch'),
                  s: s,
                  label: 'Mut-Buch',
                  onTap: () {
                    Sfx.play(Sound.tap);
                    game.abspannBeenden();
                  },
                ),
              ),
              // Spec 6.2: Lautsprecher auch auf der Schlusskarte, in der Karte
              // unten links.
              vorleseKnopfAn(
                m,
                _sage,
                y: 66 + 104 - 8 - vorleseKnopfGroesse(s),
              ),
            ];
          }
          return [
            m.at(
              0,
              14,
              128,
              150,
              SzenenBild(
                s: s,
                w: 128,
                h: 150,
                malen: (g, w, h, t) => zeichneAbspannBild(
                  g,
                  w,
                  h,
                  _bild,
                  t,
                  begleiter: game.begleiter,
                  figur: game.figur,
                  haarfarbe: game.haarfarbe,
                  items: game.getragen,
                  kasten: game.kasten,
                ),
              ),
            ),
            m.at(
              8,
              176,
              112,
              44,
              PixelKarte(
                s: s,
                w: 112,
                h: 44,
                child: Padding(
                  padding: EdgeInsets.all(6 * s),
                  child: buehnenText(
                    storyText(abspannTexte[_bild]),
                    s,
                    size: 0.8,
                    dunkel: true,
                  ),
                ),
              ),
            ),
            m.at(
              31,
              222,
              66,
              8,
              _SchrittPunkte(s: s, bild: _bild, von: abspannTexte.length),
            ),
            weiterKnopfAn(m, onTap: _weiter),
            vorleseKnopfAn(m, _sage),
          ];
        },
      ),
    );
  }
}
