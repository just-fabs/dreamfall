import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/descriptions.dart';
import 'package:dreamfall/minigames/erklaerung_kurz.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/passt_nicht_zeichnen.dart';
import 'package:dreamfall/ui/minigames/schatten_zeichnen.dart';
import 'package:dreamfall/ui/minigames/spiegel_zeichnen.dart';
import 'package:dreamfall/ui/minigames/sternbild_zeichnen.dart';
import 'package:dreamfall/ui/breathing_card.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/farben.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

final darkText = hex('#4a2f1b');
final dimText = hex('#9b8462');
final _fog = hex('#0e0c12');

/// Pergament-Bereich in Mockup-Pixeln: x 6–122, y 33–244. Wie v5 (bis 222)
/// plus eine Hilfe-Leiste unten.
const panelTop = 33.0;
const panelHeight = 211.0;

/// Hilfe-Knopf in der Leiste (Höhe bei kleinem Spielzoom: [hilfeKnopfHoehe]).
const helpRect = (24.0, 221.0, 80.0, 19.0);

/// Nur für Tests (R5-02a): Argumente des letzten Aufrufs von
/// [zeichneHilfePunkte]. Bindet den Aufruf im Spiel an
/// Vorrat und Höchstwert des Rätsels.
@visibleForTesting
({int max, int rest})? letzteHilfePunkte;

/// Höhe des Hilfe-Knopfs: 19 px, mindestens 48 dp.
double hilfeKnopfHoehe(double s) => max(helpRect.$4, mindestTreffer(s));

/// Abdunkeln des Levels mit Schachbrett-Dither wie im Mockup.
final ui.Image _ditherImage = () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final p = Paint()..color = _fog;
  c.drawRect(const Rect.fromLTWH(0, 0, 1, 1), p);
  c.drawRect(const Rect.fromLTWH(1, 1, 1, 1), p);
  return rec.endRecording().toImageSync(2, 2);
}();

/// Rote Auswahl-Klammern der Minigames (v5).
void redBrackets(Px g, double x, double y, double w, double h, double t) {
  final col = (t * 2.5).floor().isEven ? hex('#e0393e') : hex('#f08a82');
  for (final (cx, cy, sx, sy) in [
    (x - 2, y - 2, 1, 1),
    (x + w + 1, y - 2, -1, 1),
    (x - 2, y + h + 1, 1, -1),
    (x + w + 1, y + h + 1, -1, -1),
  ]) {
    for (var i = 0; i < 4; i++) {
      g.px(cx + i * sx, cy, col);
      g.px(cx, cy + i * sy, col);
    }
  }
}

/// Umrechnung Bühne (Mockup-Pixel, 128 breit) → Bildschirm.
class Stage {
  Stage(this.s, this.x0, this.oy);

  final double s;
  final double x0;
  final double oy;

  Positioned at(double x, double y, double w, double h, Widget c) => Positioned(
    left: (x0 + x) * s,
    top: (oy + y) * s,
    width: w * s,
    height: h * s,
    child: c,
  );

  Widget text(
    double x,
    double y,
    double w,
    double h,
    String t, {
    Color? color,
    bool dark = true,
    Alignment align = Alignment.center,
    double size = 1,
    bool semantik = true,
  }) => at(
    x,
    y,
    w,
    h,
    // `semantik: false`, wenn ein Knopf den Text schon als Label trägt
    // (sonst liest der Screenreader ihn doppelt vor).
    ExcludeSemantics(
      excluding: !semantik,
      child: IgnorePointer(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: Text(
            t,
            maxLines: 1,
            style: pixelText(s * size, color: color ?? (dark ? darkText : null)),
          ),
        ),
      ),
    ),
  );

  /// Wie [text], aber um [versatz] (Bühnen-Pixel) verschoben, bei jedem Tick
  /// der [zeit] neu berechnet. Für Beschriftungen, die mit ihrem Teil
  /// rutschen oder wackeln (Schiebepuzzle).
  Widget textBewegt(
    double x,
    double y,
    double w,
    double h,
    String t, {
    required Listenable zeit,
    required Offset Function() versatz,
    double size = 1,
  }) => at(
    x,
    y,
    w,
    h,
    IgnorePointer(
      child: ListenableBuilder(
        listenable: zeit,
        builder: (context, kind) {
          final v = versatz();
          return Transform.translate(offset: Offset(v.dx * s, v.dy * s), child: kind);
        },
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(
            t,
            maxLines: 1,
            style: pixelText(s * size, color: darkText),
          ),
        ),
      ),
    ),
  );

  /// Text, der in der Kastenbreite umbricht (bis [lines] Zeilen, zentriert)
  /// und nur bei Platzmangel schrumpft.
  Widget wrapText(
    double x,
    double y,
    double w,
    double h,
    String t, {
    Color? color,
    double size = 1,
    int lines = 2,
  }) => at(
    x,
    y,
    w,
    h,
    IgnorePointer(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: w * s,
          child: Text(
            t,
            maxLines: lines,
            textAlign: TextAlign.center,
            style: pixelText(
              s * size,
              color: color ?? darkText,
            ).copyWith(height: 1.25),
          ),
        ),
      ),
    ),
  );

  /// Zentrierter Text über die ganze Pergament-Breite.
  Widget line(double y, String t, {Color? color, double size = 1}) =>
      text(12, y, 104, 9 * size + 1, t, color: color, size: size);

  /// Wie [tap], wertet aber beim Aufsetzen des Fingers (Spieluhr, D18).
  Widget tapAufsetzen(
    Key key,
    double x,
    double y,
    double w,
    double h,
    String name,
    VoidCallback f, {
    String? label,
  }) => at(
    x,
    y,
    w,
    h,
    AufsetzFlaeche(
      key: key,
      name: name,
      beimAufsetzen: f,
      semantikLabel: label,
    ),
  );

  Widget tap(Key key, double x, double y, double w, double h, VoidCallback f) =>
      at(
        x,
        y,
        w,
        h,
        GestureDetector(key: key, behavior: HitTestBehavior.opaque, onTap: f),
      );
}

