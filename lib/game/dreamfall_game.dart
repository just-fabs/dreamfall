import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/level_wahl.dart';
import 'package:dreamfall/core/tor_ansicht.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/game/nebel_stau.dart';
import 'package:dreamfall/game/sternchen.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/game/versteck_fund.dart';
import 'package:dreamfall/game/wegweiser.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart' show animationenAus;
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Ansage einer Laterne, eines Schäfchens oder des Verstecks (11.2 bis 11.4): Text, obere linke Ecke in Bildschirm-Pixeln
/// und ob der Text gerade gewechselt hat, also vorgelesen wird.
typedef DingAnsage = ({String text, Offset ort, bool ansagen});

/// Daten für das HUD. Gleichheit verhindert, dass das HUD jeden Frame
/// neu gebaut wird.
@immutable
class HudData {
  const HudData({
    required this.level,
    required this.seconds,
    required this.solved,
    required this.total,
    this.started = false,
    this.segments = 12,
    this.atemAvailable = false,
    this.grummelStufe = 0,
    this.sterne = 0,
    this.zaehlerMs,
    this.fluege = const [],
    this.wegweiser,
    this.wegweiserOrt = Offset.zero,
    this.tor,
    this.torOrt = Offset.zero,
    this.laternen = const [],
    this.schaefchen = const [],
    this.versteck,
  });

  final int level;
  final int seconds;
  final int solved;
  final int total;
  final bool started;

  /// Leuchtende Abschnitte der Zeitleiste (0–12, wie im Mockup).
  final int segments;

  /// Atem-Pause in diesem Level noch frei.
  final bool atemAvailable;

  /// Grummels Entwicklungsstufe im Level (0–8, ux-spec 4.1).
  final int grummelStufe;

  /// Zähler der Mut-Sterne unterwegs: gefundene Sternchen und am Tor
  /// abgegebene Schäfchen (0 = unsichtbar, höchstens 4). Springt erst, wenn
  /// der Stern im Zähler ankommt (9.3, Phase 3).
  final int sterne;

  /// Millisekunden seit dem Ankommen, solange der Stern im Zähler hüpft
  /// (Phase 3, 0–200 ms), sonst `null`.
  final int? zaehlerMs;

  /// Sterne im Flug zum Zähler (Phase 2, auf der HUD-Ebene).
  final List<SternFlug> fluege;

  /// Ansage des Wegweisers („Kristall: oben“), solange er an ist. Ändert sich
  /// nur, wenn sich Ziel oder Richtung ändern (9.4).
  final String? wegweiser;

  /// Obere linke Ecke des Wegweiser-Schilds (Bildschirm-Pixel), für den
  /// Fokus-Rahmen der Ansage.
  final Offset wegweiserOrt;

  /// Semantik des Tors („Tor, zu“ / „Tor, offen“, 9.5), `null` ohne Tor.
  /// Ändert sich nur beim Wechsel; so sagt das HUD nur dann etwas an.
  final String? tor;

  /// Obere linke Ecke der Tor-Kachel beim letzten Wechsel (Bildschirm-Pixel).
  final Offset torOrt;

  /// Semantik der Laternen, je Laterne ein Platz (`null` unter dem Nebel).
  /// Ändert sich wie [tor] nur beim Wechsel.
  final List<DingAnsage?> laternen;

  /// Dasselbe für die Schäfchen.
  final List<DingAnsage?> schaefchen;

  /// Dasselbe für Grummel im Versteck.
  final DingAnsage? versteck;

  @override
  bool operator ==(Object other) =>
      other is HudData &&
      other.level == level &&
      other.seconds == seconds &&
      other.solved == solved &&
      other.total == total &&
      other.started == started &&
      other.segments == segments &&
      other.atemAvailable == atemAvailable &&
      other.grummelStufe == grummelStufe &&
      other.sterne == sterne &&
      other.zaehlerMs == zaehlerMs &&
      listEquals(other.fluege, fluege) &&
      other.wegweiser == wegweiser &&
      other.wegweiserOrt == wegweiserOrt &&
      other.tor == tor &&
      other.torOrt == torOrt &&
      listEquals(other.laternen, laternen) &&
      listEquals(other.schaefchen, schaefchen) &&
      other.versteck == versteck;

  @override
  int get hashCode => Object.hash(
    level,
    seconds,
    solved,
    total,
    started,
    segments,
    atemAvailable,
    grummelStufe,
    sterne,
    zaehlerMs,
    wegweiser,
    wegweiserOrt,
    tor,
    torOrt,
    Object.hashAll(laternen),
    Object.hashAll(schaefchen),
    versteck,
  );
}

abstract final class Overlays {
  static const hud = 'hud';
  static const caught = 'caught';
  static const puzzle = 'puzzle';
  static const atem = 'atem';
  static const won = 'won';

  /// 4.4: Gutes Ende wählen (3 Karten).
  static const ende = 'ende';

  /// 4.5: Zwischensequenz „Grummel verändert sich“.
  static const zwischen = 'zwischen';

  /// 4.7: Finale nach Level 16.
  static const finale = 'finale';

  /// 4.8: Abspann.
  static const abspann = 'abspann';
  static const pause = 'pause';
}

class DreamfallGame extends FlameGame with KeyboardEvents {
  DreamfallGame({
    this.gruselstufe = Gruselstufe.kuscheltier,
    this.balancing = const Balancing(),
    this.albtraumName = 'Grummel',
    this.playerName = '',
    this.figur = Figur.junge,
    this.haarfarbe = Haarfarbe.braun,
    this.begleiter = Begleiter.schnuffi,
    this.grummelStufe = 0,
    this.letztesItem,
    Set<String> besitz = const {},
    Map<ItemSlot, String> getragen = const {},
    this.beschenkteLevel = const {},
    this.ueberspringbar = false,
    int startLevel = 1,

    /// Alter des Kindes (4–9): Startrang, Level-Bonus und „Lichter aus“ ab 8
    /// (UX-Spec (Vault) 8.7).
    this.alter = 7,

    /// Aus dem Profil: bestimmen, welche zwei Spiele je Level kommen
    /// (`mischPlan`, ux-spec 10.7). Ohne Profil feste Standardwerte.
    this.mischSeed = LevelPlan.standardMischSeed,
    this.durchlauf = 0,
    this.neueSpieleAb,
    int? seed,
    DifficultyTracker? difficultyTracker,
    Map<MinigameType, int>? erklaerungen,
    this.onRaetselBeendet,
    this.onErklaerung,
    this.hinweiseGesehen = 0,
    this.onHinweiseGezaehlt,
    this.torHinweise = 0,
    this.onTorHinweisGezaehlt,
    this.laterneHinweise = 0,
    this.onLaterneHinweisGezaehlt,
    this.schafHinweise = 0,
    this.onSchafHinweisGezaehlt,
    this.versteckHinweise = 0,
    this.onVersteckHinweisGezaehlt,
    this.onLevelEnde,
    this.onAbspannFertig,
    int? hilfen,
    this.onHilfeGenutzt,
  }) : _rng = Random(seed),
       _besitz = {...besitz},
       _getragen = {...getragen},
       level = startLevel,
       hilfen = (hilfen ?? hilfenMaxFuer(alter)).clamp(0, hilfenMaxFuer(alter)),
       difficulty = difficultyTracker ?? DifficultyTracker(alter: alter),
       erklaerungen = {
         for (final t in MinigameType.values) t: erklaerungen?[t] ?? 0,
       };

  final Gruselstufe gruselstufe;
  final Balancing balancing;

