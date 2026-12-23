// Kinder-Screens der Profile: A1 Profilauswahl, A2 Weiterspielen, A4c
// Übergabe, A8 Mut-Buch, A9 Pause-Karte (ux-spec Abschnitt 3).

import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/auto_vorlesen.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/schatzkaestchen.dart'
    show schatzGroesse, zeichneTruhe;
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flutter/material.dart';

/// Grummel-Stufe 0–8 aus dem Profil → Sprite (ux-spec 4.2).
/// Die Bilder zeigen die Stufe direkt, keine Zusammenfassung mehr.
int grummelSprite(int stufe) => stufe.clamp(0, 8);

/// Name der letzten Veränderung für den Mut-Buch-Kasten (ux-spec 4.2).
String grummelVeraenderung(int stufe) => const [
  'Noch ein\nSchatten',
  'Rundes\nLächeln',
  'Eine\nSchleife!',
  'Er winkt!',
  'Freundliche\nAugen',
  'Hält\nHändchen',
  'Zipfelmütze!',
  'Sternenstaub!',
  'Traumwächter!',
][stufe.clamp(0, 8)];

/// Grummel (optional schlafend in der Nebelpfütze) als Bild.
class GrummelBild extends StatelessWidget {
  const GrummelBild({
    super.key,
    required this.s,
    required this.b,
    required this.h,
    required this.radius,
    this.stufe = 0,
    this.schlaeft = false,
    this.pfuetze = false,
    this.items = const {},
  });

  final double s;
  final double b;
  final double h;
  final int radius;

  /// Getragene Items (ux-spec 8.5.1); je nach [radius] sind alle Slots, vier
  /// oder nur der Kopf zu sehen.
  final Map<ItemSlot, String> items;

  /// Entwicklungsstufe 0–8 (ux-spec 4.2).
  final int stufe;
  final bool schlaeft;
  final bool pfuetze;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: b * s,
    height: h * s,
    child: CustomPaint(painter: _GrummelPainter(this)),
  );
}

class _GrummelPainter extends CustomPainter {
  _GrummelPainter(this.w);

  final GrummelBild w;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(w.s);
    final g = Px(canvas);
    final cx = (w.b / 2).floor();
    final cy = (w.h / 2).floor() - (w.pfuetze ? 2 : 0);
    drawGrummelStufe(
      g,
      cx,
      cy,
      w.radius,
      w.stufe,
      1.0,
      sleeping: w.schlaeft,
      items: w.items,
    );
    if (w.pfuetze) {
      fogPuddle(
        g,
        cx.toDouble(),
        (cy + w.radius - 3).toDouble(),
        w.b / 2 - 4,
        phase: nebelRosa,
      );
    }
    if (w.schlaeft) drawZ(g, cx + w.radius, cy - w.radius, true);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GrummelPainter old) =>
      old.w.stufe != w.stufe ||
      old.w.schlaeft != w.schlaeft ||
      old.w.radius != w.radius ||
      !_gleicheItems(old.w.items, w.items);
}

bool _gleicheItems(Map<ItemSlot, String> a, Map<ItemSlot, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// 8 × 8 Mini-Grummel als Bild (HUD, Übersichten, Mut-Buch).
class MiniGrummel extends StatelessWidget {
  const MiniGrummel({
    super.key,
    required this.s,
    required this.stufe,
    this.skala = 1,
  });

  final double s;

  /// Entwicklungsstufe 0–8 (ux-spec 4.2).
  final int stufe;
  final double skala;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 10 * skala * s,
    height: 9 * skala * s,
    child: CustomPaint(painter: _MiniGrummelPainter(s, stufe, skala)),
  );
}

class _MiniGrummelPainter extends CustomPainter {
  _MiniGrummelPainter(this.s, this.stufe, this.skala);

  final double s;
  final int stufe;
  final double skala;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s * skala);
    final g = Px(canvas);
    drawGrummelMini(g, 1, 3, stufe);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MiniGrummelPainter old) =>
      old.stufe != stufe || old.s != s || old.skala != skala;
}

// ------------------------------------------------------------------ A1

/// A1 Profilauswahl (und Willkommen, Fehler-Karte, Laden).
class ProfilAuswahlScreen extends StatelessWidget {
  const ProfilAuswahlScreen({
    super.key,
    required this.profile,
    required this.letzterSlot,
    required this.onProfil,
    required this.onNeu,
    required this.onZahnrad,
    this.datenDefekt = false,
    this.laedt = false,
    this.ladeText = false,
  });

  final List<Profil> profile;
  final int? letzterSlot;
  final ValueChanged<Profil> onProfil;
  final VoidCallback onNeu;
  final VoidCallback onZahnrad;

  /// Profil-Datei unlesbar: „Hoppla“-Karte.
  final bool datenDefekt;

  /// Daten werden noch geholt (nach 1 s mit [ladeText] ein Satz).
  final bool laedt;
  final bool ladeText;

  @override
  Widget build(BuildContext context) {
    // Spec 6.2/6.5.1: Willkommen (0 Profile) spricht `profil_leer`, sonst
    // `profil_titel` (nur einmal je App-Start von selbst). Beim Laden und im
    // Hoppla-Zustand bleibt die Stimme still.
    final String? id = laedt || datenDefekt
        ? null
        : profile.isEmpty
        ? VoiceLine.profilLeer
        : VoiceLine.profilTitel;
    final buehne = _buehne(id);
    if (id == null) return buehne;
    return AutoVorlesen(
      key: ValueKey(id),
      einmalId: id == VoiceLine.profilTitel ? id : null,
      sprechen: () => Sprache.sage(id),
      child: buehne,
    );
  }

