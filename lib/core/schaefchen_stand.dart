import 'dart:collection';
import 'dart:math';

import 'package:dreamfall/core/abgabe.dart';
import 'package:dreamfall/core/fog.dart';
import 'package:dreamfall/core/spur_verlauf.dart';
import 'package:dreamfall/maze/maze.dart';

/// Zustand eines Schäfchens (UX-Spec 11.2).
enum SchafZustand {
  schlaeft,

  /// Augen auf und ein kleiner Hüpfer, noch am Schlafplatz.
  wachtAuf,

  /// Läuft auf seinen Platz in der Kette.
  reihtSichEin,
  folgt,

  /// Am Tor abgegeben: läuft noch bis zum Absprung mit, dann hüpft es.
  wirdAbgegeben,
  imBett,
}

/// Ein Schäfchen in einem laufenden Level, mit allen Uhren. Die Zeichnung
/// liest hier nur ab. Orte sind in Feldern, wie bei der Figur.
class SchafStand {
  SchafStand._(this.platz, this._nachbar, this._amAbzweig)
    : _ort = Point(platz.x.toDouble(), platz.y.toDouble());

  /// Schlafplatz: das Ende einer Sackgasse.
  final Cell platz;

  /// Das einzige offene Nachbarfeld.
  final Cell _nachbar;

  /// Der Seitengang ist ein Feld tief, [_nachbar] ist also der Abzweig.
  final bool _amAbzweig;

  static const aufwachenMs = 350.0;
  static const einreihenMs = 300.0;

  /// Zeit seit dem Aufwachen in ms, `null` solange es schläft. Sie läuft auch
  /// im Rätsel weiter, siehe [Schafherde.wachUhrWeiter].
  double? get wachMs => _wachMs;
  double? _wachMs;

  /// Platz in der Kette (0 = direkt hinter dem Begleiter), `null` im Schlaf.
  int? get reihe => _reihe;
  int? _reihe;

  /// Mitte des Schäfchens.
  Point<double> get ort => _ort;
  Point<double> _ort;

  /// Es hat sich im letzten Bild bewegt.
  bool get laeuft => _laeuft;
  bool _laeuft = false;

  /// So lange läuft oder steht es schon ohne Unterbrechung, in ms.
  double get gangMs => _gangMs;
  double _gangMs = 0;

  /// Letzte waagrechte Laufrichtung.
  bool get schautLinks => _schautLinks;
  bool _schautLinks = false;

  // Die Stelle der Spur, an der die Figur dem Schlafplatz am nächsten war:
  // Abstand dorthin und Weglänge der Spur an dieser Stelle.
  double _luecke = double.infinity;
  double _treffpunkt = 0;

  /// Abstand zur Figurmitte entlang der Spur, den es gerade hält.
  double _abstand = 0;

  /// Der Nebel ist nahe, es steht dichter an der Figur als sein Platz in der
  /// Kette (LA-78).
  bool get aufgerueckt => _aufgerueckt;
  bool _aufgerueckt = false;

  // Aufrücken: Zielstelle auf der Spur, wie weit es beim letzten Sprung des
  // Ziels davon weg war und wie lange das her ist.
  double? _ziel;
  double _rest = 0;
  double _rueckMs = 0;

  static const aufrueckenMs = 300.0;

  /// Es zählt für Stern und Karte: am Tor abgegeben oder mit durch die Tür.
  bool get abgegeben => _abgegeben;
  bool _abgegeben = false;

  /// Die Abgabe am Tor, zu der es gehört.
  Abgabe? get abgabe => _abgabe;
  Abgabe? _abgabe;

  /// Das wievielte Schäfchen dieser Abgabe es ist, ab 1.
  int _nummer = 0;

  /// Liegeplatz im Bett in der Reihenfolge der Abgabe, 0 liegt vorn.
  int? get bettPlatz => _bettPlatz;
  int? _bettPlatz;

  /// Es ist abgesprungen, [ort] bleibt ab da die Absprungstelle.
  bool get abgesprungen => _abgesprungen;
  bool _abgesprungen = false;

  /// „Animationen entfernen“: Es liegt ohne Sprung im Bett.
  bool _ohneSprung = false;