  /// Alter des Kindes (4–9).
  final int alter;
  final int mischSeed;
  final int durchlauf;
  final int? neueSpieleAb;
  final String albtraumName;

  /// Name des Kindes aus der Auswahl (leer, wenn übersprungen).
  final String playerName;
  final Figur figur;
  final Haarfarbe haarfarbe;
  final Begleiter begleiter;

  /// Gespeicherte Grummel-Stufe des Profils (0–8, ux-spec 3.11).
  final int grummelStufe;

  /// Gewähltes gutes Ende des vorigen Levels (4.4: nicht noch einmal
  /// anbieten).
  final String? letztesItem;

  /// Items im Schatzkästchen und aktuell getragene (für die Auswahl,
  /// 8.5.3). Die Auswahl im Spiel schreibt die Wahl hier fort.
  Set<String> _besitz;
  Map<ItemSlot, String> _getragen;

  /// Level, die in dieser Reise schon ein Geschenk gaben (4.6): dort gibt
  /// es keine Wahl mehr.
  final Set<int> beschenkteLevel;

  /// „Überspringen“ in Zwischensequenz und Finale (4.5/4.7/4.9): erst ab der
  /// zweiten Reise, also sobald das Profil den Abspann einmal gesehen hat.
  final bool ueberspringbar;
  final Random _rng;

  /// Sichtbare Breite in Welt-Pixeln. Wie im Mockup: das 3 Zellen breite
  /// Labyrinth plus ein Streifen Kartenrand auf jeder Seite.
  static const viewWidth = 168.0;

  /// Höhe der Holzschilder in Welt-Pixeln (oben inkl. Zeitleiste).
  static const hudTop = 32.0;
  static const hudBottom = 42.0;

  int level;
  late int _seed = _rng.nextInt(1 << 31);
  late LevelSession session;
  late WorldLayout layout;
  late DreamWorld dreamWorld;
  late PlayerComponent _player;
  late FlashComponent _flash;

  /// Schwierigkeit je Minigame, passt sich während des Spielens an. Mit
  /// Profil kommt der Startwert aus dem Alter (ux-spec 3.13), ohne Profil
  /// (Tests) aus dem Level.
  final DifficultyTracker difficulty;

  /// Zähler „Los!“ je Minigame (F33): ab dem 3. Mal Kurzversion.
  final Map<MinigameType, int> erklaerungen;

  /// Rätsel beendet (gelöst oder gescheitert): neue Stufen je Minigame.
  final void Function(Map<MinigameType, int> stufen)? onRaetselBeendet;

  /// „Los!“ nach der Erklärung getippt.
  final void Function(MinigameType type)? onErklaerung;

  /// Zähler `hinweiseGesehen` des Profils (ux-spec 6.2): Level mit
  /// Sprach-Hinweisen, die das Profil schon hatte. Steigt, sobald in einem
  /// Level tatsächlich ein Hinweis zu hören war (R3-03) — nicht schon beim
  /// Betreten.
  int hinweiseGesehen;

  /// Ein Hinweis war hörbar; [level] ist das Level, in dem er lief (wird im
  /// Profil als `max(bisher, level)` gespeichert, R3-03).
  final void Function(int level)? onHinweiseGezaehlt;

  /// Zähler `torHinweise` des Profils (UX-Spec 9.5): Level, in denen
  /// `level_tor_auf` lief. Steigt am Levelende um 1, wenn der Satz lief.
  int torHinweise;

  /// Das Levelende zählt `torHinweise` hoch (Wert nach dem Zählen).
  final void Function(int torHinweise)? onTorHinweisGezaehlt;

  /// Zähler des Profils wie [torHinweise] (UX-Spec 11.8): Level, in denen
  /// `level_laterne`, ein `level_schaf_*` bzw. `versteck_start` lief.
  int laterneHinweise;
  int schafHinweise;
  int versteckHinweise;

  /// Das Levelende zählt den Zähler hoch (Wert nach dem Zählen).
  final void Function(int laterneHinweise)? onLaterneHinweisGezaehlt;
  final void Function(int schafHinweise)? onSchafHinweisGezaehlt;
  final void Function(int versteckHinweise)? onVersteckHinweisGezaehlt;

  /// Level-Ende gespeichert (UX-Spec (Vault) 8.10: „Item gewählt“): Level,
  /// Mut-Sterne dieses Durchgangs (0–4), die ID des Items (`null` bei einem
  /// Level ohne Geschenk), gefundene Sternchen und Schäfchen (je 0–2).
  final void Function(
    int level,
    int sterne,
    String? itemId,
    int funde,
    int schaefchen,
  )?
  onLevelEnde;

  /// Abspann zu Ende (4.9): Reise zählt, Mut-Buch kommt.
  final void Function()? onAbspannFertig;

  /// Ablauf des Levelendes (4.3), `null` solange das Level läuft.
  LevelEnde? levelEnde;

  /// IDs der zuletzt angebotenen 3 Items (8.5.3).
  Set<String> _letzteAngebote = {};

  /// Fester Zufall für die End-Auswahl, damit die Level-Seeds der Rätsel
  /// unverändert bleiben.
  late final Random _endeRng = Random(_seed ^ 0x5eed1e);

  /// Aktuell getragene Items je Slot (8.5.1), z. B. für die Auswahl.
  Map<ItemSlot, String> get getragen => Map.unmodifiable(_getragen);

  /// Das Schatzkästchen in Reihenfolge des Erhalts (Abspann, 8.5.7).
  List<String> get kasten => List.unmodifiable(_besitz);

  /// Hand-Item, das das Nachtlicht im Finale ersetzt hat (`item_ersetzt`,\n  /// 8.5.7), sonst `null`.
  Item? nachtlichtErsetzt;

  /// Im Level sichtbare Grummel-Stufe: Level-Wert, gedeckelt durch das
  /// Profil (4.1).
  int get levelGrummelStufe => levelStufe(level, grummelStufe);

  /// Hilfen, die für den Rest der Reise übrig sind (D15/D16, 0 bis [hilfenMax]). Das Profil
  /// speichert jede Änderung über [onHilfeGenutzt] und das Levelende.
  int hilfen;

  /// Höchstwert des Vorrats für das Alter des Profils (D16).
  int get hilfenMax => hilfenMaxFuer(alter);

  /// Eine Hilfe wurde verbraucht: das Profil speichert den neuen Vorrat.
  final VoidCallback? onHilfeGenutzt;

  /// Das gerade geschaffte Weltende hat eine Hilfe zurückgegeben.
  bool hilfeErstattet = false;

  /// Das Rätsel wurde mit der Hilfe gelöst (vom Minigame-Screen).
  void hilfeGenutzt() {
    if (hilfen <= 0) return;
    hilfen--;
    onHilfeGenutzt?.call();
  }

  /// Gerade offenes Minigame (null = keins).
  Puzzle? currentPuzzle;

  /// Mut-Sterne: 1 pro gelöstem Rätsel, 1 extra ganz ohne Hilfe (F22).
  /// Grundlage fürs spätere Mut-Buch.
  int mutSterne = 0;
  bool _doorWasOpen = false;

  late TorComponent _tor;

  /// Zeit des Tors beim letzten Bild, für die Töne `pling` (750) und `door`
  /// (1000) beim Überschreiten.
  double? _torMsVorher;

  // ------------------------------------------ Tor: Sprache und Wegweiser

  /// Sprach-Regeln am Tor für diesen Durchgang (ein Neustart beginnt neu).
  TorSprachRegel _torRegel = TorSprachRegel();

