// Item wählen (ux-spec 8.5.4, Mockup b1): „Ein Geschenk!“, drei Symbol-
// Kacheln, darunter Grummel mit seinen bisherigen Items. Ein Tipp wählt;
// dann läuft die Animation „Grummel setzt es auf“ (2,5 s, Gag je Slot), ein
// ersetztes Item hüpft ins Schatzkästchen, danach erscheint „Weiter“.

import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/grummel_items.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart' show Begleiter;
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:dreamfall/ui/weiter_knopf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Dauer der Aufsetz-Animation in Sekunden (8.5.4).
const aufsetzDauer = 2.5;

/// Der Flug der Karte zu Grummel dauert 400 ms (8.5.4 Schritt 1).
const aufsetzFlug = 0.4;

/// Ab hier sitzt das Item (Ende des Gags, Funkeln beginnt).
const aufsetzLandung = 0.9;

/// Maße der Karten in Bühnen-Pixeln (Spec 8.5.4): 116 × 44, Abstand 4.
const kartenX = 6.0;
const kartenY = 58.0;
const kartenB = 116.0;
const kartenH = 44.0;
const kartenRaster = 48.0;

/// Grummel vor der Wahl (r 13, unten) und danach (r 24, Mitte).
const _vorX = 64, _vorY = 222, _vorR = 13;
const _nachX = 64, _nachY = 100, _nachR = 24;

/// Das Schatzkästchen-Symbol (16 × 12) unten rechts.
const _truheX = 100, _truheY = 208;

class EndeAuswahlScreen extends StatefulWidget {
  const EndeAuswahlScreen({super.key, required this.game});

  final DreamfallGame game;

  @override
  State<EndeAuswahlScreen> createState() => _EndeAuswahlScreenState();
}

