import 'dart:collection';
import 'dart:math';

import 'package:dreamfall/core/abgabe.dart';
import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/fog.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/player_mover.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/versteck_stand.dart';
import 'package:dreamfall/maze/maze.dart';

enum LevelStatus { playing, won, caught }

/// Zustand des Tors (Stufe 3): `zu` bis Rätsel 1 gelöst ist, dann `oeffnet`
/// (nicht begehbar) und ab [LevelSession.torOffenAbMs] `offen`.
enum TorZustand { zu, oeffnet, offen }

/// Eine besuchte Strecke der Glitzerspur: zwei benachbarte Zellen, ohne
/// Richtung (A→B ist dieselbe Strecke wie B→A).
class Strecke {
  Strecke(Cell a, Cell b)
    : a = _kleiner(a, b) ? a : b,
      b = _kleiner(a, b) ? b : a;

  /// Die „kleinere“ Zelle (erst y, dann x), damit die Strecke eindeutig ist.
  final Cell a;
  final Cell b;

  static bool _kleiner(Cell a, Cell b) => a.y != b.y ? a.y < b.y : a.x <= b.x;

  @override
  bool operator ==(Object other) =>
      other is Strecke && other.a == a && other.b == b;

  @override
  int get hashCode => Object.hash(a, b);

  @override
  String toString() => 'Strecke($a, $b)';
}

/// Ein laufendes Level, ohne Grafik. Die Flame-Schicht zeichnet nur,
/// was hier passiert. Damit lässt sich die Kernschleife komplett testen.
class LevelSession {
  LevelSession(
    this.plan, {
    this.balancing = const Balancing(),
    this.animationenAus = false,
  }) : fog = Fog(timeLimit: plan.timeLimit, height: plan.maze.height);

  final LevelPlan plan;
  final Balancing balancing;
  final Fog fog;
  late final PlayerMover mover = PlayerMover(
    plan.maze,
    plan.maze.start,
    speed: balancing.playerCellsPerSecond,
    passable: _begehbar,
    besetzt: _grummelSitzt,
    onBesetzt: (_, _) {
      _versteckBeginnt();
      _findeGrummel();
    },
  );

  final Set<Cell> solved = {};
  LevelStatus status = LevelStatus.playing;

  /// Kristall, an dem gerade ein Rätsel offen ist. Zeit und Nebel laufen
  /// weiter, die Figur kann sich nicht bewegen.
  Cell? activePuzzle;

  /// Figur hat einen ungelösten Kristall erreicht → Minigame öffnen.
  void Function(Cell crystal)? onPuzzleReached;

  /// Rätsel gelöst → Lichtstoß.
  void Function(Cell crystal)? onPuzzleSolved;

  /// Der Nebel kriecht erst los, wenn das Kind zum ersten Mal losläuft
  /// (F27). Bis dahin schläft Grummel.
  bool started = false;

  bool get doorOpen => solved.length == plan.crystals.length;

  void steer(Direction d) {
    if (status != LevelStatus.playing || activePuzzle != null) return;
    // Jeder neue Wisch ersetzt einen vorgemerkten (RG-02).
    _vorgemerkt = null;
    // RH-02: Wisch Richtung Tor im Anlauf (Figur läuft noch).
    _anlaufWisch = mover.isMoving && d == _richtungZumTor ? d : null;
    final vorTor = _vorDemTor;
    final oeffnet = _wartetAufOeffnen;
    mover.steer(d);
    if (mover.isMoving) started = true;
    if (vorTor) {
      // Ein Wisch vor dem Tor setzt die Wartezeit des Stupsers neu an.
      _stehMs = 0;
      if (d == _richtungZumTor && !paused) _stupse();
    } else if (oeffnet && d == _richtungZumTor) {
      // Das Tor öffnet gerade: Der Wisch wartet, bis es offen ist (RG-02).
      _vorgemerkt = d;
    }
  }

  /// Wisch Richtung Tor, während es öffnet; läuft los, sobald es offen ist.
  Direction? _vorgemerkt;

