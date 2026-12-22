import 'dart:collection';
import 'dart:math';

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

  /// Spielzeit seit dem Aufwachen in ms, `null` solange es schläft.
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

  SchafZustand get zustand {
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

  final List<SchafStand> staende;
  final Fog _fog;

  /// Weg der Figur in Feldern, mit allen Zellmitten und Wendepunkten.
  final SpurVerlauf verlauf = SpurVerlauf(behalten: 8);

  /// Wache Schäfchen in der Reihenfolge des Aufwachens.
  late final List<SchafStand> kette = UnmodifiableListView(_kette);
  final List<SchafStand> _kette = [];

  /// Spielzeit in ms für Atmen und Zzz.
  double get schlafMs => _schlafMs;
  double _schlafMs = 0;

  /// Ort des Begleiters, solange ihm Schäfchen folgen.
  Point<double>? get begleiter => verlauf.hinter(begleiterAbstand);

  /// Lässt die Uhren [ms] weiterlaufen. [ruhig]: „Animationen entfernen“,
  /// wache Schäfchen stehen sofort in der Kette.
  void uhrenWeiter(double ms, {required bool ruhig}) {
    _schlafMs += ms;
    for (final s in _kette) {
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
      if (s.zustand == SchafZustand.wachtAuf && abstand < s._luecke) {
        s
          .._luecke = abstand
          .._treffpunkt = verlauf.laenge;
      }
    }
    return neu;
  }

  /// Stellt die Kette nach einem Schritt von [ms] auf. [warten]: Ab jetzt
  /// steht das Spiel (Rätsel offen), die Schäfchen stehen mit.
  void aufstellen(double ms, {required bool warten}) {
    for (final s in _kette) {
      final alt = s._ort;
      final neu = s._ort = _ortVon(s);
      final laeuft = !warten && neu.distanceTo(alt) > 1e-9;
      s
        .._gangMs = laeuft == s._laeuft ? s._gangMs + ms : 0
        .._laeuft = laeuft;
      final dx = neu.x - alt.x;
      if (dx.abs() > 1e-9) s._schautLinks = dx < 0;
    }
  }

  Point<double> _ortVon(SchafStand s) {
    final platz = Point(s.platz.x.toDouble(), s.platz.y.toDouble());
    final abstand = schafAbstand(s._reihe!);
    switch (s.zustand) {
      case SchafZustand.schlaeft || SchafZustand.wachtAuf:
        return platz;
      case SchafZustand.folgt:
        return verlauf.hinter(abstand) ?? platz;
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
    }
  }
}
