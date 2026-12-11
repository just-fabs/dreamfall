// Schatzkästchen im Mut-Buch (ux-spec 8.5.5, A8b, Mockup b2): Grummel mit
// allen getragenen Items oben, darunter alle gesammelten Items als Raster
// (4 Spalten, Zelle 26 × 26, Abstand 2). Tippen zieht ein Item an oder aus
// (Spielzeug, Entscheidung D9), Grummel antippen macht seinen Laut (8.6).

import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart' show Begleiter;
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flutter/material.dart';

/// Zelle des Rasters: Kantenlänge und Abstand in Bühnen-Pixeln (8.5.5).
const schatzZelle = 26.0;
const schatzAbstand = 2.0;
const schatzSpalten = 4;

/// Position des Nachtlicht-Platzes: die 16. Zelle der ersten Reise.
const schatzNachtlichtPlatz = 15;

/// Größe des Kästchens ohne Scrollen (erste Reise).
const schatzGrundGroesse = 16;

/// Höchste Zahl an Items (28 + Nachtlicht).
const schatzMaxGroesse = 29;

enum SchatzZellenArt { item, silhouette, leer }

/// Eine Zelle des Rasters.
class SchatzZellenInhalt {
  const SchatzZellenInhalt(this.art, [this.item]);

  final SchatzZellenArt art;
  final Item? item;
}

/// Gesamtzahl der Zellen: 16, ab dem 17. Item 29 (zweite Reise).
int schatzGroesse(int anzahlItems) =>
    anzahlItems > schatzGrundGroesse ? schatzMaxGroesse : schatzGrundGroesse;

/// Die Zellen in Reihenfolge des Erhalts. Fehlt das Nachtlicht noch, zeigt
/// die letzte Zelle der ersten Reise seine graue Silhouette (8.5.5).
List<SchatzZellenInhalt> schatzZellen(List<String> items) {
  final n = schatzGroesse(items.length);
  final nachtlichtFehlt = !items.contains(nachtlichtId);
  return [
    for (var i = 0; i < n; i++)
      if (i < items.length && itemMitId(items[i]) != null)
        SchatzZellenInhalt(SchatzZellenArt.item, itemMitId(items[i]))
      else if (i == schatzNachtlichtPlatz && nachtlichtFehlt)
        const SchatzZellenInhalt(SchatzZellenArt.silhouette)
      else
        const SchatzZellenInhalt(SchatzZellenArt.leer),
  ];
}

/// Grummel in der Mitte des Kopfbereichs (Bühnen-Pixel), Radius 24 (LOD L).
const _grummelX = 64, _grummelY = 58, _grummelR = 24;

class SchatzkaestchenScreen extends StatefulWidget {
  const SchatzkaestchenScreen({
    super.key,
    required this.profil,
    required this.onUmschalten,
    required this.onWeiter,
    required this.onZurueck,
  });

  final Profil profil;

  /// Ein Item wurde getippt: anziehen bzw. ausziehen (speichert sofort).
  final void Function(String itemId) onUmschalten;
  final VoidCallback onWeiter;
  final VoidCallback onZurueck;

  @override
  State<SchatzkaestchenScreen> createState() => _SchatzkaestchenScreenState();
}