/// Gibt der Erklärung den Zähler „Los!“ getippt (F33) und meldet das nächste
/// „Los!“. Als InheritedWidget, damit die 8 Ansichten unverändert bleiben.
class ErklaerungKontext extends InheritedWidget {
  const ErklaerungKontext({
    super.key,
    required this.zaehler,
    required this.onLos,
    required super.child,
  });

  /// `erklaerungen[minigame]` beim Öffnen des Rätsels.
  final int zaehler;
  final VoidCallback? onLos;

  static ErklaerungKontext? lesen(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ErklaerungKontext>();

  @override
  bool updateShouldNotify(ErklaerungKontext old) => false;
}

/// Basis aller Minigame-Ansichten.
abstract class MinigameView extends StatefulWidget {
  const MinigameView({
    super.key,
    required this.puzzle,
    required this.scale,
    required this.onSolved,
    required this.onFailed,
    this.topInset = 0,
    this.bottomInset = 0,
    this.buddy = Begleiter.schnuffi,
    this.onPause,
    this.hilfen = hilfenNormal,
    this.hilfenMax = hilfenNormal,
    this.onHilfeGenutzt,
  });

  final Puzzle puzzle;

  /// Hilfen, die für den Rest der Reise übrig sind (D15, 0–2).
  final int hilfen;

  /// Höchstwert des Vorrats (D16): so viele Punkte zeigt der Hilfe-Knopf.
  final int hilfenMax;

  /// Die Hilfe hat das Rätsel gelöst: der Reise-Vorrat sinkt um 1.
  final VoidCallback? onHilfeGenutzt;

  /// Begleiter, der nach der Atemübung hilft.
  final Begleiter buddy;

  /// Atemübung läuft (true) oder ist vorbei (false): Spiel hält den Nebel an.
  final ValueChanged<bool>? onPause;