  /// Wisch Richtung Tor, während die Figur noch läuft (RH-02). Hält sie vor
  /// dem öffnenden Tor an, wird daraus [_vorgemerkt].
  Direction? _anlaufWisch;

  /// Die Figur steht vor dem Tor, und es öffnet sich gerade.
  bool get _wartetAufOeffnen =>
      hatTor &&
      torZustand == TorZustand.oeffnet &&
      mover.cell == plan.maze.torUnten &&
      !mover.isMoving;

  void solvePuzzle() {
    final crystal = activePuzzle;
    if (crystal == null) return;
    activePuzzle = null;
    solved.add(crystal);
    if (hatTor && crystal == plan.crystals.first) _torMs ??= 0;
    fog.pushBack(balancing.flashlightPushSeconds);
    onPuzzleSolved?.call(crystal);
  }

  /// Atemübung läuft: Nebel und Figur stehen still.
  bool paused = false;

  // ------------------------------------------------------ Tor (Stufe 3)

  /// „Animationen entfernen“: Das Tor ist früher offen (L3-17). Die
  /// Oberfläche setzt das vor jedem Bild.
  bool animationenAus;

  /// Öffnungszeit in ms ab t = 0 (Rätsel 1 gelöst, Lichtstoß beginnt).
  static const torOffenNormalMs = 1400.0;

  /// Dasselbe bei „Animationen entfernen“.
  static const torOffenKurzMs = 1000.0;

  /// So lange muss die Figur vor dem geschlossenen Tor stehen (Stupser b).
  static const stupserStehMs = 800.0;

  /// Gibt es in diesem Level ein Tor?
  bool get hatTor => plan.maze.torUnten != null;

  /// Zeitpunkt (ms seit t = 0), ab dem das Tor offen ist.
  double get torOffenAbMs => animationenAus ? torOffenKurzMs : torOffenNormalMs;

  /// Ein einmal offenes Tor bleibt offen, auch wenn „Animationen entfernen“
  /// danach umgeschaltet wird (RG-04).
  bool _torGeoeffnet = false;
  double _torOffenBeiMs = torOffenNormalMs;

  /// Millisekunden seit t = 0, gedeckelt bei [torOffenAbMs]; `null`, solange
  /// das Tor zu ist. Läuft mit der Spielzeit (steht bei Pause, Atemkarte und
  /// Minigame). Teil c zeichnet danach.
  double? get torOeffnenMs {
    final t = _torMs;
    if (t == null) return null;
    return _torGeoeffnet
        ? max(min(t, _torOffenBeiMs), torOffenAbMs)
        : min(t, torOffenAbMs);
  }

  double? _torMs;

  /// Ohne Tor im Labyrinth zählt es als `offen`.
  TorZustand get torZustand {
    if (!hatTor) return TorZustand.offen;
    final t = _torMs;
    if (t == null) return TorZustand.zu;
    return _torGeoeffnet || t >= torOffenAbMs
        ? TorZustand.offen
        : TorZustand.oeffnet;
  }

  bool get torOffen => torZustand == TorZustand.offen;

  /// Die Tor-Verbindung ist bis `offen` gesperrt wie eine Wand (L3-02).
  bool _begehbar(Cell c, Direction d) {
    if (torOffen) return true;
    final u = plan.maze.torUnten, o = plan.maze.torOben;
    return !((c == u && plan.maze.neighbor(c, d) == o) ||
        (c == o && plan.maze.neighbor(c, d) == u));
  }

  Direction? get _richtungZumTor {
    final u = plan.maze.torUnten, o = plan.maze.torOben;
    if (u == null || o == null) return null;
    return Direction.values.firstWhere((d) => plan.maze.neighbor(u, d) == o);
  }

  /// Die Figur steht auf der Kachel vor dem geschlossenen Tor.
  bool get _vorDemTor =>
      hatTor &&
      torZustand == TorZustand.zu &&
      mover.cell == plan.maze.torUnten &&
      !mover.isMoving;

  /// Stupser: Figur steht vor dem geschlossenen Tor und wischt Richtung Tor
  /// oder steht ≥ [stupserStehMs]. [erster]: erster Stupser des Durchgangs.
  void Function({required bool erster})? onTorStupser;