class _EndeAuswahlScreenState extends State<EndeAuswahlScreen>
    with AutoSprechen<EndeAuswahlScreen>, SingleTickerProviderStateMixin {
  Item? _gewaehlt;
  int _kartenIndex = 0;

  /// Was Grummel vor der Wahl trug und welches Item dadurch ersetzt wird.
  Map<ItemSlot, String> _vorher = const {};
  Item? _ersetzt;

  bool _weiterSichtbar = false;
  bool _gesetzt = false;
  Timer? _stimme, _weiter, _landung;

  final _zeit = ValueNotifier<double>(0);
  Ticker? _ticker;
  double _start = 0;

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: ohne Animationen ruht Grummel (kein Blinzeln, kein Flug).
    if (!animationenAus) {
      _ticker = createTicker((d) => _zeit.value = d.inMicroseconds / 1e6)
        ..start();
    }
    autoSprechen(_sageAuswahl);
  }

  /// Name-Baustein → Titel → die drei Karten-Namen (8.9.4).
  void _sageAuswahl() => Sprache.sageItemTitel(
    widget.game.albtraumName,
    labelIds: [
      for (final i in widget.game.levelEnde?.angebot ?? const <Item>[])
        ?i.sprechId,
    ],
  );

  /// Zeile nach dem Aufsetzen: bei Ersatz erst `item_ersetzt`, dann
  /// `item_<slot>` (8.5.4 Schritt 3/4).
  void _sageReaktion() {
    final item = _gewaehlt;
    if (item == null) return;
    if (_ersetzt != null) {
      Sprache.sageKette(
        [VoiceLine.itemErsetzt, item.slot.sprechId],
        pausenMs: const [300],
      );
    } else {
      Sprache.sage(item.slot.sprechId);
    }
  }

  @override
  void dispose() {
    _stimme?.cancel();
    _weiter?.cancel();
    _landung?.cancel();
    _ticker?.dispose();
    _zeit.dispose();
    super.dispose();
  }

  void _waehle(int index, Item item) {
    // Weitere Tipps während der Animation werden ignoriert (8.5.4).
    if (_gewaehlt != null) return;
    // Ein Tipp auf eine Karte bricht die Kette ab (6.2), auch die wartende.
    autoAbbrechen();
    Sprache.stopp();
    Sfx.play(Sound.tap);
    final game = widget.game;
    _vorher = Map.of(game.getragen);
    final alt = _vorher[item.slot];
    _ersetzt = alt == null || alt == item.id ? null : itemMitId(alt);
    _start = _zeit.value;
    setState(() {
      _gewaehlt = item;
      _kartenIndex = index;
    });
    game.waehleItem(item.id);
    _landung = Timer(
      Duration(milliseconds: (aufsetzLandung * 1000).round()),
      () {
        if (!mounted) return;
        // Das Item sitzt: Grummels Laut (8.6.3), Stimme hat Vorrang.
        Figuren.sounds.itemBekommen(
          item.slot,
          game.levelGrummelStufe,
          begleiter: game.begleiter,
        );
        setState(() => _gesetzt = true);
      },
    );
    _stimme = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) _sageReaktion();
    });
    _weiter = Timer(
      Duration(milliseconds: (aufsetzDauer * 1000).round()),
      () {
        if (mounted) setState(() => _weiterSichtbar = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final angebot = game.levelEnde?.angebot ?? const <Item>[];
    final titel = storyText('item_titel').replaceAll('{N}', game.albtraumName);
    final gewaehlt = _gewaehlt;
    return Buehne(
      kinder: true,
      builder: (context, m) {
        final s = m.s;
        return [
          // Hintergrund-Szene: Grummel (vor und nach der Wahl)
          m.at(
            0,
            0,
            buehneB,
            buehneH,
            ValueListenableBuilder<double>(
              valueListenable: _zeit,
              builder: (context, t, _) => CustomPaint(
                key: const ValueKey('ende-grummel'),
                painter: _AuswahlPainter(
                  s: s,
                  t: t,
                  stufe: game.levelGrummelStufe,
                  begleiter: game.begleiter,
                  getragen: gewaehlt == null ? game.getragen : _vorher,
                  gewaehlt: gewaehlt,
                  ersetzt: _ersetzt,
                  kartenIndex: _kartenIndex,
                  phase: gewaehlt == null
                      ? null
                      : (animationenAus ? 99 : t - _start),
                ),
              ),
            ),
          ),
          m.at(8, 8, 112, 15, Banderole(s: s, text: 'Ein Geschenk!')),
          if (gewaehlt == null) ...[
            m.at(4, 28, 120, 26, buehnenText(titel, s, size: 0.8)),
            vorleseKnopfAn(m, _sageAuswahl),
            for (var i = 0; i < angebot.length; i++)
              m.at(
                kartenX,
                kartenY + i * kartenRaster,
                kartenB,
                kartenH,
                _ItemKarte(
                  key: ValueKey('ende-karte-$i'),
                  s: s,
                  item: angebot[i],
                  onTap: () => _waehle(i, angebot[i]),
                ),
              ),
          ] else ...[
            vorleseKnopfAn(m, _sageReaktion),
            if (_gesetzt || animationenAus)
              m.at(
                kartenX,
                142,
                kartenB,
                _ersetzt == null ? 36 : 62,
                _Reaktion(s: s, item: gewaehlt, ersetzt: _ersetzt != null),
              ),
            if (_weiterSichtbar)
              weiterKnopfAn(
                m,
                key: const ValueKey('ende-weiter'),
                onTap: () {
                  Sfx.play(Sound.tap);
                  game.endeFertig();
                },
              ),
          ],
        ];
      },
    );
  }
}

/// Eine Karte: Symbol-Kachel (36 × 36) links, Name (2 Zeilen) und Slot
/// rechts. Die ganze Karte ist tippbar (116 × 44).
class _ItemKarte extends StatelessWidget {
  const _ItemKarte({
    super.key,
    required this.s,
    required this.item,
    required this.onTap,
  });

  final double s;
  final Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FokusKnopf(
    label: '${item.name}, ${item.slot.anzeige}',
    onTap: onTap,
    builder: (context, fokus, gedrueckt) => PixelKarte(
      s: s,
      w: kartenB,
      h: kartenH,
      gewaehlt: fokus,
      child: Padding(
        padding: EdgeInsets.fromLTRB(4 * s, 4 * s, 4 * s, 4 * s),
        child: Row(
          children: [
            SizedBox(
              width: 36 * s,
              height: 36 * s,
              child: CustomPaint(
                key: ValueKey('ende-kachel-${item.id}'),
                painter: _KachelPainter(s, spritesVon(item)),
              ),
            ),
            SizedBox(width: 4 * s),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: buehnenText(
                      item.anzeigeText,
                      s,
                      dunkel: true,
                      alignment: Alignment.centerLeft,
                      align: TextAlign.left,
                    ),
                  ),
                  SizedBox(
                    height: 8 * s,
                    child: buehnenText(
                      item.slot.anzeige,
                      s,
                      size: 0.8,
                      dunkel: true,
                      alignment: Alignment.centerLeft,
                      align: TextAlign.left,
                      nurEinZeile: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Die Pergament-Kachel mit dem Item-Master doppelt groß (scharfe Pixel).
class _KachelPainter extends CustomPainter {
  _KachelPainter(this.s, this.sprites);

  final double s;
  final ItemSprites sprites;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    g.rect(0, 0, 36, 36, hex('#b07a48'));
    g.rect(1, 1, 34, 34, parchDC);
    final b = sprites.gross;
    final x = (36 - b.width * 2) ~/ 2, y = (36 - b.height * 2) ~/ 2;
    g.image(b.image, x, y, scale: 2);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KachelPainter old) =>
      old.s != s || old.sprites != sprites;
}

/// Text nach dem Aufsetzen: `item_ersetzt` (falls ersetzt) und
/// `item_<slot>`.
class _Reaktion extends StatelessWidget {
  const _Reaktion({
    required this.s,
    required this.item,
    required this.ersetzt,
  });

  final double s;
  final Item item;
  final bool ersetzt;

  @override
  Widget build(BuildContext context) => PixelKarte(
    s: s,
    w: kartenB,
    h: ersetzt ? 62 : 36,
    child: Padding(
      padding: EdgeInsets.all(5 * s),
      child: Column(
        children: [
          if (ersetzt)
            Expanded(
              child: buehnenText(
                storyText(VoiceLine.itemErsetzt),
                s,
                size: 0.8,
                dunkel: true,
              ),
            ),
          Expanded(
            child: buehnenText(
              storyText(item.slot.sprechId),
              s,
              size: 0.8,
              dunkel: true,
            ),
          ),
        ],
      ),
    ),
  );
}

// ------------------------------------------------------------- Malerei

/// Gag-Richtung: woher das Item zu seinem Platz kommt (Bühnen-Pixel).
const aufsetzEinflug = <ItemSlot, Offset>{
  ItemSlot.kopf: Offset(0, -26),
  ItemSlot.gesicht: Offset(30, -4),
  ItemSlot.hals: Offset(-22, -18),
  ItemSlot.koerper: Offset(0, -30),
  ItemSlot.hand: Offset(30, 0),
  ItemSlot.fuesse: Offset(0, 24),
  ItemSlot.daneben: Offset(-34, 0),
};

/// Grummels Bewegung nach dem Aufsetzen (Gag je Slot, vereinfacht): Versatz
/// in Pixeln [phase] Sekunden nach dem Start.
Offset aufsetzWackeln(ItemSlot slot, double phase) {
  final n = phase - aufsetzLandung;
  if (n < 0 || n > 0.7) return Offset.zero;
  final k = sin(n * 2 * pi / 0.35);
  return switch (slot) {
    ItemSlot.kopf => Offset(0, n < 0.5 ? -1 : 0), // Kinn hoch
    ItemSlot.gesicht => Offset.zero,
    ItemSlot.hals => Offset(k.round().toDouble(), 0), // Bimmel-Wackeln
    ItemSlot.koerper => Offset((k * 2).round().toDouble(), 0), // wankt
    ItemSlot.hand => Offset(0, n < 0.5 ? -1 : 0),
    ItemSlot.fuesse => Offset(0, k > 0 ? -2 : 0), // stampft
    ItemSlot.daneben => Offset(n < 0.5 ? 1 : 0, 0), // lehnt sich hin
  };
}

class _AuswahlPainter extends CustomPainter {
  _AuswahlPainter({
    required this.s,
    required this.t,
    required this.stufe,
    required this.begleiter,
    required this.getragen,
    required this.gewaehlt,
    required this.ersetzt,
    required this.kartenIndex,
    required this.phase,
  });

  final double s;
  final double t;
  final int stufe;
  final Begleiter begleiter;
  final Map<ItemSlot, String> getragen;
  final Item? gewaehlt;
  final Item? ersetzt;
  final int kartenIndex;

  /// Sekunden seit der Wahl; `null` vor der Wahl, ≥ [aufsetzDauer] = fertig.
  final double? phase;

  static double _glatt(double u) => u * u * (3 - 2 * u);

  /// Auf 0–1 begrenzen.
  static double _k(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    final p = phase;
    final item = gewaehlt;
    if (p == null || item == null) {
      _vorDerWahl(g);
    } else {
      _nachDerWahl(g, p, item);
    }
    g.flush();
    canvas.restore();
  }

  void _wolkenboden(Px g, int cx, int y, int breite) {
    final hell = hex('#eef3fc'), mitte = hex('#dbe4f4'), dunkel = hex('#bfcbe3');
    g.rect(cx - breite ~/ 2, y, breite, 3, hell);
    g.rect(cx - breite ~/ 2 + 3, y + 3, breite - 6, 2, mitte);
    g.rect(cx - breite ~/ 2 + 8, y + 5, breite - 16, 1, dunkel);
  }

  void _vorDerWahl(Px g) {
    _wolkenboden(g, _vorX, _vorY + 11, 56);
    drawGrummelStufe(
      g,
      _vorX,
      _vorY,
      _vorR,
      stufe,
      t,
      begleiter: begleiter,
      items: getragen,
    );
  }

  void _nachDerWahl(Px g, double p, Item item) {
    final slot = item.slot;
    final sp = spritesVon(item);
    final u = _glatt(_k(p / aufsetzFlug));
    final r = (_vorR + (_nachR - _vorR) * u).round();
    final cx = (_vorX + (_nachX - _vorX) * u).round();
    final cy = (_vorY + (_nachY - _vorY) * u).round();
    final w = aufsetzWackeln(slot, p);
    final gesetzt = p >= aufsetzLandung;
    final traegt = gesetzt ? {...getragen, slot: item.id} : getragen;

    _wolkenboden(g, cx, cy + (r * 0.72).round() + 8, 56 + (r - _vorR) * 2);
    var dy = w.dy.round();
    // Zum Schluss zeigt sich Grummel: zwei Hüpfer, dazu Herzchen.
    final h = p - 1.3;
    if (h > 0 && h < 1.2) dy -= (sin(h * 2 * pi / 0.6).abs() * 3).round();
    final gx = cx + w.dx.round(), gy = cy + dy;
    drawGrummelStufe(
      g,
      gx,
      gy,
      r,
      stufe,
      t,
      begleiter: begleiter,
      items: traegt,
    );

    final ziel = _ziel(sp, slot, GrummelMass(_nachX, _nachY, _nachR, stufe));

    // Schatzkästchen unten rechts, wenn ein Item ersetzt wird.
    final alt = ersetzt;
    if (alt != null && p >= aufsetzFlug) {
      _truhe(g, _truheX, _truheY, hoch: p >= 1.5 && p < 1.65);
    }

    if (!gesetzt) {
      _fliegendes(g, sp, p, ziel, slot);
    } else {
      // Funkeln um den neuen Platz
      if (p < 1.8) {
        final an = (p * 8).floor().isEven;
        final mx = ziel.dx + sp.gross.width / 2, my = ziel.dy + sp.gross.height / 2;
        sparkle(g, mx - 9, my - 6, an);
        sparkle(g, mx + 9, my - 4, !an);
        sparkle(g, mx - 3, my + 8, an);
      }
      // Das alte Item hüpft ins Kästchen.
      if (alt != null && p < 1.5) {
        final a = spritesVon(alt).gross;
        final v = _glatt(_k((p - aufsetzLandung) / 0.6));
        final x0 = ziel.dx, y0 = ziel.dy;
        final x1 = _truheX + 8 - a.width / 2, y1 = _truheY - 2 - a.height / 2;
        final x = x0 + (x1 - x0) * v;
        final y = y0 + (y1 - y0) * v - sin(v * pi) * 22;
        g.image(a.image, x, y);
      }
      // Herzchen steigen auf.
      if (h > 0 && h < 1.2) {
        for (var i = 0; i < 3; i++) {
          final f = _k((h - i * 0.2) / 0.9);
          if (f <= 0 || f >= 1) continue;
          glyph(
            g,
            heart,
            (cx - 14 + i * 12).toDouble(),
            cy - r - 4 - f * 18,
            '#e0605a',
          );
        }
      }
    }
  }

  /// Linke obere Ecke des Masters an seinem Platz (nach dem Aufsetzen).
  Offset _ziel(ItemSprites sp, ItemSlot slot, GrummelMass m) {
    final b = sp.gross;
    switch (slot) {
      case ItemSlot.gesicht:
        return Offset(m.cx - b.width / 2, m.ey - b.height / 2);
      case ItemSlot.koerper:
        if (sp.id == 'rucksack' || sp.id == 'feenfluegel') {
          return itemPlatz(slot, b, m);
        }
        return Offset(
          m.cx - b.width / 2,
          m.cy + (m.rr * 0.35).round() - b.height / 2,
        );
      case ItemSlot.fuesse:
        return Offset(m.cx - b.width / 2, m.cy + (m.rr * 0.72).round() - 2);
      default:
        return itemPlatz(
          slot,
          b,
          m,
          schwebt: sp.schwebt,
          t: 0,
          griff: sp.griffFuer(b),
        );
    }
  }

  /// Die Karte schrumpft zum Symbol und fliegt im Bogen zu Grummel
  /// (400 ms), dann kommt sie je nach Slot an ihren Platz.
  void _fliegendes(Px g, ItemSprites sp, double p, Offset ziel, ItemSlot slot) {
    final b = sp.gross;
    final ein = aufsetzEinflug[slot]!;
    final wege = Offset(ziel.dx + ein.dx, ziel.dy + ein.dy);
    // Start: Mitte der Kachel auf der gewählten Karte
    final sx = kartenX + 4 + 18.0;
    final sy = kartenY + kartenIndex * kartenRaster + 4 + 18.0;
    double x, y, k;
    if (p < aufsetzFlug) {
      final u = _glatt(p / aufsetzFlug);
      k = 2 - u;
      final x0 = sx - b.width * 2 / 2, y0 = sy - b.height * 2 / 2;
      x = x0 + (wege.dx - x0) * u;
      y = y0 + (wege.dy - y0) * u - sin(u * pi) * 18;
    } else {
      final v = _k((p - aufsetzFlug) / (aufsetzLandung - aufsetzFlug));
      k = 1;
      final e = _glatt(v);
      x = wege.dx + (ziel.dx - wege.dx) * e;
      y = wege.dy + (ziel.dy - wege.dy) * e;
      // kleiner Aufpraller bei Kopf und Körper („Bong“, „plumps“)
      if ((slot == ItemSlot.kopf || slot == ItemSlot.koerper) && v > 0.7) {
        y -= (sin((v - 0.7) / 0.3 * pi) * 3).round();
      }
    }
    g.image(b.image, x, y, scale: k);
  }

  void _truhe(Px g, int x, int y, {required bool hoch}) {
    final ink = hex('#2b1c12'), holz = hex('#c99257'), dunkel = hex('#8a5a32');
    final gold = hex('#ffd25e');
    final lift = hoch ? 1 : 0;
    g.rect(x, y + 5 - lift, 16, 7, ink);
    g.rect(x + 1, y + 6 - lift, 14, 5, holz);
    g.rect(x + 1, y + 9 - lift, 14, 1, dunkel);
    g.rect(x, y + 1 - lift, 16, 4, ink);
    g.rect(x + 1, y + 2 - lift, 14, 2, dunkel);
    g.rect(x + 7, y + 5 - lift, 2, 4, gold);
  }

  @override
  bool shouldRepaint(_AuswahlPainter old) => true;
}