  /// Die Figur war nach dem Öffnen schon im oberen Raum: „Lauf nach oben!“
  /// entfällt in diesem Durchgang (RG-06), `torHinweise` steigt dafür nicht.
  bool _torAufEntfallen = false;

  /// `level_tor_auf` lief in diesem Level (bleibt über Neustarts).
  bool _torAufGesprochen = false;

  /// `torHinweise` am Levelanfang: Der Satz läuft nur, solange er < 3 war.
  int _torHinweiseVorLevel = 0;

  /// Sprach-Regeln zu Laterne, Schäfchen und Versteck für dieses Level.
  late AufgabenSprachRegel _aufgabenRegel;

  /// Einmalige Anlässe für den Wegweiser, im nächsten Bild verbraucht.
  bool _torStartet = false;
  bool _torBlitz = false;
  bool _stupserWegweiser = false;

  bool _wasStarted = false;
  int mutSterneLevel = 0;

  // -------------------------------------------- Sprach-Hinweise (Spec 6.2)

  /// Level, für das der Zähler schon gezählt hat (Neustart zählt nicht neu).
  int? _hinweisLevel;

  /// Zählerstand vor diesem Level: Hinweise gibt es nur, solange er unter
  /// [levelHinweiseMax] war.
  int _hinweiseVorLevel = 0;

  /// In diesem Level schon gesprochene oder geplante Hinweise.
  final Set<LevelHinweis> _hinweisGeplant = {};

  /// R3-03: In diesem Level wurde der Zähler schon fortgeschrieben.
  bool _hinweisGezaehlt = false;

  /// Wartende Hinweise: Rest der Wartezeit in Sekunden.
  final List<({LevelHinweis hinweis, double rest})> _hinweiseWartend = [];

  /// Neues Level: Hinweise für dieses Level planen. Der Zähler wird **nicht**
  /// hier fortgeschrieben, sondern erst, wenn ein Hinweis wirklich läuft
  /// ([_hinweisGehoert]) — sonst verbraucht der Weg Pause → Mut-Buch →
  /// „Weiter träumen“ (neue Spielinstanz, gleiches Level) einen Zähler, ohne
  /// dass das Kind etwas gehört hat (R3-03/B-Runde 3).
  void _hinweiseNeuesLevel() {
    if (_hinweisLevel != level) {
      _hinweisLevel = level;
      _torAufGesprochen = false;
      _torHinweiseVorLevel = torHinweise;
      _aufgabenRegel = AufgabenSprachRegel(
        laterneHinweise: laterneHinweise,
        schafHinweise: schafHinweise,
        versteckHinweise: versteckHinweise,
      );
      _hinweiseVorLevel = hinweiseGesehen;
      _hinweisGeplant.clear();
      _hinweisGezaehlt = false;
      _hinweiseWartend.clear();
      _hinweisPlanen(LevelHinweis.start, nach: 0.5);
    }
  }

  /// Ein Hinweis war zu hören: Zähler einmal je Level fortschreiben. Der
  /// gespeicherte Wert ist das Maximum aus bisherigem Stand und Level, damit
  /// ein Level genau einmal zählt (auch nach einem Neustart desselben Levels).
  void _hinweisGehoert() {
    if (_hinweisGezaehlt) return;
    if (hinweiseGesehen >= levelHinweiseMax) return;
    _hinweisGezaehlt = true;
    hinweiseGesehen = max(hinweiseGesehen, level);
    onHinweiseGezaehlt?.call(level);
  }

  /// Plant einen Hinweis (höchstens einmal je Level), wenn er laut Spec 6.2
  /// in diesem Level erlaubt ist.
  void _hinweisPlanen(LevelHinweis h, {double nach = 0}) {
    if (_hinweisGeplant.contains(h)) return;
    if (!levelHinweisErlaubt(
      h,
      level: level,
      hinweiseGesehen: _hinweiseVorLevel,
    )) {
      return;
    }
    _hinweisGeplant.add(h);
    // Ein neuer Satz ersetzt den alten: der Nebel-Hinweis verdrängt einen
    // noch wartenden Start-Hinweis.
    if (h == LevelHinweis.nebel) {
      _hinweiseWartend.removeWhere((w) => w.hinweis == LevelHinweis.start);
    }
    _hinweiseWartend.add((hinweis: h, rest: nach));
  }

  /// Lässt wartende Hinweise ablaufen. Gesprochen wird nur, wenn nichts
  /// anderes läuft (z. B. `taufe_fertig` über der Blende, ein Lob) und
  /// weder Minigame noch Pause offen sind (dort sprechen deren eigene Zeilen).
  void _hinweiseUpdate(double dt) {
    if (_hinweiseWartend.isEmpty) return;
    if (session.paused || currentPuzzle != null || pausiert) return;
    final w = _hinweiseWartend.first;
    final rest = w.rest - dt;
    if (rest > 0) {
      _hinweiseWartend[0] = (hinweis: w.hinweis, rest: rest);
      return;
    }
    if (Sprache.spricht) return;
    _hinweiseWartend.removeAt(0);
    // Stumm: der Hinweis wäre nicht hörbar → zählt auch nicht (R3-03).
    if (Sprache.stumm) return;
    Sprache.sage(levelHinweisId(w.hinweis));
    // R3-03: erst jetzt ist der Hinweis wirklich hörbar gewesen.
    _hinweisGehoert();
  }

  /// Atem-Pause: einmal pro Level (Konzept: Hilfe-Knopf & Atemübung).
  bool atemPauseUsed = false;
  MinigameType? _currentType;
  int _puzzleCounter = 0;

  /// Logische Pixel pro Welt-Pixel. Das HUD zeichnet im selben Raster.
  final pixelScale = ValueNotifier<double>(3);

  final hud = ValueNotifier<HudData>(
    const HudData(level: 1, seconds: 0, solved: 0, total: 0),
  );

  late final _kid = kidSprite(figur, haarfarbe);
  late final _buddy = buddySprite(begleiter);

  @override
  Color backgroundColor() => const Color(0xFF1A2D45);

  @override
  Future<void> onLoad() async {
    // Wegweiser (9.4): auf der Viewport-Ebene, also über Welt und Nebel; das
    // HUD ist ein Overlay darüber. Die Komponente bleibt über Level hinweg.
    camera.viewport.add(
      WegweiserComponent(() => wegweiser, () => camera.viewfinder.zoom),
    );
    _startLevel();
    overlays.add(Overlays.hud);
  }

  /// Zustand des Wegweisers; mit jedem Level neu (Neustart: wieder Kristall 1).
  WegweiserAnsicht wegweiser = WegweiserAnsicht();

  /// Sicherheitsrand des Geräts (Logisch-Pixel). Das HUD trägt ihn ein, weil
  /// es innerhalb der `SafeArea` liegt; der freie Bereich folgt ihm.
  EdgeInsets sicherheitsRand = EdgeInsets.zero;

  /// Freier Bereich in Bildschirm-Pixeln (9.1): unter der Zeitleiste
  /// (y = 30), über dem unteren Schild (Höhe − 40), innerhalb des Rands.
  Rect get freierBereich {
    final zoom = camera.viewfinder.zoom;
    final r = sicherheitsRand;
    return Rect.fromLTRB(
      r.left / zoom,
      r.top / zoom + 30,
      size.x / zoom - r.right / zoom,
      size.y / zoom - r.bottom / zoom - 40,
    );
  }