  int _stupser = 0;
  double _stehMs = 0;
  bool _stehGemeldet = false;

  /// Anzahl der Stupser in diesem Durchgang.
  int get stupserAnzahl => _stupser;

  void _stupse() {
    final erster = _stupser == 0;
    _stupser++;
    // Danach feuert die Stehzeit-Regel erst nach neuem Betreten (RG-03).
    _stehGemeldet = true;
    onTorStupser?.call(erster: erster);
  }

  // ------------------------------------------------ Glitzerspur (Stufe 2)

  final Set<Strecke> _spur = {};
  final Set<Cell> _gefunden = {};
  late Cell _letzteZelle = plan.maze.start;

  /// Besuchte Strecken, jede einmal. Nur der laufende Durchgang; nichts davon
  /// wird gespeichert. Strecken unter dem Nebel sind weg und kommen auch nach
  /// einem Lichtstoß nicht zurück.
  Set<Strecke> get spur => _spurSicht;
  late final Set<Strecke> _spurSicht = UnmodifiableSetView(_spur);

  /// Wie weit die Figur in jeder Strecke gekommen ist: von … bis als Anteil
  /// der Strecke (0 = Zelle `a`, 1 = Zelle `b`). Eine Strecke steht schon in
  /// [spur], sobald die Figur sie betritt; die Zeichnung setzt Körner nur im
  /// Bereich, den die Figur wirklich gelaufen ist. So bleibt, was das Kind
  /// gesehen hat, liegen, wenn es mitten auf einer Strecke umkehrt.
  Map<Strecke, (double, double)> get reichweite => _reichSicht;
  late final Map<Strecke, (double, double)> _reichSicht = UnmodifiableMapView(
    _reich,
  );
  final Map<Strecke, (double, double)> _reich = {};

  /// Zellen, in denen die Oberfläche keine Spur-Körner setzt: Start,
  /// Kristalle und Tür.
  late final Set<Cell> ohneKoerner = Set.unmodifiable({
    plan.maze.start,
    ...plan.crystals,
    plan.maze.exit,
  });

  /// Liegt die Zelle [c] unter der Nebelkante? (Gleiche Regel wie beim
  /// Einholen: Die Kante hat die Höhe der Zelle erreicht.)
  bool unterNebel(Cell c) => fog.covers(c.y.toDouble());

  /// Eingesammelte Sternchen dieses Durchgangs (0–2).
  Set<Cell> get gefunden => _gefundenSicht;
  late final Set<Cell> _gefundenSicht = UnmodifiableSetView(_gefunden);

  /// Zähler der Sternchen (0–[LevelPlan.maxSternchen]).
  int get sternchenGefunden => _gefunden.length;

  /// Sternchen, die jetzt sichtbar und zu erreichen sind: nicht gefunden,
  /// nicht unter dem Nebel.
  List<Cell> get sichtbareSternchen => [
    for (final c in plan.sternchen)
      if (!_gefunden.contains(c) && !unterNebel(c)) c,
  ];

  /// Ein Sternchen wurde eingesammelt (für die Oberfläche).
  void Function(Cell stern)? onSternchenGefunden;

  /// Sammelt das Sternchen in [c] ein. Geht nur, solange das Level läuft, an
  /// einem Sternchen-Platz, das noch nicht gefunden ist und nicht unter dem
  /// Nebel liegt. Nach einem Lichtstoß geht es wieder. Gibt `true` zurück,
  /// wenn es gezählt wurde.
  bool sammleSternchen(Cell c) {
    if (status != LevelStatus.playing) return false;
    if (!plan.sternchen.contains(c) || _gefunden.contains(c)) return false;
    if (unterNebel(c)) return false;
    _gefunden.add(c);
    onSternchenGefunden?.call(c);
    return true;
  }

  // ----------------------------------------------------- Laternen (11.3)

  late final LaternenWache _laternen = LaternenWache(plan.laternen, fog);