  /// Anteil des Sprungs zum Bett, 0 bis 1.
  double get sprung {
    final a = _abgabe;
    if (a == null) return 0;
    if (_ohneSprung) return 1;
    final t = (a.ms - Abgabe.absprungMs(_nummer)) / Abgabe.sprungMs;
    return t.clamp(0, 1);
  }

  /// Was von [_rest] noch übrig ist, „sanft raus“.
  double get _restJetzt {
    final t = 1 - min(1.0, _rueckMs / aufrueckenMs);
    return _rest * t * t;
  }

  SchafZustand get zustand {
    if (_abgabe == null) return _imLauf;
    return sprung < 1 ? SchafZustand.wirdAbgegeben : SchafZustand.imBett;
  }

  /// Zustand ohne die Abgabe: Er bestimmt den Platz bis zum Absprung.
  SchafZustand get _imLauf {
    final ms = _wachMs;
    if (ms == null) return SchafZustand.schlaeft;
    if (ms < aufwachenMs) return SchafZustand.wachtAuf;
    return ms < aufwachenMs + einreihenMs
        ? SchafZustand.reihtSichEin
        : SchafZustand.folgt;
  }

  /// Abstand der Figur in [p] zum Schlafplatz, wenn sie im letzten Feld des
  /// Seitengangs ist, sonst `null`. Hinter einer Wand ist sie das nie.
  double? _abstandImGang(Point<double> p) {
    final ux = _nachbar.x - platz.x, uy = _nachbar.y - platz.y;
    final dx = p.x - platz.x, dy = p.y - platz.y;
    final quer = (dx * uy - dy * ux).abs(), laengs = dx * ux + dy * uy;
    return quer < 1e-9 && laengs > -1e-9 && laengs < 1 + 1e-9
        ? max(0, laengs)
        : null;
  }
}

/// Alle Schäfchen eines Durchgangs: wecken, Uhren und die Kette hinter der
/// Figur.
class Schafherde {
  Schafherde(Maze maze, List<Cell> plaetze, this._fog)
    : staende = List.unmodifiable([
        for (final c in plaetze) _schlafend(maze, c),
      ]) {
    verlauf.weiter(Point(maze.start.x.toDouble(), maze.start.y.toDouble()));
  }

  static SchafStand _schlafend(Maze maze, Cell c) {
    int offen(Cell z) =>
        Direction.values.where((d) => maze.isOpen(z, d)).length;
    final n = maze.neighbor(
      c,
      Direction.values.firstWhere((d) => maze.isOpen(c, d)),
    );
    return SchafStand._(c, n, offen(n) >= 3);
  }

  /// Ein Feld hat 32 px.
  static const _px = 1 / 32;

  /// Abstände zur Figurmitte entlang der Spur, in Feldern.
  static const begleiterAbstand = 15 * _px;
  static double schafAbstand(int reihe) => (31 + 16 * reihe) * _px;

  /// So viel Platz bleibt zwischen Nebelkante und Unterkante. Die Unterkante
  /// liegt so weit unter der Mitte wie die Nebelkante unter `Fog.edge`.
  static const nebelFrei = 4 * _px;

  /// Aufgerückt: Abstand zwischen zwei Schäfchen und kleinster zur Figurmitte.
  static const schafLuecke = 8 * _px;
  static const figurLuecke = 4 * _px;

  /// Ab diesem Tempo (Felder je ms, 10 px/s) bewegt es die Beine. Der Nebel
  /// schiebt es langsamer vor sich her.
  static const _laufTempo = 10 * _px / 1000;

  final List<SchafStand> staende;
  final Fog _fog;
  double _laengeVorher = 0;

  /// Weg der Figur in Feldern, mit allen Zellmitten und Wendepunkten.
  final SpurVerlauf verlauf = SpurVerlauf(behalten: 8);

  /// Wache Schäfchen in der Reihenfolge des Aufwachens.
  late final List<SchafStand> kette = UnmodifiableListView(_kette);
  final List<SchafStand> _kette = [];

  /// Abgegebene Schäfchen, die bis zum Absprung noch mitlaufen.
  final List<SchafStand> _vorDemSprung = [];

  /// Alle, die der Figur gerade nachlaufen, von vorn nach hinten.
  List<SchafStand> get laufende => [..._vorDemSprung, ..._kette];