  /// Logische Pixel pro Mockup-Pixel (dieselbe Skala wie das Spiel).
  final double scale;
  final VoidCallback onSolved;
  final VoidCallback onFailed;
  final double topInset;
  final double bottomInset;
}

abstract class MinigameViewState<P extends Puzzle, W extends MinigameView>
    extends State<W>
    with SingleTickerProviderStateMixin {
  P get p => widget.puzzle as P;

  final time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  double? _endAt;
  bool _ended = false;
  String? banner;

  /// Erklärung vor dem Spiel (Nebel steht solange, F33).
  bool intro = true;

  /// Breite der Bildschirmfläche in Bühnen-px (wird bei jedem Layout gesetzt).
  double buehnenBreite = 168;

  /// Höhe des freien Feldes zwischen HUD-Schildern und Atmen-/Hilfe-Knöpfen
  /// in Bühnen-px (wird bei jedem Layout gesetzt). Das Pergament darf nicht
  /// höher sein.
  double buehnenHoehe = 266;

  /// Wie viele Bühnen-px das Pergament über [hoeheExtra] = 0 hinaus wachsen
  /// darf, ohne HUD oder untere Knöpfe zu überdecken (kurze Handys).
  int get maxHoeheExtra =>
      (buehnenHoehe - 192 - hilfeKnopfHoehe(widget.scale)).floor();

  /// Wie weit das Pergament je Seite über 116 px hinaus wachsen darf, damit
  /// 48-dp-Tippflächen Platz haben (Bühnen-px; 2 px Rand bleiben).
  int get maxBreiteExtra => max(0, ((buehnenBreite - 128) / 2).floor() + 3);

  /// Gewünschte Zusatzbreite je Seite (Bühnen-px). Je Ansicht überschrieben.
  int get breiteExtra => 0;

  /// Zusatzhöhe des Pergaments zwischen Spielfläche und Hilfe-Leiste.
  int get hoeheExtra => 0;

  /// Zähler beim Öffnen; ab 2 (3. Mal) Kurzversion, „Erklären“ zeigt lang.
  int _erklaerungZaehler = 0;
  bool langErzwungen = false;
  bool get kurz => !langErzwungen && zeigeKurz(_erklaerungZaehler);

  /// Hilfe-Knopf: Atemübung läuft.
  bool breathing = false;

  /// Hilfe-Knopf: Begleiter-Animation läuft seit diesem Zeitpunkt.
  double? helperStart;
  static const helperDuration = 1.4;

  /// Dauer der Begleiter-Animation; bei „Animationen entfernen“ kurz.
  static double get helperDauer => animationenAus ? 0.4 : helperDuration;

  /// Hilfen, die für den Rest der Reise übrig sind (Start: vom Profil).
  late int hilfenRest = widget.hilfen.clamp(0, widget.hilfenMax);

  /// Kurzes rotes Aufblinken nach einem Fehler: (Schlüssel, Zeitpunkt).
  (Object, double)? wrongFlash;

  /// Fehler-Sprache (Spec 6.2): erst ab dem 2. Fehler in Folge, höchstens
  /// alle 8 s.
  final _fehlerRegel = FehlerRegel();

  /// Auto-Abspielen der Erklärung, 500 ms nach dem Öffnen.
  Timer? _erklaerungTimer;

  /// Lob oder Scheitern-Zeile, die in der Ticker-Zeit [_sprichAm] gesprochen
  /// wird (Spec 6.2: erst die Fanfare, 400 ms später das Lob).
  double? _sprichAm;
  VoidCallback? _sprichAktion;
  static const _wirkungsAbstand = 0.4;

  /// Ein Lob oder eine Scheitern-Zeile ist unterwegs: beim Schließen des
  /// Rätsels darf die Stimme nicht abgebrochen werden.
  bool _abschlussSprache = false;

  /// Ticker-Zeit, zu der nach einer Pause „Geschafft!“ kommt (siehe
  /// [loesungsPause]); `null` = keine Pause läuft.
  double? _abschlussAm;

  double get t => time.value;

  @override
  void initState() {
    super.initState();
    _erklaerungZaehler = ErklaerungKontext.lesen(context)?.zaehler ?? 0;
    // Erklärung wird 500 ms nach dem Öffnen vorgelesen (ux-spec 6.2/6.3).
    _erklaerungTimer = Timer(Sprache.autoVerzoegerung, () {
      if (mounted && intro) _sageErklaerung();
    });
    _ticker = createTicker((d) {
      time.value = d.inMicroseconds / 1e6;
      final am = _sprichAm;
      if (am != null && time.value >= am) {
        _sprichAm = null;
        _sprichAktion?.call();
      }
      final pause = _abschlussAm;
      if (pause != null && time.value >= pause) {
        _abschlussAm = null;
        setState(_gewonnen);
      }
      if (!intro) onTick(time.value);
      final hs = helperStart;
      if (hs != null && time.value - hs >= helperDauer) {
        helperStart = null;
        // D15: die Hilfe löst das Rätsel vollständig, der Vorrat sinkt.
        vorHilfe();
        if (p.loeseMitHilfe()) {
          hilfenRest = max(0, hilfenRest - 1);
          widget.onHilfeGenutzt?.call();
        }
        onHintApplied();
        widget.onPause?.call(false);
        Sfx.play(Sound.pling);
        changed();
      }
      final end = _endAt;
      if (end != null && !_ended && time.value >= end) {
        _ended = true;
        if (p.solved) {
          widget.onSolved();
        } else {
          widget.onFailed();
        }
      }
    })..start();
    Sfx.play(Sound.open);
    // Erklärung: Nebel anhalten, bis „Los!“ getippt ist.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && intro) widget.onPause?.call(true);
    });
  }

  @override
  void dispose() {
    _erklaerungTimer?.cancel();
    // Ein laufendes Lob spricht über das Schließen hinaus weiter.
    if (!_abschlussSprache) Sprache.stopp();
    _ticker.dispose();
    time.dispose();
    super.dispose();
  }

  /// Liest die Erklärungszeile vor (lang oder Kurzversion, F33).
  void _sageErklaerung() {
    final p = widget.puzzle;
    Sprache.sage(Sprache.minigameId(p.type, erklaerungStufe(p.rang), kurz: kurz));
  }

  void startGame() {
    if (!intro) return;
    _erklaerungTimer?.cancel();
    Sprache.stopp();
    Sfx.play(Sound.start);
    ErklaerungKontext.lesen(context)?.onLos?.call();
    setState(() => intro = false);
    widget.onPause?.call(false);
    onIntroDone();
  }

  /// Nach der Erklärung (Spieluhr beginnt vorzuspielen).
  void onIntroDone() {}

  /// Für zeitgesteuerte Spiele (Spieluhr).
  void onTick(double t) {}

  /// Direkt vor der Hilfe, solange das Rätsel noch den Stand des Kindes zeigt
  /// (Spiegelbild merkt sich, was die Hilfe ändern wird).
  void vorHilfe() {}

  /// Nach der Hilfe (Darstellung an die gelöste Lage anpassen).
  void onHintApplied() {}

  /// Sekunden, die die gelöste Lage stehen bleibt, bevor „Geschafft!“ kommt.
  /// 0 = sofort (alle älteren Spiele). Schattenbilder zeigt erst den
  /// Schatten als Bild (ux-spec 10.1). Wird gelesen, wenn das Rätsel
  /// gelöst ist; [beiGeloest] kommt direkt davor.
  double get loesungsPause => 0;

  /// Das Rätsel ist gelöst und die Pause ([loesungsPause]) beginnt.
  void beiGeloest() {}

  /// Das Spiel spricht das Lob selbst (in einer Kette nach einem eigenen
  /// Satz); die Standard-Zeile 400 ms nach der Fanfare entfällt.
  bool get lobSelbst => false;

  /// Eine Sprach-Kette gehört zum Abschluss: beim Schließen des Rätsels
  /// nicht abbrechen.
  void markiereAbschlussSprache() => _abschlussSprache = true;

  /// Spiele können den Hilfe-Knopf zeitweise sperren (Spieluhr spielt vor).
  bool get helpBlocked => false;

  bool get canAskHelp =>
      !intro &&
      p.canHint &&
      hilfenRest > 0 &&
      !finished &&
      !breathing &&
      helperStart == null &&
      !helpBlocked;

  void askHelp() {
    if (!canAskHelp) {
      // Spec 6.5.4: Hilfe-Knopf getippt, 0 Hilfen übrig.
      if (!intro && hilfenRest <= 0 && !finished) {
        Sprache.sage(VoiceLine.hilfeKeine);
      }
      return;
    }
    Sfx.play(Sound.tap);
    // Spec 6.5.4: „Erst atmen …“, danach die Anleitung zur Atemübung.
    Sprache.sageKette(
      [VoiceLine.hilfeKnopf, VoiceLine.atemAnleitung],
      pausenMs: const [300],
    );
    setState(() => breathing = true);
    widget.onPause?.call(true);
  }

  void _breathDone() {
    // Begleiter kommt (8.6.3): 1 aus 3, mit Entprellung.
    Figuren.sounds.hilfeKommt(widget.buddy);
    setState(() {
      breathing = false;
      helperStart = t;
    });
  }

  String get _helperName => switch (widget.buddy) {
    Begleiter.schnuffi => 'Schnuffi',
    Begleiter.baeri => 'Bäri',
    Begleiter.robi => 'Robi',
  };

  String get _helpLabel {
    if (helperStart != null) {
      return switch (widget.buddy) {
        Begleiter.schnuffi => 'Schnuffi schnüffelt',
        Begleiter.baeri => 'Bäri hilft dir',
        Begleiter.robi => 'Robi scannt ...',
      };
    }
    return hilfenRest > 0 && p.canHint ? 'Hilfe' : 'Keine Hilfe mehr';
  }

  /// Nach jeder Eingabe aufrufen: prüft gelöst / gescheitert und spielt
  /// den passenden Sound ([sound] bei Erfolg, sonst „falsch“).
  void changed({Object? wrongKey, Sound? sound, Sound? wrongSound}) {
    setState(() {
      if (wrongKey != null) wrongFlash = (wrongKey, t);
      if (_endAt != null || _abschlussAm != null) return;
      if (p.solved) {
        // RN1-03: Ein gelöstes Rätsel zählt immer. Ab jetzt steht die
        // Spiel-Uhr, bis das Rätsel geschlossen ist (`puzzleSolved` gibt
        // sie frei): Der Nebel holt das Kind in der Pause nicht ein.
        widget.onPause?.call(true);
        final pause = loesungsPause;
        if (pause > 0) {
          _abschlussAm = t + pause;
          beiGeloest();
          return;
        }
        _gewonnen();
      } else if (p.failed && manuellesEnde) {
        // Auflösung statt Scheitern-Banner (8.8.2): kein Strafton, die
        // Spiel-Uhr steht, das Kind beendet selbst.
        aufloesung = true;
        widget.onPause?.call(true);
        onAufgeloest();
      } else if (p.failed) {
        banner = failText;
        _endAt = t + 1.6;
        Sfx.play(Sound.fail);
        final id = scheiternId(p.type.name);
        _spracheAm(() => Sprache.sage(id));
      } else if (wrongKey != null) {
        Sfx.play(wrongSound ?? Sound.wrong);
        // Sanfter Effekt bei jedem Fehler, Sprache selten (6.2).
        final id = _fehlerRegel.fehler(t);
        if (id != null) Sprache.sageFehler(fehlerSatz(id));
      } else {
        _fehlerRegel.richtig();
        if (sound != null) Sfx.play(sound);
      }
    });
  }

  /// Gelöst: Banderole „Geschafft!“, fanfare, Lob (nach [loesungsPause]).
  void _gewonnen() {
    banner = 'Geschafft!';
    _endAt = t + 0.9;
    Sfx.play(Sound.solved);
    // Lob nur am Ende (6.2), 400 ms nach der Fanfare; `lob_ohne_hilfe`
    // nur bei Lösung ohne Hilfe.
    if (lobSelbst) return;
    final ohneHilfe = !p.mitHilfe;
    _spracheAm(
      () => Sprache.sageLob(
        LobWaehler.geteilt.naechstes(),
        ohneHilfe: ohneHilfe,
      ),
    );
  }

  void _spracheAm(VoidCallback aktion) {
    _abschlussSprache = true;
    _sprichAm = t + _wirkungsAbstand;
    _sprichAktion = aktion;
  }

  bool isFlashing(Object key) {
    final f = wrongFlash;
    return f != null && f.$1 == key && t - f.$2 < 0.45;
  }

  bool get finished => _endAt != null || _abschlussAm != null;

  String get failText => 'Noch mal!';

  /// Scheitern ohne Auto-Weiter (Code-Knacker: Auflösung bleibt stehen, bis
  /// das Kind „Neuer Code“ tippt).
  bool get manuellesEnde => false;

  /// Die Auflösung wird gezeigt (nur bei [manuellesEnde]).
  bool aufloesung = false;

  /// Hook: Auflösung beginnt (Sprache starten).
  void onAufgeloest() {}

  /// Text auf der Banderole (Code-Knacker: „Fast!“ in der Auflösung).
  String get titel => p.type.label;

  /// Das Kind beendet die Auflösung: neues Rätsel derselben Art.
  void beendeGescheitert() {
    if (_ended) return;
    _ended = true;
    widget.onPause?.call(false);
    widget.onFailed();
  }

  /// Fehler-Satz, der gesprochen wird (Waage: `fehler_waage`).
  String fehlerSatz(String id) => id;

  /// Zeichnet das Spiel in Bühnen-Koordinaten.
  void paintGame(Px g, double t);

  /// Tipp-Flächen und Texte.
  List<Widget> controls(Stage st);

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth / s;
        final h = box.maxHeight / s;
        buehnenBreite = w;
        buehnenHoehe =
            h - widget.topInset / s - widget.bottomInset / s - 74;
        final hilfeH = hilfeKnopfHoehe(s);
        final plusHilfe = hilfeH - helpRect.$4;
        final plusSpiel = hoeheExtra.toDouble();
        final extra = min(breiteExtra, maxBreiteExtra).toDouble();
        final hoehe = panelHeight + plusSpiel + plusHilfe;
        final freeTop = widget.topInset / s + 32;
        final freeBottom = h - widget.bottomInset / s - 42;
        final x0 = ((w - 128) / 2).floorToDouble();
        final oy =
            (freeTop +
                    max(0, (freeBottom - freeTop - hoehe) / 2) -
                    panelTop)
                .floorToDouble();
        final st = Stage(s, x0, oy);
        return Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder<double>(
                valueListenable: time,
                builder: (context, t, _) => CustomPaint(
                  painter: _PanelPainter(
                    this,
                    t,
                    s,
                    x0,
                    oy,
                    w,
                    freeTop,
                    freeBottom,
                    extra,
                    plusSpiel,
                    plusHilfe,
                  ),
                ),
              ),
            ),
            // Lage des Pergaments (nur für den dp-Test unsichtbar markiert).
            st.at(
              6 - extra,
              33,
              116 + 2 * extra,
              hoehe,
              const IgnorePointer(
                child: SizedBox.expand(key: ValueKey('pergament')),
              ),
            ),
            st.text(15, 41, 98, 11, titel, dark: false),
            if (intro) ...[
              st.at(
                12,
                118,
                104,
                56,
                IgnorePointer(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      kurz
                          ? minigameKurz(p.type)
                          : minigameIntro(p.type, erklaerungStufe(p.rang)),
                      textAlign: TextAlign.center,
                      style: pixelText(
                        s * 0.8,
                        color: darkText,
                      ).copyWith(height: 1.6),
                    ),
                  ),
                ),
              ),
              st.tap(
                const ValueKey('minigame-los'),
                kurz ? 6 : 24,
                182,
                kurz ? 70 : 80,
                26,
                startGame,
              ),
              st.text(
                kurz ? 10 : 30,
                188,
                kurz ? 62 : 68,
                14,
                'Los!',
                size: 1.4,
              ),
              // Spec 6.3: Lautsprecher links unten, liest die Erklärung neu.
              st.at(
                10,
                210,
                vorleseKnopfGroesse(s),
                vorleseKnopfGroesse(s),
                VorleseKnopf(s: s, onTap: _sageErklaerung),
              ),
              if (kurz) ...[
                st.at(
                  80,
                  182,
                  42,
                  26,
                  Semantics(
                    button: true,
                    label: 'Erklären',
                    child: GestureDetector(
                      key: const ValueKey('minigame-erklaeren'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Sfx.play(Sound.tap);
                        setState(() => langErzwungen = true);
                        _sageErklaerung();
                      },
                    ),
                  ),
                ),
                st.text(84, 188, 34, 14, '?', size: 1.4),
              ],
            ] else
              ...controls(st),
            if (!intro)
              st.tap(
                const ValueKey('hilfe'),
                helpRect.$1,
                helpRect.$2 + plusSpiel,
                helpRect.$3,
                hilfeH,
                askHelp,
              ),
            if (!intro)
              st.wrapText(
                helpRect.$1 + 19,
                helpRect.$2 + 2.5 + plusSpiel + (plusHilfe / 2).floor(),
                helpRect.$3 - 28,
                14,
                _helpLabel,
                size: 0.8,
                color: canAskHelp || helperStart != null ? null : dimText,
              ),
            if (helperStart != null)
              st.at(
                0,
                0,
                128,
                266,
                const AbsorbPointer(child: SizedBox.expand()),
              ),
            if (banner != null) ...[
              st.at(
                0,
                0,
                128,
                266,
                const AbsorbPointer(child: SizedBox.expand()),
              ),
              st.text(14, 120, 100, 18, banner!, dark: false, size: 1.6),
            ],
            if (breathing)
              Positioned.fill(
                child: BreathingCard(
                  key: const ValueKey('atem-hilfe'),
                  scale: s,
                  buddy: widget.buddy,
                  breaths: 2,
                  // Die Anleitung kam schon mit `hilfe_knopf` (askHelp).
                  start: const [],
                  title: 'Erst atmen, dann hilft $_helperName',
                  topInset: widget.topInset,
                  bottomInset: widget.bottomInset,
                  onDone: _breathDone,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PanelPainter extends CustomPainter {
  _PanelPainter(
    this.state,
    this.t,
    this.s,
    this.x0,
    this.oy,
    this.w,
    this.freeTop,
    this.freeBottom,
    this.extra,
    this.plusSpiel,
    this.plusHilfe,
  );

  final MinigameViewState state;
  final double t;

  /// Zierzeit: steht bei „Animationen entfernen“ still (ux-spec 2.7,
  /// R2b-09). Die Spiel-Uhr läuft über `t` weiter.
  double get zt => animationenAus ? 0 : t;
  final double s;
  final double x0;
  final double oy;
  final double w;
  final double freeTop;
  final double freeBottom;

  /// Pergament breiter (je Seite) und höher (Spiel, Hilfe-Leiste).
  final double extra;
  final double plusSpiel;
  final double plusHilfe;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(s);
    // Level abdunkeln, Uhr und Schilder bleiben sichtbar.
    canvas.drawRect(
      Rect.fromLTRB(0, freeTop - 2, w, freeBottom + 1),
      Paint()
        ..shader = ImageShader(
          _ditherImage,
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.none,
        ),
    );
    canvas.translate(x0, oy);
    final g = Px(canvas);
    // Pergament (panelBg aus v5)
    final e = extra;
    final hoehe = panelHeight + plusSpiel + plusHilfe;
    g.rect(6 - e, 33, 116 + 2 * e, hoehe, inkC);
    g.rect(7 - e, 34, 114 + 2 * e, hoehe - 2, hex('#8a5a32'));
    g.rect(7 - e, 34, 114 + 2 * e, 1, hex('#b07a48'));
    g.rect(10 - e, 37, 108 + 2 * e, hoehe - 8, inkC);
    g.rect(11 - e, 38, 106 + 2 * e, hoehe - 10, parchC);
    g.rect(11 - e, 38, 106 + 2 * e, 1, hex('#e3cc9a'));
    for (var i = 0; i < 130; i++) {
      g.px(
        12 - e + hash2(i, 1) % (104 + 2 * e.round()),
        40 + hash2(i, 2) % (197 + (plusSpiel + plusHilfe).round()),
        parchDC,
      );
    }
    final unten = plusSpiel + (plusHilfe / 2).floorToDouble();
    g.image(starSprite.image, 14 - e, 229 + unten);
    g.image(starSprite.image, 107 + e, 229 + unten);
    // Trennlinie zur Hilfe-Leiste
    for (var x = 16 - e; x < 112 + e; x += 3) {
      g.px(x, 216 + plusSpiel, bevelC);
    }
    final red = hex('#b8443f');
    g.rect(10, 42, 6, 12, red);
    g.rect(112, 42, 6, 12, red);
    g.rect(14, 39, 100, 15, inkC);
    g.rect(15, 40, 98, 13, hex('#e0605a'));
    g.rect(15, 40, 98, 1, hex('#f08a82'));
    g.rect(15, 51, 98, 2, red);

    if (state.intro) {
      _introArt(g);
      if (state.kurz) {
        pixelButton(g, 6, 182, 70, 26, fill: '#ffe08a');
        pixelButton(g, 80, 182, 42, 26);
      } else {
        pixelButton(g, 24, 182, 80, 26, fill: '#ffe08a');
      }
    } else {
      state.paintGame(g, zt);
      _helpBar(g);
      _helper(g);
    }

    if (state.banner != null) {
      final solved = state.p.solved;
      g.rect(14, 112, 100, 34, inkC);
      g.rect(15, 113, 98, 32, solved ? hex('#3c9f5a') : hex('#d9607e'));
      g.rect(15, 113, 98, 1, solved ? hex('#7fe08a') : hex('#ff9fbe'));
      for (var k = 0; k < 8; k++) {
        final a = zt * 2 + k * pi / 4;
        sparkle(
          g,
          (64 + cos(a) * 56).round(),
          (129 + sin(a) * 26).round(),
          ((zt * 4).floor() + k).isEven,
        );
      }
    }
    g.flush();
    canvas.restore();
  }

  /// Kleines Bild zur Erklärung, je Minigame.
  void _introArt(Px g) {
    final bob = (zt * 2).floor() % 2;
    switch (state.p.type) {
      case MinigameType.rechnen:
        for (var i = 0; i < 3; i++) {
          g.image(symbolSprites[0].image, 34 + i * 12.0, 70);
        }
        glyph(
          g,
          ['..#..', '..#..', '#####', '..#..', '..#..'],
          72,
          72,
          '#4a2f1b',
        );
        for (var i = 0; i < 2; i++) {
          g.image(symbolSprites[1].image, 80 + i * 12.0, 70);
        }
      case MinigameType.lichterAus:
        for (var i = 0; i < 3; i++) {
          final sp = (i == 1) == ((t * 1.2).floor().isEven)
              ? starAwake
              : starAsleep;
          g.rect(36 + i * 20.0, 66, 16, 16, hex('#22324a'));
          g.image(sp.image, 38 + i * 20.0, 68);
        }
      case MinigameType.wasKommt:
        for (var i = 0; i < 4; i++) {
          g.image(symbolSprites[i.isEven ? 0 : 1].image, 30 + i * 14.0, 70);
        }
        glyph(
          g,
          ['.##.', '#..#', '..#.', '.#..', '....', '.#..'],
          92,
          72,
          '#4a2f1b',
        );
      case MinigameType.spieluhr:
        for (var i = 0; i < 4; i++) {
          final on = (t * 2).floor() % 4 == i;
          g.rect(28 + i * 19.0, 66, 16, 16, on ? hex('#fff6c2') : beigeDC);
          g.image(symbolSprites[i].image, 31 + i * 19.0, 69);
        }
        glyph(g, noteGlyph, 104, 62 - bob.toDouble(), '#4a2f1b');
      case MinigameType.wortraten:
        for (var i = 0; i < 4; i++) {
          g.image(candleLit.image, 40 + i * 13.0, 60 - (i == bob ? 1 : 0));
        }
        g.image(candleOut.image, 92, 66);
      case MinigameType.codeKnacker:
        for (var i = 0; i < 4; i++) {
          g.image(gemSprites[i].image, 36 + i * 13.0, 70);
        }
        g.rect(92, 68, 5, 5, hex('#5b3b20'));
        g.rect(93, 69, 3, 3, hex('#111111'));
        g.rect(92, 75, 5, 5, hex('#5b3b20'));
        g.rect(93, 76, 3, 3, hex('#ffffff'));
      case MinigameType.sudoku:
        for (var i = 0; i < 4; i++) {
          g.rect(40 + (i % 2) * 14.0, 62 + (i ~/ 2) * 14.0, 13, 13, beigeC);
          g.image(
            symbolSprites[i].image,
            41 + (i % 2) * 14.0,
            63 + (i ~/ 2) * 14.0,
          );
        }
        g.image(symbolSprites[2].image, 76, 70 - bob.toDouble());
      case MinigameType.schiebepuzzle:
        for (var i = 0; i < 4; i++) {
          final x = 46 + (i % 2) * 17.0, y = 62 + (i ~/ 2) * 17.0;
          if (i == 3) {
            g.rect(x, y, 16, 16, hex('#3a2412'));
          } else {
            g.rect(x, y, 16, 16, inkC);
            g.rect(x + 1, y + 1, 14, 14, i == 1 ? goldC : hex('#c98a3c'));
            g.rect(x + 1, y + 1, 14, 1, hex('#ffe9a8'));
          }
        }
      case MinigameType.rohre:
        g.rect(30, 74, 68, 5, hex('#bdb3a7'));
        g.rect(30, 74, 24 + (bob * 4), 5, hex('#ff9a5c'));
        g.image(symbolSprites[0].image, 17, 71);
        g.rect(100, 70, 9, 12, hex('#e6d3a3'));
      case MinigameType.waage:
        g.rect(63, 66, 2, 26, hex('#74492a'));
        g.rect(36, 68 + bob, 56, 3, hex('#8d6136'));
        g.rect(34, 80 - bob, 18, 5, hex('#ff9a5c'));
        g.rect(76, 80 + bob, 18, 5, hex('#ff9a5c'));
      case MinigameType.memory:
        for (var i = 0; i < 4; i++) {
          final x = 38 + i * 15.0;
          g.rect(x, 64, 13, 16, inkC);
          g.rect(x + 1, 65, 11, 14, i == 1 ? parchC : hex('#8d6136'));
          if (i == 1) g.image(symbolSprites[1].image, x + 1, 67);
        }
      case MinigameType.logik:
        g.image(symbolSprites[0].image, 38, 70);
        glyph(g, neqGlyph, 52, 73, '#2b1c12');
        g.image(houseSprites[0].image, 62, 70);
        g.image(symbolSprites[1].image, 78, 70);
        glyph(g, checkGlyph, 90, 72, '#3c9f5a');
      case MinigameType.schatten:
        zeichneSchattenErklaerung(g, zt);
      case MinigameType.wasPasstNicht:
        zeichneWpnErklaerung(g, zt);
      case MinigameType.spiegel:
        zeichneSpiegelErklaerung(g, zt);
      case MinigameType.sternbild:
        zeichneSternbildErklaerung(g, zt);
    }
    for (var k = 0; k < 4; k++) {
      final a = zt * 1.5 + k * pi / 2;
      sparkle(
        g,
        (64 + cos(a) * 46).round(),
        (78 + sin(a) * 18).round(),
        ((zt * 3).floor() + k).isEven,
      );
    }
  }

  void _helpBar(Px g) {
    final (x, y0, w, _) = helpRect;
    final y = y0 + plusSpiel;
    final h = helpRect.$4 + plusHilfe;
    final can = state.canAskHelp;
    pixelButton(
      g,
      x,
      y,
      w,
      h,
      disabled: !can && state.helperStart == null,
      fill: can ? KinderFarben.aktionHex : null, // R1-09: kein Blau als Akzent
    );
    final buddy = buddySprite(state.widget.buddy);
    g.image(buddy.image, x + 2, y + 1 + (plusHilfe / 2).floorToDouble());
    // Ein Punkt je Hilfe, die für die Reise übrig ist (D15). Bis 2 Punkte in
    // einer Reihe, bei 4 (Kinder unter 6, D16) als 2×2-Raster, damit alle
    // im Knopf Platz haben.
    zeichneHilfePunkte(
      g,
      x: x + w - 12,
      y: y,
      max: state.widget.hilfenMax,
      rest: state.hilfenRest,
      dy: (plusHilfe / 2).floorToDouble(),
      innen: !can && state.helperStart == null
          ? hex('#bdb3a7')
          : can
          ? goldC
          : beigeC,
    );
  }

  /// Begleiter-Animation vor dem Lösungsbaustein (F9).
  void _helper(Px g) {
    final hs = state.helperStart;
    if (hs == null) return;
    final k = ((t - hs) / MinigameViewState.helperDauer).clamp(0.0, 1.0);
    final buddy = buddySprite(state.widget.buddy);
    final x = 14 + k * 34, y = 178 - sin(k * pi) * 10;
    switch (state.widget.buddy) {
      case Begleiter.schnuffi:
        final sniff = (t * 10).floor() % 2;
        g.image(buddy.image, x, y + sniff, scale: 2);
        for (var i = 0; i < 3; i++) {
          if (((t * 6).floor() + i).isEven) {
            g.rect(x + 34 + i * 3, y + 14 - i * 2, 2, 1, darkText);
          }
        }
      case Begleiter.baeri:
        g.image(buddy.image, x, y, scale: 2);
        for (var i = 0; i < 3; i++) {
          final ph = (t * 0.9 + i * 0.33) % 1;
          glyph(
            g,
            heart,
            x + 30 + i * 5,
            y - (ph * 18).roundToDouble(),
            '#ff8fb0',
          );
        }
      case Begleiter.robi:
        g.image(buddy.image, x, y, scale: 2);
        final sy = 58 + ((t - hs) * 140) % 150;
        g.rect(13, sy, 102, 1, hex('#7ff0ff'));
        g.rect(13, sy + 1, 102, 1, hex('#7ff0ff').withValues(alpha: 0.4));
    }
    for (var i = 0; i < 6; i++) {
      final a = t * 3 + i * pi / 3;
      sparkle(
        g,
        (64 + cos(a) * 30 * k).round(),
        (120 + sin(a) * 30 * k).round(),
        ((t * 5).floor() + i).isEven,
      );
    }
  }

  @override
  bool shouldRepaint(_PanelPainter old) => true;
}

/// Knopf mit Zustand: normal, gedrückt (richtig), falsch (rötlich).
void stateButton(
  Px g,
  double x,
  double y,
  double w,
  double h, {
  bool good = false,
  bool bad = false,
  bool flash = false,
}) {
  pixelButton(
    g,
    x,
    y,
    w,
    h,
    pressed: good || bad,
    fill: flash || bad ? '#e9c4c0' : (good ? '#cfe9c4' : null),
  );
}

/// Hilfe-Vorrat als Punkte (D15/D16, R5-02): vorhandene Hilfe = voller dunkler
/// Punkt, verbrauchte = nur Ring (innen die Knopffarbe [innen]). So liest sich
/// „voll“ als gefüllt, nicht umgekehrt. [x]/[y]: links oben des ersten Punkts.
void zeichneHilfePunkte(
  Px g, {
  required double x,
  required double y,
  required int max,
  required int rest,
  required Color innen,
  double dy = 0,
}) {
  letzteHilfePunkte = (max: max, rest: rest);
  for (var i = 0; i < max; i++) {
    final px = x + (max > 2 ? i % 2 : i) * 5;
    final py = y + (max > 2 ? 4 + (i ~/ 2) * 6 : 7) + dy;
    g.rect(px, py, 4, 4, inkC);
    if (i >= rest) g.rect(px + 1, py + 1, 2, 2, innen);
  }
}