  /// Die Figur ist unterwegs: Die Uhren der Sprach-Regeln laufen.
  bool get _spracheAktiv =>
      session.status == LevelStatus.playing &&
      !session.paused &&
      currentPuzzle == null &&
      !pausiert &&
      !overlays.isActive(Overlays.atem);

  bool get _torAufErlaubt =>
      _torHinweiseVorLevel < torHinweiseMax &&
      !_torAufGesprochen &&
      !_torAufEntfallen;

  /// Sprach-Regeln am Tor (L3-12, L3-13): `level_tor_zu` beim ersten Stupser,
  /// `level_tor_auf` nach Lob-Kette plus 300 ms. Beide nur, wenn keine Stimme
  /// läuft. Gibt `true` zurück, wenn ein Satz gesprochen wurde.
  bool _torSpracheUpdate(double dt) {
    if (session.torOeffnenMs != null &&
        session.plan.maze.torReihe != null &&
        !session.plan.imUnterenRaum(session.mover.cell)) {
      _torAufEntfallen = true;
    }
    final id = _torRegel.update(
      dt * 1000,
      aktiv: _spracheAktiv,
      stumm: Sprache.stumm,
      spricht: Sprache.spricht,
      torOeffnet: session.torOeffnenMs != null,
      aufErlaubt: _torAufErlaubt,
    );
    if (id == null) return false;
    Sprache.sage(id);
    if (id == VoiceLine.levelTorAuf) _torAufGesprochen = true;
    return true;
  }

  /// Hinweissätze zu Laterne, Schäfchen und Versteck (11.5). Die Sätze am Tor
  /// gehen vor, auch ein `level_tor_auf`, das noch aussteht.
  void _aufgabenSpracheUpdate(double dt, {required bool torSatz}) {
    final versteck = session.versteck;
    final satz = _aufgabenRegel.update(
      dt * 1000,
      aktiv: _spracheAktiv,
      stumm: Sprache.stumm,
      spricht: Sprache.spricht,
      torSatzZuerst:
          torSatz || (session.torOeffnenMs != null && _torAufErlaubt),
      grummelVersteckt: versteck.aktiv && !versteck.gefunden,
    );
    if (satz == null) return;
    if (satz == AufgabenSatz.versteckStart) {
      Sprache.sageVersteckStart(albtraumName);
    } else {
      Sprache.sage(satz.id);
    }
  }

  /// Levelende: Jeder Zähler steigt um 1, wenn sein Satz lief (11.8).
  void _zaehleAufgabenHinweise() {
    if (_aufgabenRegel.laterneGehoert) {
      onLaterneHinweisGezaehlt?.call(++laterneHinweise);
    }
    if (_aufgabenRegel.schafGehoert) {
      onSchafHinweisGezaehlt?.call(++schafHinweise);
    }
    if (_aufgabenRegel.versteckGehoert) {
      onVersteckHinweisGezaehlt?.call(++versteckHinweise);
    }
  }

  /// Weltpunkt der Schild-Mitte, solange der Wegweiser auf das Tor zeigt: Ende
  /// des Lichtfadens, wenn das Tor außerhalb des Bildes liegt (L3-08).
  Offset? _fadenEndeAmWegweiser() {
    final z = wegweiser.ziel;
    if (z == null || z.art != WegweiserArt.tor || wegweiser.stufe == 0) {
      return null;
    }
    final zoom = camera.viewfinder.zoom;
    final pos = camera.viewfinder.position;
    const m = schildGroesse / 2;
    return Offset(
      wegweiser.ort.dx + m + pos.x - size.x / (2 * zoom),
      wegweiser.ort.dy + m + pos.y - size.y / (2 * zoom),
    );
  }

  void _wegweiserUpdate(double dt) {
    if (!hasLayout) return;
    final plan = session.plan;
    final ziel = wegweiserZiel(
      kristalle: plan.crystals,
      geloest: session.solved,
      tuer: plan.maze.exit,
      torUnten: plan.maze.torUnten,
      torOffen: session.torOffen,
      figurImUnterenRaum:
          plan.maze.torReihe == null ||
          session.mover.cell.y <= plan.maze.torReihe!,
    );
    // Beim Tor zählt die Tor-Kachel selbst (zwischen torUnten und torOben),
    // nicht die Zelle davor: Sichtbarkeit und Richtung (L3-15).
    final torKachel = layout.torKachel;
    final mitte = ziel.art == WegweiserArt.tor && torKachel != null
        ? Offset(
            layout.tileX(torKachel.$2) + 8.0,
            layout.tileY(torKachel.$1) + 8.0,
          )
        : layout.cellCenter(ziel.zelle.x.toDouble(), ziel.zelle.y.toDouble());
    final zielMitte = _bildschirmOrt(mitte);
    // Ausnahmen mit sofortigem Einschalten (9.4): Das Tor öffnet sich, oder
    // das Kind stupst am geschlossenen Tor an und Kristall 1 ist das Ziel.
    final WegweiserSofort? sofort = _torStartet && ziel.art == WegweiserArt.tor
        ? WegweiserSofort.torOeffnet
        : _stupserWegweiser &&
              ziel.art == WegweiserArt.kristall &&
              ziel.kristallNr == 1
        ? WegweiserSofort.stupser
        : null;
    final figur = _bildschirmOrt(
      layout.cellCenter(session.mover.x, session.mover.y),
    );
    final aktiv =
        session.started &&
        !_animRuht &&
        currentPuzzle == null &&
        !pausiert &&
        !overlays.isActive(Overlays.atem);
    wegweiser.update(
      dt * 1000,
      aktiv: aktiv,
      ruhig: animationenAus,
      ziel: ziel,
      zielKachel: Rect.fromCenter(center: zielMitte, width: 16, height: 16),
      frei: freierBereich,
      figur: figur,
      zielMitte: zielMitte,
      sofort: sofort,
      torBlitz: _torBlitz,
    );
    _torStartet = false;
    _torBlitz = false;
    _stupserWegweiser = false;
  }

  Rect _visible() => camera.visibleWorldRect;