  /// Alle Abgaben am Tor in diesem Durchgang.
  late final List<Abgabe> abgaben = UnmodifiableListView(_abgaben);
  final List<Abgabe> _abgaben = [];

  /// Die Schäfchen einer Abgabe in der Reihenfolge der Kette.
  List<SchafStand> schafeVon(Abgabe a) => [
    for (final s in staende)
      if (s._abgabe == a) s,
  ]..sort((x, y) => x._nummer - y._nummer);

  /// Zahl der abgegebenen Schäfchen, am Tor und an der Tür.
  int get abgegeben => staende.where((s) => s._abgegeben).length;

  /// In diesem Durchgang ist schon ein Schäfchen aufgewacht.
  bool get geweckt => staende.any((s) => s._wachMs != null);

  /// Die Figur verlässt das Tor-Feld: Alle Schäfchen der Kette gehen ins
  /// Bett. `null`, wenn keines folgt.
  Abgabe? amTorAbgeben({required bool ruhig}) {
    if (_kette.isEmpty) return null;
    final a = Abgabe(_kette.length);
    var platz = staende.where((s) => s._abgabe != null).length;
    for (final (i, s) in _kette.indexed) {
      s
        .._abgegeben = true
        .._abgabe = a
        .._nummer = i + 1
        .._bettPlatz = platz++
        .._ohneSprung = ruhig;
    }
    _vorDemSprung.addAll(_kette);
    _kette.clear();
    _abgaben.add(a);
    return a;
  }

  /// Die Figur geht durch die Tür, die Kette geht mit.
  void durchDieTuer() {
    for (final s in _kette) {
      s._abgegeben = true;
    }
  }

  /// Spielzeit in ms für Atmen und Zzz.
  double get schlafMs => _schlafMs;
  double _schlafMs = 0;

  /// Ort des Begleiters, solange ihm Schäfchen folgen.
  Point<double>? get begleiter => verlauf.hinter(begleiterAbstand);

  /// Lässt die Uhren [ms] weiterlaufen. [ruhig]: „Animationen entfernen“,
  /// wache Schäfchen stehen sofort in der Kette.
  void uhrenWeiter(double ms, {required bool ruhig}) {
    _schlafMs += ms;
    wachUhrWeiter(ms, ruhig: ruhig);
    if (!ruhig) return;
    for (final s in staende) {
      if (s._abgabe != null) s._ohneSprung = true;
    }
  }

  /// Nur Aufwachen und Einreihen gehen um [ms] weiter. Im Rätsel läuft das mit
  /// der Nebel-Uhr, sonst bliebe ein eben gewecktes Schäfchen im Nebel stehen.
  void wachUhrWeiter(double ms, {required bool ruhig}) {
    for (final s in laufende) {
      s._wachMs = s._wachMs! + ms;
      if (ruhig) _fertig(s);
    }
  }

  static void _fertig(SchafStand s) => s._wachMs = max(
    s._wachMs!,
    SchafStand.aufwachenMs + SchafStand.einreihenMs,
  );

  /// Die Figur ist in [p]. Trägt die Stelle in die Spur ein und weckt, was
  /// dort aufwacht: Die Figur muss den Abzweig in den Seitengang hinein
  /// verlassen haben und höchstens ein Feld entfernt sein. Unter dem Nebel
  /// wacht keines auf. Gibt die eben geweckten Schäfchen zurück.
  List<SchafStand> figurBei(Point<double> p, {required bool ruhig}) {
    verlauf.weiter(p);
    final neu = <SchafStand>[];
    for (final s in staende) {
      final abstand = s._abstandImGang(p);
      if (abstand == null) continue;
      if (s.zustand == SchafZustand.schlaeft) {
        if (s._amAbzweig && abstand > 1 - 1e-9) continue;
        if (_fog.covers(s.platz.y.toDouble())) continue;
        s
          .._wachMs = 0
          .._reihe = _kette.length;
        _kette.add(s);
        neu.add(s);
        if (ruhig) _fertig(s);
      }
      if (s._imLauf == SchafZustand.wachtAuf && abstand < s._luecke) {
        s
          .._luecke = abstand
          .._treffpunkt = verlauf.laenge;
      }
    }
    return neu;
  }