class _SchatzkaestchenScreenState extends State<SchatzkaestchenScreen>
    with SingleTickerProviderStateMixin {
  /// Die Anzieh-Bewegung dauert 1 s (Gag verkürzt, 8.5.5).
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
    value: 1,
  );

  ItemSlot? _slot;
  bool _an = false;

  Profil get profil => widget.profil;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _umschalten(Item item) {
    final trug = profil.getragen[item.slot] == item.id;
    Sfx.play(trug ? Sound.tap : Sound.pling);
    widget.onUmschalten(item.id);
    setState(() {
      _slot = item.slot;
      _an = !trug;
    });
    if (!animationenAus) _anim.forward(from: 0);
  }

  /// Grummel antippen (8.6.3): ein Laut aus dem Pool seiner Stufe, kleiner
  /// Hüpfer.
  void _grummelTippen() {
    Figuren.sounds.grummelAntippen(profil.grummelStufe);
    _slot = null;
    if (!animationenAus) _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final leer = profil.items.isEmpty;
    final id = leer ? VoiceLine.schatzLeer : VoiceLine.schatzTitel;
    // `schatz_titel` einmal je Besuch (8.9.1), `schatz_leer` bei 0 Items.
    return AutoVorlesen(
      key: ValueKey(id),
      sprechen: () => Sprache.sage(id),
      child: _buehne(id, leer),
    );
  }

  Widget _buehne(String id, bool leer) => Buehne(
    kinder: true,
    builder: (context, m) {
      final s = m.s;
      final vk = vorleseKnopfGroesse(s);
      final knopf = max(18.0, mindestTreffer(s));
      final zellen = schatzZellen(profil.items);
      final gesamt = zellen.length;
      return [
        m.at(8, 6, 94, 15, Banderole(s: s, text: 'Schatzkästchen')),
        m.at(
          122 - knopf,
          3,
          knopf,
          knopf,
          KinderKnopf(
            key: const ValueKey('schatz-zurueck'),
            s: s,
            label: 'Zurück',
            semantik: 'Zurück zum Mut-Buch',
            symbol: arrowLeft,
            hell: true,
            w: knopf,
            h: knopf,
            onTap: widget.onZurueck,
          ),
        ),
        // Grummel mit allen getragenen Items; antippbar (8.6).
        m.at(
          22,
          20,
          74,
          72,
          FokusKnopf(
            s: s,
            label: 'Grummel, tippen für einen Laut',
            onTap: _grummelTippen,
            builder: (context, fokus, gedrueckt) => AnimatedBuilder(
              animation: _anim,
              builder: (context, _) => RepaintBoundary(
                key: const ValueKey('schatz-grummel-bild'),
                child: CustomPaint(
                key: const ValueKey('schatz-grummel'),
                painter: _GrummelPainter(
                  s: s,
                  stufe: profil.grummelStufe,
                  getragen: profil.getragen,
                  begleiter: profil.begleiter,
                  v: _anim.value,
                  slot: _slot,
                  an: _an,
                ),
              ),
              ),
            ),
          ),
        ),
        m.at(
          6,
          92,
          116,
          10,
          buehnenText(
            '${profil.items.length} von ${schatzGroesse(profil.items.length)}',
            s,
            nurEinZeile: true,
          ),
        ),
        // Pergament-Karte mit dem Raster (4, 104, 120, 124).
        m.at(
          4,
          104,
          120,
          124,
          PixelKarte(
            s: s,
            w: 120,
            h: 124,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                5 * s,
                (gesamt > 16 ? 3 : 7) * s,
                5 * s,
                (gesamt > 16 ? 3 : 7) * s,
              ),
              child: _raster(s, zellen),
            ),
          ),
        ),
        if (leer)
          // Leer (0 Items): die Sprechzeile steht auch als Text im Kästchen,
          // auf einer eigenen Karte über den gestrichelten Zellen.
          m.at(
            12,
            132,
            104,
            44,
            IgnorePointer(
              child: PixelKarte(
                key: const ValueKey('schatz-leer-text'),
                s: s,
                w: 104,
                h: 44,
                child: Padding(
                  padding: EdgeInsets.all(5 * s),
                  child: buehnenText(
                    voiceLineText[id] ?? '',
                    s,
                    size: 0.8,
                    dunkel: true,
                  ),
                ),
              ),
            ),
          ),
        m.at(
          6,
          buehneH - 30,
          90,
          26,
          KinderKnopf(
            key: const ValueKey('schatz-weiter'),
            s: s,
            label: 'Weiter träumen',
            onTap: widget.onWeiter,
          ),
        ),
        vorleseKnopfAn(
          m,
          () => Sprache.sage(id),
          x: 122 - vk,
          y: buehneH - 30 + max(0, 26 - vk) / 2,
        ),
      ];
    },
  );

  Widget _raster(double s, List<SchatzZellenInhalt> zellen) {
    final zeilen = (zellen.length / schatzSpalten).ceil();
    return SingleChildScrollView(
      key: const ValueKey('schatz-raster'),
      physics: zeilen > 4
          ? const ClampingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      child: Column(
        children: [
          for (var z = 0; z < zeilen; z++)
            Padding(
              padding: EdgeInsets.only(
                bottom: z < zeilen - 1 ? schatzAbstand * s : 0,
              ),
              child: Row(
                children: [
                  for (var c = 0; c < schatzSpalten; c++) ...[
                    if (c > 0) SizedBox(width: schatzAbstand * s),
                    if (z * schatzSpalten + c < zellen.length)
                      _zelle(s, zellen[z * schatzSpalten + c])
                    else
                      SizedBox(width: schatzZelle * s, height: schatzZelle * s),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _zelle(double s, SchatzZellenInhalt z) {
    final kante = schatzZelle * s;
    final item = z.item;
    if (z.art != SchatzZellenArt.item || item == null) {
      return SizedBox(
        width: kante,
        height: kante,
        child: ExcludeSemantics(
          child: CustomPaint(
            key: ValueKey(
              z.art == SchatzZellenArt.silhouette
                  ? 'schatz-silhouette'
                  : 'schatz-zelle-leer',
            ),
            painter: _ZellenPainter(s: s, art: z.art),
          ),
        ),
      );
    }
    final traegt = profil.getragen[item.slot] == item.id;
    return SizedBox(
      width: kante,
      height: kante,
      child: FokusKnopf(
        s: s,
        label:
            '${item.name}, ${item.slot.anzeige}, '
            '${traegt ? 'wird getragen' : 'nicht getragen'}',
        onTap: () => _umschalten(item),
        builder: (context, fokus, gedrueckt) => CustomPaint(
          key: ValueKey('schatz-zelle-${item.id}'),
          painter: _ZellenPainter(
            s: s,
            art: SchatzZellenArt.item,
            item: item,
            getragen: traegt,
            fokus: fokus,
            gedrueckt: gedrueckt,
          ),
        ),
      ),
    );
  }
}

/// Grummel in Stufe [stufe] mit [getragen]; beim Umschalten ein kleiner
/// Hüpfer mit Funkeln am Slot (Gag verkürzt auf 1 s).
class _GrummelPainter extends CustomPainter {
  _GrummelPainter({
    required this.s,
    required this.stufe,
    required this.getragen,
    required this.begleiter,
    required this.v,
    required this.slot,
    required this.an,
  });

  final double s;
  final int stufe;
  final Map<ItemSlot, String> getragen;
  final Begleiter begleiter;
  final double v;
  final ItemSlot? slot;
  final bool an;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Ursprung der Fläche ist (22, 20) auf der Bühne.
    canvas.scale(s);
    canvas.translate(-22, -20);
    final g = Px(canvas);
    final laeuft = v < 1;
    final hop = laeuft ? (sin(v * pi) * 4).round() : 0;
    final t = laeuft ? v : 0.0;
    drawGrummelStufe(
      g,
      _grummelX,
      _grummelY - hop,
      _grummelR,
      stufe,
      t,
      begleiter: begleiter,
      items: getragen,
    );
    final sl = slot;
    if (laeuft && an && sl != null) {
      final anker = grummelAnker(
        _grummelX,
        _grummelY - hop,
        _grummelR,
        stufe,
      )[GrummelSlot.values.byName(sl.name)];
      if (anker != null) {
        for (var k = 0; k < 4; k++) {
          final a = v * 5 + k * pi / 2;
          sparkle(
            g,
            (anker.dx + cos(a) * 10).round(),
            (anker.dy + sin(a) * 8).round(),
            k.isEven,
          );
        }
      }
    }
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GrummelPainter old) =>
      old.v != v ||
      old.s != s ||
      old.stufe != stufe ||
      old.begleiter != begleiter ||
      old.slot != slot ||
      old.an != an ||
      !_gleich(old.getragen, getragen);
}

bool _gleich(Map<ItemSlot, String> a, Map<ItemSlot, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// Eine Zelle: leer (gestrichelt grau), Nachtlicht-Silhouette oder Item
/// (Pergament-Kachel; getragen = Goldrahmen 2 px + Häkchen-Ecke, damit die
/// Information nie nur an der Farbe hängt).
class _ZellenPainter extends CustomPainter {
  _ZellenPainter({
    required this.s,
    required this.art,
    this.item,
    this.getragen = false,
    this.fokus = false,
    this.gedrueckt = false,
  });

  final double s;
  final SchatzZellenArt art;
  final Item? item;
  final bool getragen;
  final bool fokus;
  final bool gedrueckt;

  static const _k = 26;

  void _gestrichelt(Px g, Color c) {
    for (var x = 1; x < _k - 2; x += 4) {
      g.rect(x, 0, 2, 1, c);
      g.rect(x, _k - 1, 2, 1, c);
    }
    for (var y = 1; y < _k - 2; y += 4) {
      g.rect(0, y, 1, 2, c);
      g.rect(_k - 1, y, 1, 2, c);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    final grau = hex('#8f857a');
    final silhouetteFarbe = hex('#b9b0a2');
    switch (art) {
      case SchatzZellenArt.leer:
        _gestrichelt(g, grau);
      case SchatzZellenArt.silhouette:
        _gestrichelt(g, grau);
        final sp = itemSprites(nachtlichtId);
        if (sp != null) {
          final rows = sp.grossRows;
          final w = rows.first.length, h = rows.length;
          final x0 = (_k - w) ~/ 2, y0 = (_k - h) ~/ 2;
          for (var y = 0; y < h; y++) {
            for (var x = 0; x < w; x++) {
              if (rows[y][x] != '.') g.px(x0 + x, y0 + y, silhouetteFarbe);
            }
          }
        }
      case SchatzZellenArt.item:
        _item(g);
    }
    g.flush();
    canvas.restore();
  }

  void _item(Px g) {
    final braun = hex('#b07a48'), dunkel = hex('#74492a');
    if (getragen) {
      g.rect(0, 0, _k, _k, dunkel);
      g.rect(1, 1, _k - 2, _k - 2, goldC);
      g.rect(3, 3, _k - 6, _k - 6, dunkel);
      g.rect(4, 4, _k - 8, _k - 8, parchDC);
    } else {
      g.rect(0, 0, _k, _k, braun);
      g.rect(1, 1, _k - 2, _k - 2, parchDC);
    }
    final sp = itemSprites(item?.id);
    if (sp != null) {
      final b = sp.gross;
      final dy = gedrueckt ? 1 : 0;
      g.image(b.image, (_k - b.width) ~/ 2, (_k - b.height) ~/ 2 + dy);
    }
    if (getragen) {
      // Häkchen-Ecke oben rechts (7 × 7).
      g.rect(_k - 8, 0, 8, 8, dunkel);
      g.rect(_k - 7, 1, 6, 6, goldC);
      for (final p in const [
        [_k - 6, 4],
        [_k - 5, 5],
        [_k - 4, 4],
        [_k - 3, 3],
        [_k - 2, 2],
      ]) {
        g.px(p[0], p[1], inkC);
      }
    }
    if (fokus) {
      final w = hex('#ffffff');
      g.rect(0, 0, _k, 1, w);
      g.rect(0, _k - 1, _k, 1, w);
      g.rect(0, 0, 1, _k, w);
      g.rect(_k - 1, 0, 1, _k, w);
    }
  }

  @override
  bool shouldRepaint(_ZellenPainter old) =>
      old.s != s ||
      old.art != art ||
      old.item != item ||
      old.getragen != getragen ||
      old.fokus != fokus ||
      old.gedrueckt != gedrueckt;
}

/// Das kleine Truhen-Symbol (14 × 12) für den Grummel-Kasten im Mut-Buch.
void zeichneTruhe(Px g, int x, int y) {
  final ink = hex('#2b1c12'), holz = hex('#c99257'), dunkel = hex('#8a5a32');
  g.rect(x, y + 5, 14, 7, ink);
  g.rect(x + 1, y + 6, 12, 5, holz);
  g.rect(x + 1, y + 9, 12, 1, dunkel);
  g.rect(x, y + 1, 14, 4, ink);
  g.rect(x + 1, y + 2, 12, 2, dunkel);
  g.rect(x + 6, y + 5, 2, 4, goldC);
}