  Widget _buehne(String? id) => Buehne(
    kinder: true,
    builder: (context, m) {
      final s = m.s;
      final schlaf = m.at(
        24,
        buehneH - 34,
        80,
        32,
        GrummelBild(
          s: s,
          b: 80,
          h: 32,
          radius: 8,
          schlaeft: true,
          pfuetze: true,
        ),
      );
      if (laedt) {
        return [
          schlaf,
          if (ladeText)
            m.at(
              6,
              120,
              116,
              12,
              buehnenText('Träume werden geholt ...', s, size: 0.8),
            ),
        ];
      }
      if (datenDefekt) {
        return [
          m.at(8, 28, 112, 15, Banderole(s: s, text: 'Hoppla')),
          m.at(
            6,
            56,
            116,
            70,
            PixelKarte(
              s: s,
              w: 116,
              h: 70,
              child: Padding(
                padding: EdgeInsets.all(8 * s),
                child: buehnenText(
                  'Etwas ist\nschiefgelaufen.\nBitte einen\nErwachsenen fragen.',
                  s,
                  size: 0.8,
                  dunkel: true,
                ),
              ),
            ),
          ),
          schlaf,
          m.at(
            6,
            buehneH - 78,
            116,
            26,
            ElternKnopf(s: s, label: 'Für Erwachsene', h: 26, onTap: onZahnrad),
          ),
        ];
      }
      if (profile.isEmpty) {
        return [
          m.at(8, 28, 112, 15, Banderole(s: s, text: 'Dreamfall')),
          m.at(
            6,
            56,
            116,
            74,
            PixelKarte(
              s: s,
              w: 116,
              h: 74,
              child: Padding(
                padding: EdgeInsets.all(8 * s),
                child: buehnenText(
                  'Hallo!\nEin Erwachsener\nrichtet das Spiel\nfür dich ein.',
                  s,
                  size: 0.8,
                  dunkel: true,
                ),
              ),
            ),
          ),
          schlaf,
          m.at(
            6,
            buehneH - 78,
            116,
            26,
            ElternKnopf(s: s, label: 'Einrichten', h: 26, onTap: onNeu),
          ),
          if (id != null) vorleseKnopfAn(m, () => Sprache.sage(id)),
        ];
      }
      return [
        m.at(8, 28, 112, 15, Banderole(s: s, text: 'Wer träumt?')),
        m.at(2, 46, 124, 10, buehnenText('Tippe auf dein Bild.', s, size: 0.8)),
        for (var i = 0; i < profile.length; i++)
          m.at(
            8,
            60.0 + i * 44,
            112,
            40,
            _ProfilKarte(
              s: s,
              profil: profile[i],
              letztes: profile[i].slot == letzterSlot,
              onTap: () => onProfil(profile[i]),
            ),
          ),
        if (profile.length < maxProfile)
          m.at(
            8,
            60.0 + profile.length * 44,
            112,
            40,
            FokusKnopf(
              label: 'Neues Profil',
              onTap: onNeu,
              builder: (context, fokus, gedrueckt) => PixelKarte(
                s: s,
                w: 112,
                h: 40,
                gestrichelt: true,
                gewaehlt: fokus,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 8 * s,
                    vertical: 14 * s,
                  ),
                  child: buehnenText(
                    '+ Neues Profil',
                    s,
                    dunkel: true,
                    nurEinZeile: true,
                  ),
                ),
              ),
            ),
          ),
        if (profile.length < 3) schlaf,
        m.at(
          106,
          6,
          18,
          18,
          KinderKnopf(
            key: const ValueKey('zahnrad'),
            s: s,
            label: 'Zahnrad',
            semantik: 'Eltern-Bereich',
            symbol: zahnradBild,
            hell: true,
            w: 18,
            h: 18,
            onTap: onZahnrad,
          ),
        ),
        if (id != null) vorleseKnopfAn(m, () => Sprache.sage(id)),
      ];
    },
  );
}

class _ProfilKarte extends StatelessWidget {
  const _ProfilKarte({
    required this.s,
    required this.profil,
    required this.letztes,
    required this.onTap,
  });