  /// Stellt die Kette nach einem Schritt der Nebel-Uhr von [ms] auf. [warten]:
  /// Ab jetzt steht das Spiel (Rätsel offen). Die Schäfchen gleiten dann nur
  /// noch vor dem Nebel her, ihre Laufbilder stehen. [ruhig]: „Animationen
  /// entfernen“.
  void aufstellen(double ms, {required bool warten, required bool ruhig}) {
    final laenge = verlauf.laenge, schritt = laenge - _laengeVorher;
    _laengeVorher = laenge;
    for (final gruppe in [_vorDemSprung, _kette]) {
      _aufruecken(gruppe, laenge, schritt, ms, ruhig: ruhig);
    }
    for (final s in laufende) {
      final alt = s._ort;
      final neu = s._ort = _ortVon(s);
      final laeuft =
          !warten && neu.distanceTo(alt) > max(1e-9, _laufTempo * ms);
      s
        .._gangMs = laeuft != s._laeuft ? 0 : s._gangMs + (warten ? 0 : ms)
        .._laeuft = laeuft;
      final dx = neu.x - alt.x;
      if (dx.abs() > 1e-9) s._schautLinks = dx < 0;
    }
    _vorDemSprung.removeWhere((s) {
      final a = s._abgabe!;
      if (!s._ohneSprung && a.ms < Abgabe.absprungMs(s._nummer)) return false;
      return s._abgesprungen = true;
    });
  }

  /// Kommt der Nebel einem Schäfchen nahe, das tiefer steht als die Figur,
  /// rückt es auf der Spur nur so weit auf wie nötig (LA-78). Es zählt die
  /// Kante aus [Fog], an einer Laterne also die Haltelinie, nie der Stau.
  void _aufruecken(
    List<SchafStand> gruppe,
    double laenge,
    double schritt,
    double ms, {
    required bool ruhig,
  }) {
    if (gruppe.isEmpty) return;
    final sicher = min(_fog.edge + nebelFrei, verlauf.hinter(0)!.y);
    var dahinter = double.infinity;
    for (final s in gruppe.reversed) {
      final platz = schafAbstand(s._reihe!);
      final abstand = dahinter = max(
        figurLuecke,
        verlauf.abstandAbHoehe(min(platz, dahinter - schafLuecke), sicher),
      );
      final ziel = laenge - abstand, alt = s._ziel;
      // Mit der Figur und dem Nebel wandert das Ziel stetig. Springt es,
      // läuft das Schäfchen von dort los, wo es gerade ist.
      if (alt != null && (ziel - alt).abs() > schritt + _px) {
        s
          .._rest = alt + s._restJetzt - ziel
          .._rueckMs = 0;
      }
      s
        .._ziel = ziel
        .._rueckMs += ms;
      if (ruhig) s._rest = 0;
      s
        .._abstand = laenge - ziel - s._restJetzt
        .._aufgerueckt = s._abstand < platz - 1e-6;
    }
  }

  Point<double> _ortVon(SchafStand s) {
    final platz = Point(s.platz.x.toDouble(), s.platz.y.toDouble());
    final abstand = s._abstand;
    switch (s._imLauf) {
      case SchafZustand.schlaeft || SchafZustand.wachtAuf:
        return platz;
      case SchafZustand.reihtSichEin:
        // Erst zur Spur, dann auf ihr entlang zum Platz in der Kette. Die
        // Figur läuft dabei weiter, darum zählt der Anteil am ganzen Weg.
        final anteil =
            (s._wachMs! - SchafStand.aufwachenMs) / SchafStand.einreihenMs;
        final aufSpur = verlauf.laenge - abstand - s._treffpunkt;
        final weg = anteil * (s._luecke + aufSpur.abs());
        if (weg < s._luecke) {
          final n = s._nachbar;
          return Point(
            platz.x + (n.x - platz.x) * weg,
            platz.y + (n.y - platz.y) * weg,
          );
        }
        final stelle = s._treffpunkt + (weg - s._luecke) * aufSpur.sign;
        return verlauf.hinter(verlauf.laenge - stelle) ?? platz;
      default:
        return verlauf.hinter(abstand) ?? platz;
    }
  }
}