  /// [wieder]: Neustart nach „eingeholt“ – Labyrinth, Kristalle, Weg und
  /// alle Plätze des abgebrochenen Durchgangs bleiben, nur Rätselzeiten und
  /// Zeitlimit folgen dem aktuellen Rang. Ein neues Level zieht seinen Seed
  /// neu, bis alle Dinge Platz haben ([waehleLevelPlan]).
  void _startLevel({LevelPlan? wieder}) {
    world.removeAll(world.children);
    final plan = wieder != null
        ? LevelPlan.mitRaetselzeiten(
            wieder,
            puzzleSeconds: LevelPlan.raetselSekunden(
              wieder.puzzleTypes,
              level: level,
              balancing: balancing,
              alter: alter,
              rangFor: _rangFuer,
            ),
            gruselstufe: gruselstufe,
            balancing: balancing,
          )
        : waehleLevelPlan(
            ersterSeed: _seed,
            erzeuge: (seed) => LevelPlan.generate(
              level: level,
              seed: seed,
              gruselstufe: gruselstufe,
              balancing: balancing,
              alter: alter,
              mischSeed: mischSeed,
              durchlauf: durchlauf,
              neueSpieleAb: neueSpieleAb,
              rangFor: _rangFuer,
            ),
          );
    // Bewohner, Glühwürmchen und Rätsel folgen dem gewählten Seed.
    _seed = plan.seed;
    layout = WorldLayout(plan.maze);
    dreamWorld = DreamWorld.forLevel(level);
    final decor = placeDecor(layout, plan, dreamWorld);

    session = LevelSession(plan, balancing: balancing);
    _statusVorher = LevelStatus.playing;
    levelEnde = null;
    atemPauseUsed = false;
    mutSterneLevel = 0;
    hilfeErstattet = false;
    _doorWasOpen = false;
    _torMsVorher = null;
    _hudTor = null;
    _hudLaternen = const [];
    _hudSchaefchen = const [];
    _hudVersteck = null;
    _wasStarted = false;
    _hinweiseNeuesLevel();
    // Nebel steht: Begleiter „Ich bin dabei“ und schlafender Grummel (8.6.3).
    Figuren.sounds
      ..neuesLevel()
      ..levelStart(begleiter, level);
    Sfx.music(dreamWorld.music);
    overlays.remove(Overlays.atem);
    // Kristall erreicht → Minigame öffnet sich, Nebel läuft weiter.
    session.onPuzzleReached = (crystal) {
      Sfx.play(Sound.crystal);
      _aufgabenRegel.verwerfe();
      final i = plan.crystals.indexOf(crystal);
      _openPuzzle(plan.puzzleTypes[i]);
    };
    // Sternchen (9.3): `pling` einmal bei 0 ms, die Figur hält nicht an. Die
    // Animation startet hier, am Callback der Logik (Einsammeln beim Erreichen
    // der Kachelmitte).
    sternEffekte.zuruecksetzen();
    wegweiser = WegweiserAnsicht();
    session.onSternchenGefunden = (stern) {
      Sfx.play(Sound.pling);
      sternEffekte.start(stern, ruhig: animationenAus);
    };
    _aufgabenRegel.neuerDurchgang();
    // Laterne (11.3): Ton beim Anzünden, die Figur hält nicht an.
    session.onLaterneAngezuendet = (_) {
      Sfx.play(Sound.laterne);
      _aufgabenRegel.laterneAn();
    };
    // Schäfchen (11.2): Ton beim Aufwachen, die Figur hält nicht an.
    session.onSchaefchenWach = (schaf) {
      Sfx.play(Sound.maeh);
      _aufgabenRegel.schafWach(untererRaum: plan.imUnterenRaum(schaf.platz));
    };
    // Abgabe am Tor: je Schäfchen ein Stern, dann der Lichtstoß am Bett.
    session.onSchaefchenAbgabe = (abgabe) {
      _aufgabenRegel.schafImBett();
      sternEffekte.startSchaefchen(abgabe, [
        for (final s in session.herde.schafeVon(abgabe))
          schafSternOrt(layout, session, s),
      ], ruhig: animationenAus);
    };
    session.onSchaefchenStern = () => Sfx.play(Sound.pling);
    session.onBettLichtstoss = (_) => Sfx.play(Sound.light);
    // Grummel gefunden (11.4): Er kichert, dann schrumpft er im Licht.
    session.onVersteckBeginnt = _aufgabenRegel.versteckBeginnt;
    session.onGrummelGefunden = () {
      Sfx.play(Sound.giggle);
      _aufgabenRegel.grummelGefunden();
    };
    session.onVersteckLicht = () => Sfx.play(Sound.light);
    // Stupser vor dem geschlossenen Tor (9.5): Tor wackelt, Schloss leuchtet.
    // Kein Effekt-Ton. (Sprache und Wegweiser: Teil d.)
    _torRegel = TorSprachRegel();
    _torAufEntfallen = false;
    session.onTorStupser = ({required bool erster}) {
      _tor.stupse();
      _torRegel.stupser(erster: erster);
      _stupserWegweiser = true;
    };
    session.onPuzzleSolved = (crystal) {
      Sfx.play(Sound.light);
      _flash.trigger(
        layout.cellCenter(crystal.x.toDouble(), crystal.y.toDouble()),
      );
    };

    final ebenen = renderStaticLayers(layout, plan, dreamWorld, decor);
    _player = PlayerComponent(session, layout, _kid, dreamWorld)..update(0);
    _flash = FlashComponent();
    final nebel = FogComponent(
      session,
      layout,
      _visible,
      stufe: levelGrummelStufe,
      begleiter: begleiter,
      items: _getragen,
    );
    session.grummelImBild = () => nebel.grummelImBild;
    VersteckComponent versteck({required bool oben}) => VersteckComponent(
      session,
      layout,
      stufe: levelGrummelStufe,
      begleiter: begleiter,
      items: _getragen,
      oben: oben,
    );
    world.addAll([
      StaticWorldComponent(ebenen.boden, priority: -2),
      GlitzerspurComponent(GlitzerSpur(session, layout), dreamWorld),
      LichtkreisComponent(session, layout, dreamWorld),
      versteck(oben: false),
      StaticWorldComponent(ebenen.oben),
      versteck(oben: true),
      LaternenComponent(session, layout, dreamWorld),
      BettComponent(session, layout, dreamWorld),
      _tor = TorComponent(session, layout, dreamWorld, () => _animRuht),
      LevelObjectsComponent(session, layout, decor),
      VersteckFundComponent(
        session,
        layout,
        stufe: levelGrummelStufe,
        begleiter: begleiter,
        items: _getragen,
        phaseAn: nebel.phaseAn,
      ),
      SternchenComponent(session, layout, dreamWorld),
      SternHuepferComponent(sternEffekte, layout, _bildschirmOrt),
      DwellersComponent(layout, dreamWorld, _seed, _visible),
      NebelStauComponent(nebel),
      LichtglockeComponent(
        session,
        layout,
        dreamWorld,
        () => nebel.form,
        flaeche: true,
      ),
      KetteComponent(session, layout, _player, _buddy, dreamWorld),
      _player,
      FirefliesComponent(layout, _seed, _visible, dreamWorld),
      nebel,
      LichtglockeComponent(session, layout, dreamWorld, () => nebel.form),
      _flash,
      BettLichtComponent(session, layout),
      TorFadenComponent(
        session,
        layout,
        _visible,
        endeAmWegweiser: _fadenEndeAmWegweiser,
      ),
    ]);

    camera.viewfinder.anchor = Anchor.center;
    _fitZoom();
    _moveCamera(snap: true);
    _updateHud();
  }

  double get _dpr =>
      WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;

  /// Ganzzahlige Gerätepixel pro Welt-Pixel, damit die Pixel scharf und
  /// gleich groß bleiben.
  /// Mindesthöhe in Welt-Pixeln: HUD oben und unten plus genug Labyrinth.
  /// Wichtig für fast quadratische Displays (aufgeklapptes Fold).
  static const minViewHeight = 300.0;

  int get _devicePxPerPixel => max(
    1,
    min(
      (size.x * _dpr / viewWidth).floor(),
      (size.y * _dpr / minViewHeight).floor(),
    ),
  );

  void _fitZoom() {
    if (!hasLayout) return;
    final zoom = _devicePxPerPixel / _dpr;
    camera.viewfinder.zoom = zoom;
    pixelScale.value = zoom;
  }