  /// Die Laternen dieses Durchgangs, von unten nach oben.
  List<LaternenStand> get laternen => _laternen.staende;

  /// Eine Laterne wurde angezündet (für Ton und Sprache).
  void Function(Laterne laterne)? onLaterneAngezuendet;

  void _laternenAnzuenden(double x, double y) {
    for (final s in _laternen.anzuenden(x, y)) {
      onLaterneAngezuendet?.call(s.laterne);
    }
  }

  // ---------------------------------------------------- Schäfchen (11.2)

  /// Die Schäfchen dieses Durchgangs und die Kette hinter der Figur.
  late final Schafherde herde = Schafherde(plan.maze, plan.schaefchen, fog);

  /// Ein Schäfchen ist aufgewacht (für Ton und Sprache).
  void Function(SchafStand schaf)? onSchaefchenWach;

  void _schaefchenWecken(double x, double y) {
    for (final s in herde.figurBei(Point(x, y), ruhig: animationenAus)) {
      onSchaefchenWach?.call(s);
    }
  }

  /// So weit weicht der Nebel je am Tor abgegebenem Schäfchen, in Reihen.
  static const reihenJeSchaefchen = 0.5;

  /// Zahl der Schäfchen, die in diesem Durchgang im Bett sind oder mit durch
  /// die Tür gingen (0–2). Zählt ab dem Moment der Abgabe.
  int get schaefchenAbgegeben => herde.abgegeben;

  /// Die Figur hat das Tor-Feld verlassen, Schäfchen gehen ins Bett.
  void Function(Abgabe abgabe)? onSchaefchenAbgabe;

  /// Über einem Schäfchen im Bett springt ein Stern hoch (für den Ton).
  void Function()? onSchaefchenStern;

  /// Lichtstoß am Bett, der Nebel weicht.
  void Function(Abgabe abgabe)? onBettLichtstoss;

  bool _imTorFeld = false;

  /// Die Figurmitte ist auf der offenen Tor-Kachel, der mittleren Hälfte der
  /// Verbindung zwischen den Feldern unter und über dem Tor.
  bool get _aufTorFeld {
    final d = mover.moving;
    if (!hatTor || !torOffen || d == null) return false;
    return mover.progress > 0.25 &&
        mover.progress < 0.75 &&
        _istTor(mover.cell, plan.maze.neighbor(mover.cell, d));
  }

  bool _istTor(Cell a, Cell b) {
    final u = plan.maze.torUnten, o = plan.maze.torOben;
    return (a == u && b == o) || (a == o && b == u);
  }

  void _torFeldPruefen() {
    final drauf = _aufTorFeld;
    if (_imTorFeld && !drauf) {
      _amTorAbgeben();
      if (mover.y > plan.maze.torUnten!.y + 0.5) _versteckBeginnt();
    }
    _imTorFeld = drauf;
  }

  void _amTorAbgeben() {
    final a = herde.amTorAbgeben(ruhig: animationenAus);
    if (a != null) onSchaefchenAbgabe?.call(a);
  }

  void _abgabenWeiter(double ms) {
    for (final a in herde.abgaben) {
      final faellig = a.weiter(ms);
      for (var i = 0; i < faellig.sterne; i++) {
        onSchaefchenStern?.call();
      }
      if (faellig.licht) {
        fog.pushBack(a.anzahl * reihenJeSchaefchen * fog.reihenzeit);
        onBettLichtstoss?.call(a);
      }
    }
  }

  // ------------------------------------------------------ Versteck (11.4)

  /// Grummels Versteck in diesem Durchgang.
  late final VersteckStand versteck = VersteckStand(plan.versteck);

  /// Ist Grummel an der Nebelkante gerade im Bild? Die Oberfläche setzt das.
  /// Nur dann taucht er sichtbar ab.
  bool Function()? grummelImBild;

  /// Grummel versteckt sich, höchstens einmal je Durchgang (für die Sprache).
  void Function()? onVersteckBeginnt;

  /// Das Kind hat Grummel gefunden (für Ton und Sprache).
  void Function()? onGrummelGefunden;