  final double s;
  final Profil profil;
  final bool letztes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FokusKnopf(
    label: 'Profil ${profil.name}, ${profil.mutSterne} Mut-Sterne',
    onTap: onTap,
    builder: (context, fokus, gedrueckt) => Transform.translate(
      offset: Offset(0, gedrueckt ? 1 * s : 0),
      child: PixelKarte(
        s: s,
        w: 112,
        h: 40,
        gewaehlt: letztes || fokus,
        child: Stack(
          children: [
            Positioned(
              left: 6 * s,
              top: 4 * s,
              child: ProfilPortrait(
                s: s,
                figur: profil.figur,
                haarfarbe: profil.haarfarbe,
                begleiter: profil.begleiter,
              ),
            ),
            Positioned(
              left: 44 * s,
              top: 8 * s,
              width: 64 * s,
              height: 10 * s,
              child: buehnenText(
                profil.name,
                s,
                dunkel: true,
                alignment: Alignment.centerLeft,
                nurEinZeile: true,
              ),
            ),
            Positioned(
              left: 44 * s,
              top: 22 * s,
              width: 64 * s,
              height: 10 * s,
              child: Row(
                children: [
                  MutStern(s: s),
                  SizedBox(width: 3 * s),
                  Expanded(
                    child: buehnenText(
                      '${profil.mutSterne}',
                      s,
                      dunkel: true,
                      alignment: Alignment.centerLeft,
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

// ------------------------------------------------------------------ A2

/// A2 Weiterspielen-Karte.
class WeiterspielenScreen extends StatefulWidget {
  const WeiterspielenScreen({
    super.key,
    required this.profil,
    required this.onWeiter,
    required this.onMutBuch,
    required this.onZurueck,
    this.onNochmalTraeumen,
    this.onNeuesGezeigt,
  });

  final Profil profil;
  final VoidCallback onWeiter;
  final VoidCallback onMutBuch;
  final VoidCallback onZurueck;

  /// „Nochmal träumen“ (4.9); nur nach dem Abspann gesetzt.
  final VoidCallback? onNochmalTraeumen;

  /// Das einmalige Wölkchen `items_neu` (8.10) wurde gezeigt bzw. war nicht
  /// nötig: Der Aufrufer setzt `neuesGezeigt`.
  final VoidCallback? onNeuesGezeigt;

  @override
  State<WeiterspielenScreen> createState() => _WeiterspielenScreenState();
}

/// Die drei Slots, die Grummel in A2 trägt (8.5.7).
const _hubSlots = {ItemSlot.kopf, ItemSlot.gesicht, ItemSlot.hand};

/// Lage des Wölkchens `items_neu` in A2 (Bühnen-px, B24): darf weder Kind
/// (24, 76, 32 × 32) noch Begleiter (74, 78, 32 × 32) noch Grummel
/// (94, 104) verdecken und endet vor der Level-Karte (y 140).
const _woelkchenX = 28.0;
const _woelkchenY = 111.0;
const _woelkchenB = 64.0;
const _woelkchenH = 28.0;

/// So lange steht das Wölkchen `items_neu` (ms) in A2.
const itemsNeuDauer = Duration(seconds: 5);

class _WeiterspielenScreenState extends State<WeiterspielenScreen> {
  Profil get profil => widget.profil;
  VoidCallback get onWeiter => widget.onWeiter;
  VoidCallback get onMutBuch => widget.onMutBuch;
  VoidCallback get onZurueck => widget.onZurueck;
  VoidCallback? get onNochmalTraeumen => widget.onNochmalTraeumen;

  /// Wölkchen `items_neu`: einmalig nach der Migration, nie bei 0 Items.
  /// Wird beim ersten Öffnen festgelegt, damit der Neuaufbau nach dem
  /// Speichern von `neuesGezeigt` es nicht sofort wieder wegnimmt.
  late bool _wolke;
  Timer? _wolkeTimer;

  bool get _fertig => profil.reiseFertig && onNochmalTraeumen != null;

  @override
  void initState() {
    super.initState();
    _wolke = !profil.neuesGezeigt && profil.items.isNotEmpty;
    if (!profil.neuesGezeigt) {
      // Gezeigt (oder bei 0 Items nicht nötig): ab jetzt `neuesGezeigt`.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onNeuesGezeigt?.call();
      });
    }
    if (_wolke) {
      _wolkeTimer = Timer(itemsNeuDauer, () {
        if (mounted) setState(() => _wolke = false);
      });
    }
  }

  @override
  void dispose() {
    _wolkeTimer?.cancel();
    super.dispose();
  }

  void _sage(String id) =>
      _wolke ? Sprache.sageKette([id, VoiceLine.itemsNeu]) : Sprache.sage(id);

  @override
  Widget build(BuildContext context) {
    // Spec 6.5.1: `profil_hub` bzw. `profil_hub_fertig`, nur einmal je
    // App-Start von selbst.
    final id = _fertig ? VoiceLine.profilHubFertig : VoiceLine.profilHub;
    return AutoVorlesen(
      key: ValueKey(id),
      einmalId: id,
      sprechen: () => _sage(id),
      child: _buehne(id),
    );
  }

  Widget _buehne(String id) => Buehne(
    kinder: true,
    builder: (context, m) {
      final s = m.s;
      final level = profil.naechstesLevel;
      final fertig = _fertig;
      final text = voiceLineText[id] ?? '';
      final vk = vorleseKnopfGroesse(s);
      return [
        m.at(8, 10, 112, 15, Banderole(s: s, text: profil.name)),
        m.at(6, 32, 116, 34, buehnenText(text, s, size: 0.8)),
        m.at(28, 118, 20, 16, SpriteBild(s: s, sprite: cloudSprite, skala: 2)),
        m.at(
          24,
          76,
          32,
          32,
          SpriteBild(
            key: const ValueKey('hub-kind'),
            s: s,
            sprite: kidSprite(profil.figur, profil.haarfarbe),
            skala: 2,
          ),
        ),
        // Begleiter antippen (8.6.3): ein Laut, 1 aus 3.
        m.at(
          74,
          78,
          32,
          32,
          GestureDetector(
            key: const ValueKey('hub-begleiter'),
            behavior: HitTestBehavior.opaque,
            onTap: () => Figuren.sounds.begleiterAntippen(profil.begleiter),
            child: SpriteBild(
              s: s,
              sprite: buddySprite(profil.begleiter),
              skala: 2,
            ),
          ),
        ),
        // Grummel in seiner aktuellen Stufe (ux-spec 4.2) mit Kopf-, Gesichts-
        // und Hand-Item (8.5.7), r 10 = mittlere Größe.
        m.at(
          94,
          104,
          32,
          34,
          // Grummel antippen (8.6.3): ein Laut aus dem Pool seiner Stufe.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Figuren.sounds.grummelAntippen(profil.grummelStufe),
            child: GrummelBild(
              key: const ValueKey('hub-grummel'),
              s: s,
              b: 32,
              h: 34,
              radius: 10,
              stufe: profil.grummelStufe,
              items: {
                for (final e in profil.getragen.entries)
                  if (_hubSlots.contains(e.key)) e.key: e.value,
              },
            ),
          ),
        ),
        m.at(
          6,
          140,
          116,
          28,
          PixelKarte(
            s: s,
            w: 116,
            h: 28,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8 * s, vertical: 4 * s),
              child: Column(
                children: [
                  Expanded(
                    child: buehnenText(
                      'Level $level',
                      s,
                      dunkel: true,
                      nurEinZeile: true,
                    ),
                  ),
                  Expanded(
                    child: buehnenText(
                      weltName(level),
                      s,
                      size: 0.8,
                      dunkel: true,
                      nurEinZeile: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        m.at(
          6,
          176,
          116,
          26,
          KinderKnopf(
            key: ValueKey(fertig ? 'hub-nochmal' : 'hub-weiter'),
            s: s,
            label: fertig ? 'Nochmal träumen' : 'Weiter träumen',
            onTap: fertig ? onNochmalTraeumen! : onWeiter,
          ),
        ),
        // Lautsprecher links neben den zwei Eck-Knöpfen (6.2).
        vorleseKnopfAn(m, () => _sage(id), y: 210 + max(0, 26 - vk) / 2),
        m.at(
          36,
          210,
          30,
          26,
          KinderKnopf(
            key: const ValueKey('mutbuch'),
            s: s,
            label: 'Mut-Buch',
            semantik: 'Mut-Buch',
            symbol: buchBild,
            hell: true,
            w: 30,
            h: 26,
            onTap: onMutBuch,
          ),
        ),
        m.at(
          78,
          210,
          30,
          26,
          KinderKnopf(
            key: const ValueKey('hub-zurueck'),
            s: s,
            label: 'Zurück',
            semantik: 'Zurück',
            symbol: arrowLeft,
            hell: true,
            w: 30,
            h: 26,
            onTap: onZurueck,
          ),
        ),
        m.at(
          26,
          238,
          50,
          9,
          buehnenText('Mut-Buch', s, size: 0.8, nurEinZeile: true),
        ),
        m.at(
          68,
          238,
          50,
          9,
          buehnenText('Zurück', s, size: 0.8, nurEinZeile: true),
        ),
        if (_wolke)
          // B24: unter Kind (endet y 108) und Begleiter (endet y 110), links
          // von Grummel (ab x 94), über der Level-Karte (ab y 140).
          m.at(
            _woelkchenX,
            _woelkchenY,
            _woelkchenB,
            _woelkchenH,
            IgnorePointer(
              child: Semantics(
                liveRegion: true,
                label: 'Grummel hat Geschenke bekommen!',
                child: PixelKarte(
                  key: const ValueKey('items-neu-woelkchen'),
                  s: s,
                  w: _woelkchenB,
                  h: _woelkchenH,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 3 * s,
                      vertical: 2 * s,
                    ),
                    child: buehnenText(
                      voiceLineText[VoiceLine.itemsNeu] ?? '',
                      s,
                      size: 0.8,
                      dunkel: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ];
    },
  );
}

// ----------------------------------------------------------------- A4c

/// A4c Übergabe an das Kind.
class UebergabeScreen extends StatelessWidget {
  const UebergabeScreen({super.key, required this.onLos});

  final VoidCallback onLos;

  @override
  Widget build(BuildContext context) => AutoVorlesen(
    sprechen: () => Sprache.sage(VoiceLine.uebergabe),
    child: _buehne(),
  );

  Widget _buehne() => Buehne(
    kinder: true,
    builder: (context, m) {
      final s = m.s;
      final vk = vorleseKnopfGroesse(s);
      return [
        m.at(
          2,
          6,
          124,
          22,
          buehnenText(
            'Fertig! Gib das Gerät\njetzt dem Kind.',
            s,
            size: 0.8,
            color: elternKarte,
          ),
        ),
        m.at(8, 40, 112, 15, Banderole(s: s, text: 'Dreamfall')),
        m.at(
          6,
          66,
          116,
          46,
          PixelKarte(
            s: s,
            w: 116,
            h: 46,
            child: Padding(
              padding: EdgeInsets.all(8 * s),
              child: buehnenText(
                'Hallo! Jetzt bist\ndu dran. Tippe\nauf Los!',
                s,
                size: 0.8,
                dunkel: true,
              ),
            ),
          ),
        ),
        m.at(
          24,
          130,
          80,
          40,
          GrummelBild(
            s: s,
            b: 80,
            h: 40,
            radius: 10,
            schlaeft: true,
            pfuetze: true,
          ),
        ),
        m.at(
          10 + vk,
          buehneH - 36,
          112 - vk,
          26,
          KinderKnopf(s: s, label: 'Los!', groesse: 1.4, onTap: onLos),
        ),
        vorleseKnopfAn(
          m,
          () => Sprache.sage(VoiceLine.uebergabe),
          y: buehneH - 36 + max(0, 26 - vk) / 2,
        ),
      ];
    },
  );
}

// ------------------------------------------------------------------ A8

/// A8 Mut-Buch: nur Anzeige, kein Vergleich. Ein Tipp auf ein geschafftes
/// Level zeigt das gewählte Ende als Wölkchen (3.9).
/// Nach dem Abspann kommt die Variante „Reise fertig“ (ux-spec 4.9).
class MutBuchScreen extends StatefulWidget {
  const MutBuchScreen({
    super.key,
    required this.profil,
    required this.onWeiter,
    required this.onZahnrad,
    required this.onZurueck,
    this.onNochmalTraeumen,
    this.neuerSticker,
    this.onSchatz,
  });

  final Profil profil;
  final VoidCallback onWeiter;
  final VoidCallback onZahnrad;
  final VoidCallback onZurueck;

  /// Der Grummel-Kasten ist antippbar und öffnet das Schatzkästchen (8.5.5).
  final VoidCallback? onSchatz;

  /// „Nochmal träumen“ (4.9); nur nach dem Abspann gesetzt.
  final VoidCallback? onNochmalTraeumen;

  /// Level, dessen Sticker sich beim Öffnen einklebt (3.9), sonst `null`.
  final int? neuerSticker;

  @override
  State<MutBuchScreen> createState() => _MutBuchScreenState();
}

class _MutBuchScreenState extends State<MutBuchScreen> {
  // Kurzschreibweisen, damit der Aufbau unten lesbar bleibt.
  Profil get profil => widget.profil;
  VoidCallback get onWeiter => widget.onWeiter;
  VoidCallback get onZahnrad => widget.onZahnrad;
  VoidCallback get onZurueck => widget.onZurueck;
  VoidCallback? get onNochmalTraeumen => widget.onNochmalTraeumen;

  /// Text des Ende-Wölkchens (3.9), `null` = kein Wölkchen.
  String? _wolke;
  Timer? _wolkeTimer;

  @override
  void dispose() {
    _wolkeTimer?.cancel();
    super.dispose();
  }

  /// Plättchen getippt (3.9, 8.5.7): gewähltes Item dieser Reise 2 s als
  /// Wölkchen, kein Spielstart. Level ohne Item zeigen „Kein Geschenk“.
  void _zeigeEnde(int level) {
    final name =
        itemMitId(profil.itemLevel[level - 1])?.name ?? 'Kein Geschenk';
    Sfx.play(Sound.tap);
    _wolkeTimer?.cancel();
    setState(() => _wolke = name);
    _wolkeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _wolke = null);
    });
  }

  /// Ein Plättchen mit Tipp-Behandlung (3.9) und — direkt nach einem Level —
  /// der 600-ms-Animation „Sticker klebt sich ein“.
  Widget _plattchen(double s, int level) {
    final geschafft = profil.geschafft[level - 1];
    final platte = MutBuchPlaettchen(
      s: s,
      profil: profil,
      level: level,
      onTap: geschafft ? () => _zeigeEnde(level) : null,
    );
    if (widget.neuerSticker != level || !geschafft) return platte;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: animationenAus ? 0 : 600),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
      ),
      child: platte,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Spec 6.5.1: `buch_titel` (einmal je App-Start von selbst) bzw. nach dem
    // Abspann `buch_fertig`.
    final fertig = profil.reiseFertig && onNochmalTraeumen != null;
    final id = fertig ? VoiceLine.buchFertig : VoiceLine.buchTitel;
    return AutoVorlesen(
      key: ValueKey(id),
      einmalId: fertig ? null : id,
      sprechen: () => Sprache.sage(id),
      child: _buehne(id),
    );
  }

  Widget _buehne(String id) => Buehne(
    kinder: true,
    builder: (context, m) {
      final s = m.s;
      final vk = vorleseKnopfGroesse(s);
      final leer = profil.mutSterne == 0 && profil.anzahlGeschafft == 0;
      // Das Mut-Buch zeigt die höchste erreichte Stufe (3.11: für das
      // Mut-Buch gedacht), damit der Traumwächter bleibt (D6).
      final stufe = profil.hoechsteGrummelStufe.clamp(0, 8);
      final fertig = profil.reiseFertig && onNochmalTraeumen != null;
      // R1-10: Trefferflächen der kleinen Eckknöpfe auf 48 dp bringen.
      final knopf = max(18.0, mindestTreffer(s));
      return [
        m.at(
          8,
          6,
          94,
          15,
          Banderole(s: s, text: fertig ? 'Traumwächter!' : 'Mut-Buch'),
        ),
        // R1-14: Der Zurück-Knopf lag über der Banderole; jetzt oben rechts.
        m.at(
          122 - knopf,
          3,
          knopf,
          knopf,
          KinderKnopf(
            s: s,
            label: 'Zurück',
            semantik: 'Zurück',
            symbol: arrowLeft,
            hell: true,
            w: knopf,
            h: knopf,
            onTap: onZurueck,
          ),
        ),
        m.at(
          8,
          24,
          28,
          28,
          ProfilPortrait(
            s: s,
            figur: profil.figur,
            haarfarbe: profil.haarfarbe,
            groesse: 28,
          ),
        ),
        m.at(
          42,
          22,
          56,
          10,
          buehnenText(
            profil.name,
            s,
            alignment: Alignment.centerLeft,
            nurEinZeile: true,
          ),
        ),
        m.at(
          42,
          32,
          56,
          12,
          Semantics(
            label: '${profil.mutSterne} Mut-Sterne',
            excludeSemantics: true,
            child: Row(
              children: [
                MutStern(s: s),
                SizedBox(width: 3 * s),
                Expanded(
                  child: buehnenText(
                    '${profil.mutSterne}',
                    s,
                    size: 1.4,
                    alignment: Alignment.centerLeft,
                    nurEinZeile: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        m.at(
          42,
          44,
          80,
          leer ? 16 : 8,
          buehnenText(
            leer ? 'Hier sammelst du\ndeine Mut-Sterne.' : 'Mut-Sterne',
            s,
            size: 0.8,
            alignment: Alignment.centerLeft,
            // R1-04: zwei Zeilen brauchen `nurEinZeile: false`, sonst fehlt
            // der zweite Teil des Satzes aus 3.9.
            nurEinZeile: !leer,
          ),
        ),
        // 4.9 / R2b-08: „Reise 2“ einzeilig unter „Mut-Sterne“, erst wenn die
        // zweite Reise läuft (nicht schon im Zustand „Reise fertig“). Eigene
        // Zeile, damit Zurück-Knopf (bei kleinen Handys 24 breit) nichts
        // überdeckt und die Schrift nicht schrumpft (Stufe 0,8).
        if (profil.reisen >= 1 && !fertig && !leer)
          m.at(
            42,
            52,
            56,
            8,
            buehnenText(
              'Reise ${profil.reisen + 1}',
              s,
              size: 0.8,
              alignment: Alignment.centerLeft,
              align: TextAlign.left,
              nurEinZeile: true,
            ),
          ),
        if (!fertig) ...[
          m.at(6, 62, 116, 120, PixelKarte(s: s, w: 116, h: 120)),
          for (var w = 0; w < 4; w++) ...[
            m.at(
              12,
              63.0 + w * 29,
              104,
              9,
              buehnenText(
                weltName(w * 4 + 1),
                s,
                size: 0.8,
                dunkel: true,
                alignment: Alignment.centerLeft,
                nurEinZeile: true,
              ),
            ),
            for (var i = 0; i < 4; i++)
              m.at(
                10.0 + i * 27,
                72.0 + w * 29,
                24,
                20,
                // R1-14: 29 statt 28 Bühnen-px Zeilenabstand, damit die
                // vierte Reihe nicht aus der Karte läuft.
                _plattchen(s, w * 4 + i + 1),
              ),
          ],
          m.at(
            6,
            184,
            116,
            48,
            _StufenKarte(
              s: s,
              stufe: stufe,
              items: profil.getragen,
              anzahl: profil.items.length,
              onSchatz: widget.onSchatz,
            ),
          ),
          // Lautsprecher rechts neben dem Namen (der Platz unten gehört dem
          // Hauptknopf, dessen Schrift nicht unter Stufe 0,8 fallen darf).
          vorleseKnopfAn(m, () => Sprache.sage(id), x: 122 - vk, y: 27),
          m.at(
            6,
            buehneH - 30,
            92,
            26,
            KinderKnopf(s: s, label: 'Weiter träumen', onTap: onWeiter),
          ),
          m.at(
            122 - knopf,
            buehneH - 30,
            knopf,
            knopf,
            KinderKnopf(
              key: const ValueKey('zahnrad'),
              s: s,
              label: 'Zahnrad',
              semantik: 'Eltern-Bereich',
              symbol: zahnradBild,
              hell: true,
              w: knopf,
              h: knopf,
              onTap: onZahnrad,
            ),
          ),
          if (_wolke != null)
            m.at(
              8,
              buehneH - 62,
              112,
              26,
              IgnorePointer(
                child: Woelkchen(s: s, text: _wolke!),
              ),
            ),
        ] else ...[
          // „Reise fertig“: Grummel als Traumwächter und die zwei Knöpfe.
          m.at(
            6,
            66,
            116,
            98,
            _StufenKarte(
              s: s,
              stufe: stufe,
              gross: true,
              items: profil.getragen,
            ),
          ),
          m.at(
            6,
            176,
            116,
            26,
            KinderKnopf(
              key: const ValueKey('nochmal-traeumen'),
              s: s,
              label: 'Nochmal träumen',
              onTap: onNochmalTraeumen!,
            ),
          ),
          m.at(
            6,
            206,
            116,
            26,
            KinderKnopf(
              key: const ValueKey('mutbuch-zurueck'),
              s: s,
              label: 'Zur Profilauswahl',
              hell: true,
              onTap: onZurueck,
            ),
          ),
          m.at(
            104,
            236,
            18,
            18,
            KinderKnopf(
              key: const ValueKey('zahnrad'),
              s: s,
              label: 'Zahnrad',
              semantik: 'Eltern-Bereich',
              symbol: zahnradBild,
              hell: true,
              w: 18,
              h: 18,
              onTap: onZahnrad,
            ),
          ),
          vorleseKnopfAn(m, () => Sprache.sage(id)),
        ],
      ];
    },
  );
}

/// Kasten mit Grummel und seiner Stufe (normal klein, „Reise fertig“ groß).
/// Grummel trägt seine Items (8.5.7). Im kleinen Kasten ist rechts das
/// Truhen-Symbol mit Zähler; der ganze Kasten öffnet das Schatzkästchen,
/// wenn [onSchatz] gesetzt ist (8.5.5).
class _StufenKarte extends StatelessWidget {
  const _StufenKarte({
    required this.s,
    required this.stufe,
    this.gross = false,
    this.items = const {},
    this.anzahl = 0,
    this.onSchatz,
  });

  final double s;
  final int stufe;
  final bool gross;
  final Map<ItemSlot, String> items;
  final int anzahl;
  final VoidCallback? onSchatz;

  @override
  Widget build(BuildContext context) {
    final karte = _karte();
    final tipp = onSchatz;
    if (gross || tipp == null) return karte;
    return FokusKnopf(
      key: const ValueKey('mutbuch-schatz'),
      s: s,
      label: 'Schatzkästchen, $anzahl von ${schatzGroesse(anzahl)}',
      onTap: tipp,
      builder: (context, fokus, gedrueckt) => _karte(fokus: fokus),
    );
  }

  /// In der großen Karte („Reise fertig“) ist Grummel antippbar (8.6.3).
  Widget _grummelBild(double b, double h) {
    final bild = GrummelBild(
      s: s,
      b: b,
      h: h,
      radius: gross ? 12 : 11,
      stufe: stufe,
      items: items,
    );
    if (!gross) return bild;
    return GestureDetector(
      key: const ValueKey('mutbuch-grummel'),
      behavior: HitTestBehavior.opaque,
      onTap: () => Figuren.sounds.grummelAntippen(stufe),
      child: bild,
    );
  }

  Widget _karte({bool fokus = false}) {
    final h = gross ? 98.0 : 50.0;
    // Platz für Grummel samt Teddy links und Hand-Item rechts (r 11/12,
    // Mitte 23): sonst schneidet der Kastenrand das Daneben-Item ab.
    final links = gross ? 2.0 : 4.0;
    const bildB = 46.0;
    final bildH = gross ? 52.0 : 36.0;
    const rechts = 48.0;
    const rechtsB = 64.0;
    return PixelKarte(
      s: s,
      w: 116,
      h: h,
      gewaehlt: fokus,
      child: Stack(
        children: [
          Positioned(
            left: links * s,
            top: (gross ? 10 : 2) * s,
            child: _grummelBild(bildB, bildH),
          ),
          Positioned(
            left: rechts * s,
            top: (gross ? 10 : 5) * s,
            width: rechtsB * s,
            height: 9 * s,
            child: buehnenText(
              'Stufe $stufe von 8',
              s,
              size: 0.8,
              dunkel: true,
              alignment: Alignment.centerLeft,
              nurEinZeile: true,
            ),
          ),
          if (gross)
            Positioned(
              left: rechts * s,
              top: 22 * s,
              width: 64 * s,
              height: 7 * s,
              child: CustomPaint(painter: _PunktePainter(s, stufe)),
            )
          else
            // Truhen-Symbol 14 × 12 mit Zähler (8.5.5). Die Punktereihe weicht
            // dem Symbol; „Schatzkästchen“ steht als Name für Vorlesehilfen
            // am Kasten (Platz: 8.13, Rückmeldung an ux).
            Positioned(
              left: rechts * s,
              top: 16 * s,
              width: rechtsB * s,
              height: 12 * s,
              child: Row(
                children: [
                  SizedBox(
                    width: 14 * s,
                    height: 12 * s,
                    child: CustomPaint(
                      key: const ValueKey('kasten-truhe'),
                      painter: _TruhePainter(s),
                    ),
                  ),
                  SizedBox(width: 4 * s),
                  Expanded(
                    child: buehnenText(
                      '$anzahl/${schatzGroesse(anzahl)}',
                      s,
                      size: 0.8,
                      dunkel: true,
                      alignment: Alignment.centerLeft,
                      nurEinZeile: true,
                    ),
                  ),
                ],
              ),
            ),
          Positioned(
            left: rechts * s,
            top: (gross ? 32 : 29) * s,
            width: rechtsB * s,
            height: (gross ? 20 : 18) * s,
            child: buehnenText(
              grummelVeraenderung(stufe),
              s,
              size: 0.8,
              dunkel: true,
              alignment: Alignment.centerLeft,
              align: TextAlign.left,
            ),
          ),
          if (gross)
            Positioned(
              left: 6 * s,
              top: 70 * s,
              width: 104 * s,
              height: 22 * s,
              child: buehnenText(
                'Du hast alle Level\ngeschafft.',
                s,
                size: 0.8,
                dunkel: true,
                align: TextAlign.left,
                alignment: Alignment.centerLeft,
              ),
            ),
        ],
      ),
    );
  }
}

class _TruhePainter extends CustomPainter {
  _TruhePainter(this.s);

  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    zeichneTruhe(g, 0, 0);
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TruhePainter old) => old.s != s;
}

class _PunktePainter extends CustomPainter {
  _PunktePainter(this.s, this.stufe);

  final double s;
  final int stufe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    for (var i = 0; i < 8; i++) {
      final x = i * 8.0;
      g.rect(x, 0, 6, 6, inkC);
      g.rect(x + 1, 1, 4, 4, i < stufe ? goldC : hex('#c9a873'));
    }
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PunktePainter old) => old.stufe != stufe || old.s != s;
}

/// Ein Level-Plättchen im Mut-Buch (24 × 20): Sticker mit bis zu 8 Mut-
/// Sternen (Rätsel, Sternchen und Schäfchen, 4 × 2), nächstes Level
/// (gestrichelt mit Pfeil und Puls) oder noch leer. Ein Tipp auf ein
/// geschafftes Plättchen zeigt das gewählte Ende (3.9).
class MutBuchPlaettchen extends StatefulWidget {
  const MutBuchPlaettchen({
    super.key,
    required this.s,
    required this.profil,
    required this.level,
    this.onTap,
  });

  final double s;
  final Profil profil;
  final int level;

  /// `null` = nicht tippbar (Level noch nicht geschafft).
  final VoidCallback? onTap;

  @override
  State<MutBuchPlaettchen> createState() => _PlaettchenState();
}

class _PlaettchenState extends State<MutBuchPlaettchen>
    with SingleTickerProviderStateMixin {
  late final AnimationController? _puls;

  bool get _geschafft => widget.profil.geschafft[widget.level - 1];
  bool get _naechstes =>
      !_geschafft && widget.profil.naechstesLevel == widget.level;

  @override
  void initState() {
    super.initState();
    // ux-spec 2.7: ohne Animationen kein Puls am nächsten Level.
    _puls = _naechstes && !animationenAus
        ? (AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 1400),
          )..repeat(reverse: true))
        : null;
  }

  @override
  void dispose() {
    _puls?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    // Rätsel-Sterne, Sternchen und Schäfchen sind alles Mut-Sterne (3.9).
    final sterne =
        widget.profil.sterneLevel[widget.level - 1] +
        widget.profil.fundeLevel[widget.level - 1] +
        widget.profil.schaefchenLevel[widget.level - 1];
    final label = _geschafft
        ? 'Level ${widget.level}, $sterne ${sterne == 1 ? 'Mut-Stern' : 'Mut-Sterne'}'
        : _naechstes
        ? 'Level ${widget.level}, das nächste'
        : 'Level ${widget.level}, noch nicht erreicht';
    final plattchen = Semantics(
      label: label,
      button: widget.onTap != null,
      excludeSemantics: true,
      child: SizedBox(
        width: 24 * s,
        height: 20 * s,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _puls ?? const AlwaysStoppedAnimation<double>(0),
                builder: (context, _) => CustomPaint(
                  painter: _PlaettchenPainter(
                    s: s,
                    geschafft: _geschafft,
                    naechstes: _naechstes,
                    sterne: sterne,
                    puls: _puls?.value ?? 0,
                  ),
                ),
              ),
            ),
            if (_geschafft)
              Positioned(
                left: 3 * s,
                top: 3 * s,
                width: 12 * s,
                height: 5 * s,
                child: buehnenText(
                  '${widget.level}',
                  s,
                  size: 0.8,
                  dunkel: true,
                  nurEinZeile: true,
                  alignment: Alignment.centerLeft,
                ),
              ),
          ],
        ),
      ),
    );
    final onTap = widget.onTap;
    if (onTap == null) return plattchen;
    return GestureDetector(
      key: ValueKey('plattchen-${widget.level}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: plattchen,
    );
  }
}

class _PlaettchenPainter extends CustomPainter {
  _PlaettchenPainter({
    required this.s,
    required this.geschafft,
    required this.naechstes,
    required this.sterne,
    required this.puls,
  });

  final double s;
  final bool geschafft;
  final bool naechstes;
  final int sterne;
  final double puls;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    final g = Px(canvas);
    if (geschafft) {
      g.rect(0, 0, 24, 20, goldDC);
      g.rect(1, 1, 22, 18, goldC);
      g.rect(2, 2, 20, 16, parchC);
      // Block 19 × 9 unten auf dem Pergament (Zeilen 8–17, darunter Rahmen).
      zeichneMutBuchSterne(g, 3, 8, sterne);
    } else if (naechstes) {
      final c = hex('#ffd25e');
      final a = (0.5 + 0.5 * puls);
      final col = c.withValues(alpha: a);
      for (var x = 0.0; x < 24; x += 4) {
        g.rect(x, 0, 2, 1, col);
        g.rect(x, 19, 2, 1, col);
      }
      for (var y = 0.0; y < 20; y += 4) {
        g.rect(0, y, 1, 2, col);
        g.rect(23, y, 1, 2, col);
      }
      glyph(g, arrowRight, 10, 6, '#ffd25e');
    } else {
      final c = hex('#8f857a');
      g.rect(0, 0, 24, 1, c);
      g.rect(0, 19, 24, 1, c);
      g.rect(0, 0, 1, 20, c);
      g.rect(23, 0, 1, 20, c);
    }
    g.flush();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlaettchenPainter old) =>
      old.puls != puls || old.sterne != sterne || old.geschafft != geschafft;
}

// ------------------------------------------------------------------ A9

/// A9 Pause-Karte über dem laufenden (angehaltenen) Level.
class PauseKarte extends StatelessWidget {
  const PauseKarte({
    super.key,
    required this.onWeiter,
    required this.onMutBuch,
    required this.onZumStart,
  });

  final VoidCallback onWeiter;
  final VoidCallback onMutBuch;
  final VoidCallback onZumStart;

  @override
  Widget build(BuildContext context) => AutoVorlesen(
    sprechen: () => Sprache.sage(VoiceLine.pauseTitel),
    child: _karte(context),
  );

  Widget _karte(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final m = BuehneMass.von(box, dpr);
        final s = m.s;
        // Review R3-02 / B19: Bei s = 2 sind 18 Bühnen-px nur 36 dp. Die
        // beiden kleinen Knöpfe werden deshalb selbst auf 48 dp *gezeichnet*
        // (knopfKante); die Karte wächst um genau diesen Betrag mit. Dann
        // braucht die Trefferfläche sich nicht auszudehnen, und die 4-px-Lücke
        // zwischen „Mut-Buch“ und „Zum Start“ bleibt ohne Treffer — vorher
        // überlappten die erweiterten Flächen um 2 px und „Zum Start“ gewann
        // (Level weg ohne Rückfrage).
        final kleinH = knopfKante(20, s);
        final kartenH = 150 + 2 * (kleinH - 18);
        return Stack(
          children: [
            const Positioned.fill(
              child: ModalBarrier(color: Color(0x99000000), dismissible: false),
            ),
            m.at(
              6,
              (buehneH - kartenH) / 2,
              116,
              kartenH,
              Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                label: 'Pause',
                child: PixelKarte(
                  s: s,
                  w: 116,
                  h: kartenH,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8 * s),
                    child: Column(
                      children: [
                        SizedBox(height: 6 * s),
                        Banderole(s: s, text: 'Pause', w: 64),
                        SizedBox(height: 6 * s),
                        SizedBox(
                          height: 20 * s,
                          child: buehnenText(
                            'Ich warte hier\nauf dich.',
                            s,
                            size: 0.8,
                            dunkel: true,
                          ),
                        ),
                        SizedBox(height: 6 * s),
                        KinderKnopf(
                          s: s,
                          label: 'Weiter träumen',
                          w: 100,
                          h: 24,
                          onTap: onWeiter,
                        ),
                        SizedBox(height: 4 * s),
                        KinderKnopf(
                          s: s,
                          label: 'Mut-Buch',
                          w: 100,
                          h: kleinH,
                          stil: KnopfStil.holz,
                          onTap: onMutBuch,
                        ),
                        SizedBox(height: 4 * s),
                        KinderKnopf(
                          s: s,
                          label: 'Zum Start',
                          key: const ValueKey('pause-zum-start'),
                          w: 100,
                          h: kleinH,
                          stil: KnopfStil.holz,
                          onTap: onZumStart,
                        ),
                        SizedBox(height: 4 * s),
                        SizedBox(
                          height: 20 * s,
                          child: buehnenText(
                            'Dein Level beginnt\ndann von vorn.',
                            s,
                            size: 0.8,
                            dunkel: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Lautsprecher in der Karte, links neben der Banderole (6.2).
            vorleseKnopfAn(
              m,
              () => Sprache.sage(VoiceLine.pauseTitel),
              x: 10,
              y: (buehneH - kartenH) / 2 + 6,
            ),
          ],
        );
      },
    );
  }
}