  /// Hält die Figur etwas oberhalb der Mitte des freien Bereichs zwischen
  /// den Schildern. Scrollt nie über den Himmel oder seitlich über die Karte.
  void _moveCamera({bool snap = false, double dt = 0}) {
    if (!hasLayout) return;
    final zoom = camera.viewfinder.zoom;
    final viewW = size.x / zoom;
    final viewH = size.y / zoom;
    final freeH = viewH - hudTop - hudBottom;

    final p = _player.position;
    var top = p.y - hudTop - freeH * 0.45;
    top = max(top, -hudTop * 0.5);
    final targetY = top + viewH / 2;

    final double targetX;
    if (layout.width <= viewW) {
      targetX = layout.width / 2;
    } else {
      targetX = p.x.clamp(viewW / 2, layout.width - viewW / 2).toDouble();
    }

    final pos = camera.viewfinder.position;
    final k = snap ? 1.0 : min(1.0, dt * 6);
    final ppw = _devicePxPerPixel.toDouble();
    double snapPx(double v) => (v * ppw).round() / ppw;
    camera.viewfinder.position = Vector2(
      snapPx(pos.x + (targetX - pos.x) * k),
      snapPx(pos.y + (targetY - pos.y) * k),
    );
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) {
      _fitZoom();
      _moveCamera(snap: true);
    }
  }

  /// Status beim letzten Frame (Wechsel nach „eingeholt“/„geschafft“ erkennen).
  LevelStatus _statusVorher = LevelStatus.playing;

  /// Größter Zeitschritt pro Frame. Review R1-02: Kommt die App aus dem
  /// Hintergrund zurück, liefert Flame einen riesigen `dt` (die ganze Pause in
  /// einem Frame) — der Nebel würde das Kind sofort einholen, ohne dass es
  /// etwas falsch gemacht hat. Alles über dieser Grenze wird verworfen.
  static const maxDt = 0.1;

  @override
  void update(double dt) {
    final step = dt > maxDt ? maxDt : dt;
    final before = _statusVorher;
    session.animationenAus = animationenAus;
    session.update(step);
    // Sternchen-Animationen stehen bei Pause, Karte und Minigame still (9.1).
    if (!_animRuht) sternEffekte.update(step);
    _hinweiseUpdate(dt);
    // Grummel wacht auf, sobald das Kind losläuft (Wischen passiert
    // außerhalb von update, daher über Frames hinweg merken).
    if (session.started && !_wasStarted) {
      Figuren.sounds.aufwachen();
      _hinweisPlanen(LevelHinweis.nebel);
    }
    _wasStarted = session.started;
    final torMs = session.torOeffnenMs;
    _torStartet = torMs != null && _torMsVorher == null;
    _torBlitz =
        torMs != null &&
        (_torMsVorher ?? -1) < wegweiserTorBlitzMs &&
        torMs >= wegweiserTorBlitzMs;
    final torSatz = _torSpracheUpdate(step);
    _aufgabenSpracheUpdate(step, torSatz: torSatz);
    for (final ton in torToene(_torMsVorher, torMs)) {
      Sfx.play(ton);
    }
    _torMsVorher = torMs;
    if (session.doorOpen && !_doorWasOpen) {
      _doorWasOpen = true;
      Sfx.play(Sound.door);
      _hinweisPlanen(LevelHinweis.tuer);
    }
    super.update(step);
    _moveCamera(dt: step);
    _wegweiserUpdate(step);
    _updateHud();
    if (before == LevelStatus.playing &&
        session.status != LevelStatus.playing) {
      // Die Animationen ruhen ab jetzt: nichts bleibt im HUD hängen.
      sternEffekte.beenden();
      _updateHud();
    }
    if (before == LevelStatus.playing) {
      if (session.status == LevelStatus.caught) {
        Figuren.sounds.eingeholt();
        _closePuzzle();
        overlays.add(Overlays.caught);
      }
      if (session.status == LevelStatus.won) {
        Sfx.play(Sound.win);
        _starteLevelEnde();
      }
    }
    _statusVorher = session.status;
  }

  /// Zustand der Sternchen-Animationen (Hüpfer, Flug, Zähler).
  final sternEffekte = SternchenEffekte();

  bool get _animRuht =>
      session.paused ||
      session.activePuzzle != null ||
      session.status != LevelStatus.playing;

  /// Weltpunkt → Bildschirm in Welt-Pixeln der Bildschirmfläche (Logisch-
  /// pixel geteilt durch den Maßstab). Das HUD rechnet damit den Flug.
  Offset _bildschirmOrt(Offset welt) {
    final zoom = camera.viewfinder.zoom;
    final pos = camera.viewfinder.position;
    return Offset(
      welt.dx - pos.x + size.x / (2 * zoom),
      welt.dy - pos.y + size.y / (2 * zoom),
    );
  }

  String? _hudAnsage;
  String? _hudTor;
  Offset _hudTorOrt = Offset.zero;
  Offset _hudWegweiserOrt = Offset.zero;
  List<DingAnsage?> _hudLaternen = const [];
  List<DingAnsage?> _hudSchaefchen = const [];
  DingAnsage? _hudVersteck;

  /// Text und Ort der Ansagen für Laternen, Schäfchen und Versteck, neu nur beim
  /// Wechsel. Wird ein Wechsel angesagt, liegt der Ort im freien Bereich, auch
  /// wenn das Ding gerade nicht im Bild ist: Sonst fiele die Ansage weg.
  void _dingAnsagen() {
    _hudLaternen = [
      for (final (i, s) in session.laternen.indexed)
        _ansage(
          _hudLaternen.elementAtOrNull(i),
          laternenAnsage(session, s),
          () => laternenOrt(layout, s.laterne),
          const Size(8, 14),
          ansagen: s.zustand != LaternenZustand.aus,
        ),
    ];
    _hudSchaefchen = [
      for (final (i, s) in session.herde.staende.indexed)
        _ansage(
          _hudSchaefchen.elementAtOrNull(i),
          schafAnsage(session, s),
          () => schafOrt(layout, s) - const Offset(8, 5),
          const Size(16, 10),
          ansagen: s.zustand != SchafZustand.schlaeft,
        ),
    ];
    _hudVersteck = _ansage(
      _hudVersteck,
      versteckAnsage(session),
      () {
        final (r, c) = layout.cellTile(session.versteck.platz!);
        return Offset(layout.tileX(c), layout.tileY(r));
      },
      const Size(16, 16),
      ansagen: true,
    );
  }

  DingAnsage? _ansage(
    DingAnsage? alt,
    String? text,
    Offset Function() welt,
    Size groesse, {
    required bool ansagen,
  }) {
    if (text == null) return null;
    if (alt?.text == text) return alt;
    final ort = _bildschirmOrt(welt());
    final frei = freierBereich;
    return (
      text: text,
      ansagen: ansagen,
      ort: ansagen
          ? Offset(
              ort.dx.clamp(
                frei.left,
                max(frei.left, frei.right - groesse.width),
              ),
              ort.dy.clamp(
                frei.top,
                max(frei.top, frei.bottom - groesse.height),
              ),
            )
          : ort,
    );
  }

  void _updateHud() {
    final fog = session.fog;
    // Der Ort des Schilds wandert mit der Figur; das HUD bekommt ihn nur,
    // wenn sich die Ansage (Ziel oder Richtung) ändert, sonst gäbe es in
    // jedem Bild einen Neubau.
    final ansage = wegweiser.ansage;
    if (ansage != _hudAnsage) {
      _hudAnsage = ansage;
      _hudWegweiserOrt = wegweiser.ort;
    }
    // Semantik des Tors: Ort und Text nur beim Wechsel (L3-18).
    final torText = !session.hatTor
        ? null
        : session.torOffen
        ? 'Tor, offen'
        : 'Tor, zu';
    if (torText != _hudTor) {
      _hudTor = torText;
      final kachel = layout.torKachel;
      if (kachel != null) {
        _hudTorOrt = _bildschirmOrt(
          Offset(layout.tileX(kachel.$2), layout.tileY(kachel.$1)),
        );
      }
    }
    _dingAnsagen();
    hud.value = HudData(
      level: level,
      seconds: fog.remainingSeconds.ceil(),
      solved: session.solved.length,
      total: session.plan.crystals.length,
      started: session.started,
      atemAvailable: canBreathPause,
      grummelStufe: levelGrummelStufe,
      segments: (fog.remainingSeconds / fog.timeLimit * 12).ceil().clamp(0, 12),
      sterne: sternEffekte.angezeigt,
      zaehlerMs: sternEffekte.ankunftMs?.round(),
      wegweiser: ansage,
      wegweiserOrt: _hudWegweiserOrt,
      tor: torText,
      torOrt: _hudTorOrt,
      laternen: _hudLaternen,
      schaefchen: _hudSchaefchen,
      versteck: _hudVersteck,
      fluege: [
        for (final e in sternEffekte.aktiv)
          if (e.fliegt && e.start != null)
            SternFlug(
              e.start!.dx,
              e.start!.dy,
              sternHuepferMs + e.flugMs.round(),
            ),
      ],
    );
  }

  void steer(Direction d) => session.steer(d);

  /// Rang, mit dem eine Aufgabe erzeugt wird: adaptiver Rang plus Level-Bonus
  /// (UX-Spec (Vault) 8.7.1). Der gespeicherte Rang bleibt unverändert.
  int _rangFuer(MinigameType t) =>
      effektiverRang(difficulty.rangFor(t), level, alter);

  final Stopwatch _puzzleUhr = Stopwatch();

  /// Öffnet ein Rätsel der Art [type] auf dem echten Weg (wie beim Erreichen
  /// eines Kristalls), ohne dass der Test den Kristall ansteuern muss.
  @visibleForTesting
  void puzzleOeffnen(MinigameType type) => _openPuzzle(type);

  void _openPuzzle(MinigameType type) {
    _currentType = type;
    // Musik aus, solange ein Minigame offen ist (UX-Spec (Vault) 8.2).
    Sfx.minigame(true);
    _puzzleUhr
      ..reset()
      ..start();
    currentPuzzle = createPuzzle(
      type,
      _rangFuer(type),
      Random(_seed ^ (++_puzzleCounter * 7919)),
    );
    overlays.remove(Overlays.puzzle);
    overlays.add(Overlays.puzzle);
  }

  void _closePuzzle() {
    Sfx.minigame(false);
    currentPuzzle = null;
    _currentType = null;
    overlays.remove(Overlays.puzzle);
  }

  /// Vom Minigame-Screen: Rätsel gelöst → Lichtstoß, weiterlaufen.
  void puzzleSolved() {
    final p = currentPuzzle;
    if (p == null) return;
    // Fehlerfrei in unter 30 % der Zeit: Rang +2 (8.7.5).
    final schnell =
        p.fehlerFuerRang == 0 &&
        _puzzleUhr.elapsed.inMilliseconds <
            0.3 * 1000 * balancing.puzzleSecondsFor(p.type, _rangFuer(p.type));
    difficulty.record(p.type, mistakes: p.fehlerFuerRang, schnell: schnell);
    onRaetselBeendet?.call(difficulty.toMap());
    // D15: mit Hilfe 1 Mut-Stern, ohne Extra-Stern „ohne Hilfe“.
    final stars = p.mitHilfe ? 1 : 2;
    mutSterne += stars;
    mutSterneLevel += stars;
    _uhr(false);
    _closePuzzle();
    // Schrumpf-Moment (8.6.3): Freude des Begleiters, Grummel blörpt/kichert.
    Figuren.sounds.raetselGeloest(begleiter, levelGrummelStufe);
    session.solvePuzzle();
  }

  /// Vom Minigame-Screen: gescheitert → neues Rätsel derselben Art,
  /// eventuell leichter. Keine Strafe außer der verstrichenen Zeit.
  void puzzleFailed() {
    final p = currentPuzzle;
    final type = _currentType;
    if (p == null || type == null) return;
    difficulty.record(type, mistakes: p.mistakes, failed: true);
    onRaetselBeendet?.call(difficulty.toMap());
    _uhr(false);
    _openPuzzle(type);
  }

  /// „Los!“ in der Erklärung: Zähler hochzählen (wird im Profil gespeichert).
  void erklaerungGestartet(MinigameType type) {
    erklaerungen[type] = (erklaerungen[type] ?? 0) + 1;
    onErklaerung?.call(type);
  }

  bool _pausiertVorher = false;

  /// Die einzige Stelle, an der Rätsel, Atemübung und App-Wechsel die
  /// Spiel-Uhr stellen (RN1-05/RN1-06). Ist die Pause-Karte offen, steht die
  /// Uhr ohnehin; die Änderung landet im gemerkten Wert und gilt erst nach
  /// „Weiter träumen“. Sonst würde dieser Wert die Änderung überschreiben.
  void _uhr(bool steht) {
    if (pausiert) {
      _pausiertVorher = steht;
    } else {
      session.paused = steht;
    }
  }

  /// Pause-Karte offen (ux-spec 3.10)?
  bool get pausiert => overlays.isActive(Overlays.pause);

  /// Android-Zurück-Taste: Nebel, Figur und Uhr stehen, Musik leiser.
  void pausieren() {
    if (pausiert) return;
    _pausiertVorher = session.paused;
    session.paused = true;
    Sfx.musikLeise(true);
    overlays.add(Overlays.pause);
  }

  void weiterTraeumen() {
    if (!pausiert) return;
    overlays.remove(Overlays.pause);
    session.paused = _pausiertVorher;
    Sfx.musikLeise(false);
  }

  /// Haben *wir* die Uhr wegen des Hintergrunds angehalten? Nur dann dürfen
  /// wir sie beim Zurückkommen wieder loslassen (Review R2b-01).
  bool _vonHintergrundPausiert = false;

  /// App wechselt in den Hintergrund oder zurück (Review R1-02).
  ///
  /// Solange das Kind das Handy weglegt, steht die Uhr: Beim Zurückkommen
  /// läuft der Traumnebel dort weiter, wo das Kind aufgehört hat, statt es
  /// für die Pause zu bestrafen.
  void appImHintergrund(bool imHintergrund) {
    Figuren.sounds.imHintergrund = imHintergrund;
    if (imHintergrund) {
      // Schon pausiert (Pause-Karte, Atem-Pause, Erklärung)? Dann bleibt
      // alles, wie es ist.
      if (session.paused) return;
      _vonHintergrundPausiert = true;
      _uhr(true);
    } else if (_vonHintergrundPausiert) {
      _vonHintergrundPausiert = false;
      _uhr(false);
    }
  }

  /// Atemübung im Minigame (Hilfe-Knopf): Nebel hält an (F32).
  void setBreathing(bool on) => _uhr(on);

  bool get canBreathPause =>
      !atemPauseUsed &&
      session.status == LevelStatus.playing &&
      currentPuzzle == null &&
      !session.paused;

  /// Atem-Pause aus dem HUD, einmal pro Level. Nebel steht still.
  void startBreathPause() {
    if (!canBreathPause) return;
    Sfx.play(Sound.tap);
    atemPauseUsed = true;
    session.paused = true;
    overlays.add(Overlays.atem);
  }

  void endBreathPause() {
    _uhr(false);
    overlays.remove(Overlays.atem);
  }

  /// Sicheres Scheitern: gleiches Level, gleicher Seed, keine Strafe.
  void restartLevel() {
    overlays.remove(Overlays.caught);
    _startLevel(wieder: session.plan);
  }

  // ------------------------------------------------------------ Levelende

  /// Letztes Rätsel gelöst und Ausgang erreicht: Level 16 → Finale (4.7),
  /// sonst Item wählen (8.5.4): 3 Items, nicht die des vorigen Levels. Gab
  /// das Level in dieser Reise schon ein Geschenk, geht es ohne Wahl weiter.
  void _starteLevelEnde() {
    // L3-13: `level_tor_auf` lief → `torHinweise` steigt am Levelende um 1.
    if (_torAufGesprochen) {
      _torAufGesprochen = false;
      torHinweise++;
      onTorHinweisGezaehlt?.call(torHinweise);
    }
    _zaehleAufgabenHinweise();
    final letztes = level >= balancing.lastLevel;
    final geschenk = !letztes && !beschenkteLevel.contains(level);
    final ausschluss = <String>{..._letzteAngebote, ?letztesItem};
    final angebot = geschenk
        ? zieheItems(
            _endeRng,
            besitz: _besitz,
            getragen: _getragen,
            ausschluss: ausschluss,
          )
        : const <Item>[];
    if (geschenk) _letzteAngebote = {for (final i in angebot) i.id};
    // D15: Weltende (Level 4/8/12) gibt eine verbrauchte Hilfe zurück.
    final erstattet = gibtHilfeZurueck(level, hilfen, hilfenMax);
    hilfen = hilfenNachLevel(level, hilfen, hilfenMax);
    hilfeErstattet = erstattet;
    final e = levelEnde = LevelEnde.starte(
      level: level,
      sterne: min(4, mutSterneLevel),
      funde: session.sternchenGefunden,
      schaefchen: session.schaefchenAbgegeben,
      angebot: angebot,
      letztesLevel: letztes,
      geschenk: geschenk,
      hilfeErstattet: erstattet,
    );
    overlays.remove(Overlays.ende);
    overlays.remove(Overlays.finale);
    overlays.remove(Overlays.zwischen);
    overlays.remove(Overlays.won);
    if (letztes) {
      overlays.add(Overlays.finale);
    } else if (e.station == EndeStation.itemWahl) {
      overlays.add(Overlays.ende);
    } else {
      // Kein Geschenk: Level speichern und gleich weiter.
      _speichereLevelEnde(e);
      overlays.add(
        e.station == EndeStation.veraenderung
            ? Overlays.zwischen
            : Overlays.won,
      );
    }
  }

  /// Karte getippt (8.5.4): die Wahl steht, die Animation läuft 2,5 s.
  /// Weitere Tipps ignoriert der Screen. Level, Sterne und Item werden
  /// sofort gespeichert (8.10), nicht erst bei „Weiter“.
  void waehleItem(String id) {
    final e = levelEnde;
    if (e == null || !e.waehlen(id)) return;
    final item = e.gewaehlt;
    if (item != null) {
      _besitz = {..._besitz, item.id};
      _getragen = {..._getragen, item.slot: item.id};
    }
    Sfx.play(Sound.pling);
    _speichereLevelEnde(e);
  }

  /// „Weiter“ nach der Ende-Animation: Zwischensequenz (4.5) oder
  /// Geschafft-Karte (4.3). Gespeichert ist schon seit [waehleItem].
  void endeFertig() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.itemAnimation) return;
    final station = e.animationVorbei();
    overlays.remove(Overlays.ende);
    overlays.add(
      station == EndeStation.veraenderung ? Overlays.zwischen : Overlays.won,
    );
  }

  /// Tippen in der Zwischensequenz (4.5): nächstes Bild, am Ende die
  /// Geschafft-Karte.
  void zwischensequenzWeiter() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.veraenderung) return;
    if (e.weiter() != EndeStation.geschafft) return;
    overlays.remove(Overlays.zwischen);
    overlays.add(Overlays.won);
  }

  /// Testrunde 1 (B3): „Überspringen“ in der Zwischensequenz. Nur ab der
  /// zweiten Reise (`ueberspringbar`), danach geht es direkt zur
  /// Geschafft-Karte.
  void zwischensequenzUeberspringen() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.veraenderung) return;
    if (!ueberspringbar) return;
    Sfx.play(Sound.tap);
    e.ueberspringen();
    overlays.remove(Overlays.zwischen);
    overlays.add(Overlays.won);
  }

  /// Testrunde 1 (B3): „Überspringen“ im Finale. Nur ab der zweiten Reise;
  /// Level 16 wird dabei gespeichert, danach läuft der Abspann.
  void finaleUeberspringen() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.finale) return;
    if (!ueberspringbar) return;
    Sfx.play(Sound.tap);
    if (e.bild < 3) _nachtlichtAnziehen();
    e.ueberspringen();
    _speichereLevelEnde(e);
    overlays.remove(Overlays.finale);
    overlays.add(Overlays.abspann);
  }

  /// Finale (4.7): Tippen weiter (Bild 3: Nachtlicht antippen). Nach dem
  /// letzten Bild kommt der Abspann, dabei wird Level 16 gespeichert.
  void finaleWeiter() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.finale) return;
    // Bild 3: Das Nachtlicht wird geschenkt, es ersetzt das Hand-Item (das
    // bleibt im Kästchen, 8.5.1).
    final nachtlichtGetippt = e.brauchtNachtlicht;
    final station = e.weiter();
    if (nachtlichtGetippt) _nachtlichtAnziehen();
    _speichereLevelEnde(e);
    if (station == EndeStation.abspann) {
      overlays.remove(Overlays.finale);
      overlays.add(Overlays.abspann);
    }
  }

  /// Abspann (4.8): Tippen zeigt das nächste Bild.
  void abspannWeiter() {
    final e = levelEnde;
    if (e == null || e.station != EndeStation.abspann) return;
    e.weiter();
  }

  /// Schlusskarte des Abspanns (4.8): „Mut-Buch“. Reise ist gespeichert
  /// (`abspannGesehen`, `reisen + 1`, Stufe 8, 4.9).
  void abspannBeenden() {
    final e = levelEnde;
    // R4-06: Nur die Schlusskarte beendet den Abspann; ein zweiter Tipp,
    // bevor das Overlay weg ist, zählt die Reise nicht noch einmal.
    if (e == null || e.station != EndeStation.abspann) return;
    e.beenden();
    overlays.remove(Overlays.abspann);
    onAbspannFertig?.call();
  }

  void _nachtlichtAnziehen() {
    final alt = _getragen[ItemSlot.hand];
    if (alt != null && alt != nachtlichtId) nachtlichtErsetzt = itemMitId(alt);
    _besitz = {..._besitz, nachtlichtId};
    _getragen = {..._getragen, ItemSlot.hand: nachtlichtId};
  }

  void _speichereLevelEnde(LevelEnde e) {
    if (!e.speichernFaellig) return;
    e.speichernFaellig = false;
    onLevelEnde?.call(e.level, e.sterne, e.itemId, e.funde, e.schaefchen);
  }

  void nextLevel() {
    overlays.remove(Overlays.won);
    levelEnde = null;
    level = level >= balancing.lastLevel ? 1 : level + 1;
    _seed = _rng.nextInt(1 << 31);
    _startLevel();
  }

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final Direction? d;
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      d = Direction.up;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyS) {
      d = Direction.down;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyA) {
      d = Direction.left;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      d = Direction.right;
    } else {
      d = null;
    }
    if (d == null) return KeyEventResult.ignored;
    steer(d);
    return KeyEventResult.handled;
  }
}