  /// Er schrumpft, der Nebel weicht (für den Ton).
  void Function()? onVersteckLicht;

  /// So weit weicht der Nebel, wenn das Kind Grummel findet, in Reihen.
  static const reihenFuerGrummel = 0.5;

  /// Grummels Größe in Entwicklungsstufe [stufe] als Anteil von R (4.1), nach
  /// dem Finden zusätzlich kleiner (11.4).
  double grummelGroesse(int stufe) =>
      (status == LevelStatus.won
          ? groesseAmAusgang(stufe)
          : groesseImLevel(stufe, solved.length)) *
      (versteck.geschrumpft ? fundFaktor : 1);

  /// Kann das Versteckspiel jetzt beginnen?
  bool get _versteckMoeglich {
    final platz = versteck.platz;
    return platz != null &&
        !versteck.begonnen &&
        !doorOpen &&
        !unterNebel(platz);
  }

  /// Die Figur hat das offene Tor-Feld nach oben verlassen.
  void _versteckBeginnt() {
    if (!_versteckMoeglich) return;
    versteck.beginne(
      abtauchen: !animationenAus && (grummelImBild?.call() ?? false),
    );
    onVersteckBeginnt?.call();
  }

  /// Grummel sitzt in der Zelle neben [c], die Figur bleibt davor stehen.
  /// Über dem Tor gilt das schon in dem Schritt, in dem er sich versteckt.
  bool _grummelSitzt(Cell c, Direction d) =>
      versteck.platz != null &&
      plan.maze.neighbor(c, d) == versteck.platz &&
      (versteck.aktiv || (c == plan.maze.torOben && _versteckMoeglich));

  /// Die Zelle, von der aus das Kind Grummel findet.
  late final Cell? _vorVersteck = switch (versteck.platz) {
    null => null,
    final p => plan.maze.neighbor(p, _ausgaenge(p).single),
  };

  /// Ist sie der Abzweig, findet ihn dort erst ein Wisch in seine Richtung.
  late final bool _amAbzweig = _ausgaenge(_vorVersteck!).length > 2;

  Iterable<Direction> _ausgaenge(Cell c) =>
      Direction.values.where((d) => plan.maze.isOpen(c, d));

  void _findeGrummel() {
    if (paused) return;
    if (versteck.finde()) onGrummelGefunden?.call();
  }

  void _versteckEndet() {
    if (versteck.beende().licht) _nebelWeichtFuerGrummel();
  }

  void _nebelWeichtFuerGrummel() =>
      fog.pushBack(reihenFuerGrummel * fog.reihenzeit);

  void _zelleErreicht(Cell c) {
    final d = (c.x - _letzteZelle.x).abs() + (c.y - _letzteZelle.y).abs();
    if (d == 1) {
      final st = Strecke(_letzteZelle, c);
      _spur.add(st);
      _reich[st] = (0.0, 1.0);
      if (_istTor(_letzteZelle, c)) {
        // Auch wenn ein großer Schritt das Tor-Feld überspringt.
        _imTorFeld = false;
        _amTorAbgeben();
        if (c == plan.maze.torOben) _versteckBeginnt();
      }
    }
    _letzteZelle = c;
    sammleSternchen(c);
    if (c == _vorVersteck && !_amAbzweig) _findeGrummel();
    // Auch wenn ein großer Schritt über die Kreuzung hinausführt.
    _laternenAnzuenden(c.x.toDouble(), c.y.toDouble());
    _schaefchenWecken(c.x.toDouble(), c.y.toDouble());
  }

  /// Die Strecke, auf der die Figur gerade läuft, in [spur] aufnehmen und
  /// ihre Reichweite bis zur jetzigen Stelle erweitern.
  void _betritt() {
    final dir = mover.moving;
    if (dir == null) return;
    final st = Strecke(mover.cell, plan.maze.neighbor(mover.cell, dir));
    final start = st.a == mover.cell ? 0.0 : 1.0;
    final pos = st.a == mover.cell ? mover.progress : 1 - mover.progress;
    final alt = _reich[st] ?? (start, start);
    _spur.add(st);
    _reich[st] = (pos < alt.$1 ? pos : alt.$1, pos > alt.$2 ? pos : alt.$2);
  }

  /// Strecken, deren beide Zellen unter dem Nebel liegen, verwehen.
  void _spurVerwehen() {
    _spur.removeWhere((s) => unterNebel(s.a) && unterNebel(s.b));
    _reich.removeWhere((s, _) => !_spur.contains(s));
  }

  void update(double dt) {
    if (status != LevelStatus.playing || paused) return;

    final imRaetsel = activePuzzle != null;
    if (!imRaetsel) {
      _laternen.uhrenWeiter(dt * 1000);
      herde.uhrenWeiter(dt * 1000, ruhig: animationenAus);
      _abgabenWeiter(dt * 1000);
      if (versteck.weiter(dt * 1000, ruhig: animationenAus).licht) {
        _nebelWeichtFuerGrummel();
        onVersteckLicht?.call();
      }
      final t = _torMs;
      if (t != null && !_torGeoeffnet) {
        final neu = t + dt * 1000;
        _torMs = neu;
        if (neu >= torOffenAbMs) {
          _torGeoeffnet = true;
          _torOffenBeiMs = torOffenAbMs;
          _torMs = torOffenAbMs;
          final v = _vorgemerkt;
          _vorgemerkt = null;
          if (v != null &&
              !mover.isMoving &&
              mover.cell == plan.maze.torUnten) {
            mover.steer(v);
            if (mover.isMoving) started = true;
          }
        }
      }
      final arrived = mover.update(dt, stopAt: _stopsHere);
      if (!mover.isMoving) {
        if (_anlaufWisch != null && _wartetAufOeffnen) {
          _vorgemerkt = _anlaufWisch;
        }
        _anlaufWisch = null;
      }
      for (final c in arrived) {
        _zelleErreicht(c);
        if (c == plan.maze.exit && doorOpen) {
          herde.durchDieTuer();
          status = LevelStatus.won;
          return;
        }
        if (plan.crystals.contains(c) && !solved.contains(c)) {
          activePuzzle = c;
          // Beim Schrumpfen nach Rätsel 2 sitzt er wieder an der Kante.
          if (c == plan.crystals.last) _versteckEndet();
          onPuzzleReached?.call(c);
          break;
        }
      }
      _torFeldPruefen();
      _laternenAnzuenden(mover.x, mover.y);
      _schaefchenWecken(mover.x, mover.y);
      _betritt();
      if (_vorDemTor) {
        _stehMs += dt * 1000;
        if (_stehMs >= stupserStehMs && !_stehGemeldet) {
          _stehGemeldet = true;
          _stupse();
        }
      } else {
        _stehMs = 0;
        _stehGemeldet = false;
      }
    }

    if (!started) return;
    fog.update(dt);
    _spurVerwehen();
    final platz = versteck.platz;
    // Ist er schon gefunden, laufen die Phasen unter dem Nebel zu Ende.
    if (platz != null && !versteck.gefunden && unterNebel(platz)) {
      versteck.beende();
    }
    // Im Rätsel wachen Schäfchen fertig auf, reihen sich ein und weichen dem
    // Nebel, alle anderen Uhren stehen da. Im Bild, in dem es aufgeht, lief
    // die Zeit oben schon.
    if (imRaetsel) herde.wachUhrWeiter(dt * 1000, ruhig: animationenAus);
    herde.aufstellen(
      dt * 1000,
      warten: activePuzzle != null,
      ruhig: animationenAus,
    );
    if (fog.covers(mover.y)) status = LevelStatus.caught;
  }

  /// Die Figur hält an: Ausgang, ungelöster Kristall und – solange das Tor
  /// nicht offen ist – die Kachel vor dem Tor (sie biegt dort nicht von
  /// selbst ab, sondern steht „wie vor einer Wand“, L3-02).
  bool _stopsHere(Cell c) =>
      c == plan.maze.exit ||
      (plan.crystals.contains(c) && !solved.contains(c)) ||
      (c == plan.maze.torUnten && !torOffen);
}
