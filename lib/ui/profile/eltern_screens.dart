// Eltern-Screens der Profile: A3 Sperre, A4 Einrichtung, A5 Menü, A6 Profil
// bearbeiten, A7 Löschen-Dialoge und Speicherfehler-Dialoge (ux-spec 3.4–3.8,
// 3.12). Alles in Eltern-Grau mit orangem Akzent, nicht vorgelesen.

import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/eltern_sperre.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Nach 3 Minuten ohne Eingabe ruft der Wächter [onLeerlauf] (zurück zu A1,
/// die Sperre gilt dann wieder, ux-spec 3.4).
class LeerlaufWaechter extends StatefulWidget {
  const LeerlaufWaechter({
    super.key,
    required this.onLeerlauf,
    required this.child,
    this.dauer = const Duration(minutes: 3),
  });

  final VoidCallback onLeerlauf;
  final Widget child;
  final Duration dauer;

  @override
  State<LeerlaufWaechter> createState() => _LeerlaufWaechterState();
}

class _LeerlaufWaechterState extends State<LeerlaufWaechter> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _neu();
  }

  void _neu() {
    _timer?.cancel();
    _timer = Timer(widget.dauer, widget.onLeerlauf);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _neu(),
    onPointerMove: (_) => _neu(),
    child: widget.child,
  );
}

/// Dialog-Text in Eltern-Farben (Stufe 0,8, mittig).
Widget dialogText(String text, double s, {double size = 0.8}) =>
    buehnenText(text, s, size: size, color: elternText);

/// Dialog über der ganzen Seite; liefert selbst die Bühnen-Maße.
class ElternDialogHost extends StatelessWidget {
  const ElternDialogHost({
    super.key,
    required this.titel,
    required this.inhalt,
    required this.knoepfe,
  });

  final String titel;
  final List<Widget> Function(double s) inhalt;
  final List<Widget> Function(double s) knoepfe;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final m = BuehneMass.von(box, dpr);
        return Stack(
          children: [
            ElternDialog(
              m: m,
              titel: titel,
              inhalt: inhalt(m.s),
              knoepfe: knoepfe(m.s),
            ),
          ],
        );
      },
    );
  }
}

/// Speicherfehler in Eltern-Screens (ux-spec 3.12): „Nochmal“ / „Später“.
class SpeicherFehlerDialog extends StatelessWidget {
  const SpeicherFehlerDialog({
    super.key,
    required this.zuWenigPlatz,
    required this.onNochmal,
    required this.onSpaeter,
  });

  final bool zuWenigPlatz;
  final VoidCallback onNochmal;
  final VoidCallback onSpaeter;

  @override
  Widget build(BuildContext context) => ElternDialogHost(
    titel: 'Speichern',
    inhalt: (s) => [
      dialogText(
        zuWenigPlatz
            ? 'Auf dem Handy ist\nzu wenig Platz.\nBitte Platz schaffen.'
            : 'Konnte nicht\ngespeichert werden.\nBitte noch einmal\nversuchen.',
        s,
      ),
    ],
    knoepfe: (s) => [
      ElternKnopf(
        s: s,
        label: 'Nochmal',
        art: KnopfArt.primaer,
        autofocus: true,
        onTap: onNochmal,
      ),
      ElternKnopf(s: s, label: 'Später', onTap: onSpaeter),
    ],
  );
}

/// Einfacher Dialog mit zwei Knöpfen (Neu anfangen, Löschen fehlgeschlagen).
class ElternFrageDialog extends StatelessWidget {
  const ElternFrageDialog({
    super.key,
    required this.titel,
    required this.text,
    required this.ja,
    required this.nein,
    required this.onJa,
    required this.onNein,
    this.jaGefahr = false,
  });

  final String titel;
  final String text;
  final String ja;
  final String nein;
  final VoidCallback onJa;
  final VoidCallback onNein;
  final bool jaGefahr;

  @override
  Widget build(BuildContext context) => ElternDialogHost(
    titel: titel,
    inhalt: (s) => [dialogText(text, s)],
    knoepfe: (s) => [
      ElternKnopf(
        s: s,
        label: ja,
        art: jaGefahr ? KnopfArt.gefahr : KnopfArt.primaer,
        onTap: onJa,
      ),
      ElternKnopf(s: s, label: nein, autofocus: true, onTap: onNein),
    ],
  );
}

// ------------------------------------------------------------------ A3

/// A3 Eltern-Sperre: Rechenaufgabe, vier Antworten.
class ElternSperreScreen extends StatefulWidget {
  const ElternSperreScreen({
    super.key,
    required this.onGeloest,
    required this.onAbbrechen,
    this.rng,
  });

  final VoidCallback onGeloest;
  final VoidCallback onAbbrechen;
  final Random? rng;

  /// Review R1-21: Die Sperre lebt über den Screen hinaus, damit „Abbrechen“
  /// und Neuöffnen die 30-Sekunden-Sperre nicht aufhebt.
  static ElternSperre? geteilt;

  /// Uhr der Sperre; nur Tests setzen sie (`null` = echte Uhrzeit).
  static DateTime Function()? uhr;

  /// Für Tests und einen frischen App-Start: gemerkte Sperre verwerfen.
  static void sperreZuruecksetzen() {
    geteilt = null;
    uhr = null;
  }

  @override
  State<ElternSperreScreen> createState() => _ElternSperreScreenState();
}

class _ElternSperreScreenState extends State<ElternSperreScreen> {
  late final ElternSperre _sperre;
  Timer? _tick;
  Timer? _weiter;

  /// Einziger Auto-Sprechtext im Eltern-Bereich (ux-spec 6.2): der Hinweis
  /// beim Öffnen der Sperre, 500 ms nach dem Erscheinen.
  Timer? _hinweisTimer;
  bool _hinweisGesagt = false;
  int _wackeln = 0;
  bool _falsch = false;
  int? _richtig;

  @override
  void initState() {
    super.initState();
    if (widget.rng != null) {
      // Tests übergeben `rng` und bekommen eine eigene, isolierte Instanz.
      _sperre = ElternSperre(rng: widget.rng, jetzt: ElternSperreScreen.uhr);
    } else {
      final vorhanden = ElternSperreScreen.geteilt;
      _sperre =
          vorhanden ??
          (ElternSperreScreen.geteilt = ElternSperre(
            jetzt: ElternSperreScreen.uhr,
          ));
      // Bei jedem Öffnen neue Aufgabe und neue Reihenfolge (R2b-03); nur der
      // Sperr-Zustand überlebt den Bildschirm.
      if (vorhanden != null) _sperre.neueAufgabe();
    }
    // Eine laufende Sperre zählt weiter herunter (R2b-02).
    if (_sperre.gesperrt) _starteTick();
    _hinweisTimer = Timer(Sprache.autoVerzoegerung, () {
      if (!mounted) return;
      _hinweisGesagt = true;
      Sprache.sage(VoiceLine.sperreHinweis);
    });
  }

  @override
  void dispose() {
    _hinweisTimer?.cancel();
    if (_hinweisGesagt) Sprache.stopp();
    _tick?.cancel();
    _weiter?.cancel();
    super.dispose();
  }

  void _antwort(int wert) {
    if (_richtig != null) return;
    switch (_sperre.antworte(wert)) {
      case SperrErgebnis.richtig:
        Sfx.play(Sound.correct);
        setState(() => _richtig = wert);
        _weiter = Timer(const Duration(milliseconds: 300), widget.onGeloest);
      case SperrErgebnis.falsch:
        setState(() {
          _falsch = true;
          _wackeln++;
        });
        if (_sperre.gesperrt) _starteTick();
      case SperrErgebnis.gesperrt:
        break;
    }
  }

  void _starteTick() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      // Restzeit kommt aus dem gespeicherten Sperrende, nicht aus dem Timer.
      setState(() {});
      if (!_sperre.gesperrt) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      final a = _sperre.aufgabe;
      final gesperrt = _sperre.gesperrt;
      Widget antwort(int i) => Expanded(
        child: _Wackeln(
          s: s,
          zaehler: _wackeln,
          child: ElternKnopf(
            s: s,
            label: '${a.antworten[i]}',
            art: _richtig == a.antworten[i]
                ? KnopfArt.primaer
                : KnopfArt.sekundaer,
            enabled: !gesperrt,
            h: 24,
            groesse: 1.4,
            onTap: () => _antwort(a.antworten[i]),
          ),
        ),
      );
      return [
        ElternSeite(
          m: m,
          oben: [
            SizedBox(height: 2 * s),
            Center(
              child: ElternBanderole(s: s, text: 'Für Eltern'),
            ),
            SizedBox(height: 10 * s),
            SizedBox(
              height: 30 * s,
              child: elternInfo(
                'Das ist nur für\nErwachsene. Gib das\nGerät deinen Eltern.',
                s,
              ),
            ),
            SizedBox(height: 8 * s),
            Semantics(
              label: a.semantik,
              excludeSemantics: true,
              child: ElternKarte(
                s: s,
                padding: 4,
                child: SizedBox(
                  height: 22 * s,
                  child: buehnenText(
                    a.text,
                    s,
                    size: 1.4,
                    color: elternText,
                    nurEinZeile: true,
                  ),
                ),
              ),
            ),
            SizedBox(height: 4 * s),
            SizedBox(
              height: 10 * s,
              child: gesperrt
                  ? elternInfo(
                      'Bitte kurz warten: ${_sperre.restSekunden}',
                      s,
                      color: elternOrange,
                    )
                  : _falsch
                  ? elternInfo(
                      'Nicht ganz. Neue Aufgabe!',
                      s,
                      color: elternOrange,
                    )
                  : null,
            ),
            SizedBox(height: 4 * s),
            Row(
              children: [
                antwort(0),
                SizedBox(width: 4 * s),
                antwort(1),
              ],
            ),
            SizedBox(height: 4 * s),
            Row(
              children: [
                antwort(2),
                SizedBox(width: 4 * s),
                antwort(3),
              ],
            ),
          ],
          unten: [
            ElternKnopf(
              s: s,
              label: 'Abbrechen',
              h: 22,
              onTap: widget.onAbbrechen,
            ),
          ],
        ),
      ];
    },
  );
}

/// Wackelt einmal, wenn sich [zaehler] erhöht.
class _Wackeln extends StatelessWidget {
  const _Wackeln({required this.s, required this.zaehler, required this.child});

  final double s;
  final int zaehler;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // ux-spec 2.7: bei „Animationen entfernen“ kein Wackeln.
    if (zaehler == 0 || animationenAus) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(zaehler),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      builder: (context, v, child) => Transform.translate(
        offset: Offset(sin(v * pi * 4) * (1 - v) * 3 * s, 0),
        child: child,
      ),
      child: child,
    );
  }
}

// ----------------------------------------------------------------- A4a

const _alterStufen = [4, 5, 6, 7, 8, 9];

/// Sechs Altersrechtecke, 3 × 2 (A4a und A6).
Widget alterAuswahl(double s, int? alter, ValueChanged<int> onAlter) => Column(
  children: [
    for (var r = 0; r < 2; r++) ...[
      if (r > 0) SizedBox(height: 4 * s),
      Row(
        children: [
          for (var c = 0; c < 3; c++) ...[
            if (c > 0) SizedBox(width: 4 * s),
            Expanded(
              child: ElternAuswahl(
                s: s,
                label: '${_alterStufen[r * 3 + c]}',
                semantik: 'Alter ${_alterStufen[r * 3 + c]}',
                groesse: 1.4,
                gewaehlt: alter == _alterStufen[r * 3 + c],
                onTap: () => onAlter(_alterStufen[r * 3 + c]),
              ),
            ),
          ],
        ],
      ),
    ],
  ],
);

/// Drei Nebel-Tempi übereinander (A4b und A6; Feldname bleibt `gruselstufe`).
Widget gruselAuswahl(
  double s,
  Gruselstufe aktuell,
  ValueChanged<Gruselstufe> onWahl,
) {
  const texte = {
    Gruselstufe.kuscheltier: (
      'Gemütlich',
      'Der Nebel kommt\nganz gemütlich.',
    ),
    Gruselstufe.abenteuer: ('Flott', 'Der Nebel ist\netwas schneller.'),
    Gruselstufe.spooky: ('Schnell', 'Der Nebel ist\nam schnellsten.'),
  };
  return Column(
    children: [
      for (final g in Gruselstufe.values) ...[
        ElternAuswahl(
          s: s,
          label: texte[g]!.$1,
          untertext: texte[g]!.$2,
          semantik: texte[g]!.$1,
          groesse: 0.9,
          h: 40,
          gewaehlt: g == aktuell,
          onTap: () => onWahl(g),
        ),
        SizedBox(height: 4 * s),
      ],
    ],
  );
}

/// A4a Alter: keine Vorauswahl, „Weiter“ erst nach Wahl.
class EinrichtungAlterScreen extends StatelessWidget {
  const EinrichtungAlterScreen({
    super.key,
    required this.alter,
    required this.onAlter,
    required this.onWeiter,
    required this.onZurueck,
  });

  final int? alter;
  final ValueChanged<int> onAlter;
  final VoidCallback onWeiter;
  final VoidCallback onZurueck;

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      return [
        ElternSeite(
          m: m,
          oben: [
            Center(
              child: ElternBanderole(s: s, text: 'Für Eltern'),
            ),
            SizedBox(height: 10 * s),
            SizedBox(
              height: 22 * s,
              child: buehnenText(
                'Wie alt ist\ndas Kind?',
                s,
                color: elternCreme,
              ),
            ),
            SizedBox(height: 6 * s),
            alterAuswahl(s, alter, onAlter),
            SizedBox(height: 10 * s),
            SizedBox(
              height: 52 * s,
              child: elternInfo(
                'Das Alter bestimmt,\nwie leicht die Rätsel\nstarten. Danach passt\nsich das Spiel von\nallein an.',
                s,
              ),
            ),
          ],
          unten: [
            Row(
              children: [
                ElternKnopf(
                  s: s,
                  label: 'Zurück',
                  h: 26,
                  w: 40,
                  groesse: 0.8,
                  onTap: onZurueck,
                ),
                SizedBox(width: 4 * s),
                Expanded(
                  child: ElternKnopf(
                    s: s,
                    label: 'Weiter',
                    art: KnopfArt.primaer,
                    h: 26,
                    enabled: alter != null,
                    onTap: onWeiter,
                  ),
                ),
              ],
            ),
          ],
        ),
      ];
    },
  );
}

/// A4b Nebel-Tempo: „Gemütlich“ ist vorausgewählt.
class EinrichtungGruselScreen extends StatelessWidget {
  const EinrichtungGruselScreen({
    super.key,
    required this.stufe,
    required this.onStufe,
    required this.onWeiter,
    required this.onZurueck,
  });

  final Gruselstufe stufe;
  final ValueChanged<Gruselstufe> onStufe;
  final VoidCallback onWeiter;
  final VoidCallback onZurueck;

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      return [
        ElternSeite(
          m: m,
          oben: [
            Center(
              child: ElternBanderole(s: s, text: 'Für Eltern'),
            ),
            SizedBox(height: 8 * s),
            SizedBox(
              height: 22 * s,
              child: buehnenText(
                'Wie schnell kommt\nder Nebel?',
                s,
                color: elternCreme,
              ),
            ),
            SizedBox(height: 4 * s),
            gruselAuswahl(s, stufe, onStufe),
            SizedBox(
              height: 28 * s,
              child: elternInfo(
                'Bei allen Stufen\ngibt es keine\nSchreckmomente.',
                s,
              ),
            ),
          ],
          unten: [
            Row(
              children: [
                ElternKnopf(
                  s: s,
                  label: 'Zurück',
                  h: 26,
                  w: 40,
                  groesse: 0.8,
                  onTap: onZurueck,
                ),
                SizedBox(width: 4 * s),
                Expanded(
                  child: ElternKnopf(
                    s: s,
                    label: 'Weiter',
                    art: KnopfArt.primaer,
                    h: 26,
                    onTap: onWeiter,
                  ),
                ),
              ],
            ),
          ],
        ),
      ];
    },
  );
}

// ------------------------------------------------------------------ A5

/// A5 Eltern-Menü: Profile, Ton, Zur Profilauswahl.
class ElternMenueScreen extends StatelessWidget {
  const ElternMenueScreen({
    super.key,
    required this.profile,
    required this.einstellungen,
    required this.onAendern,
    required this.onLoeschen,
    required this.onNeu,
    required this.onEinstellungen,
    required this.onEinstellungenEnde,
    required this.onZurAuswahl,
    required this.onTonProtokoll,
  });

  final List<Profil> profile;
  final Einstellungen einstellungen;
  final ValueChanged<Profil> onAendern;
  final ValueChanged<Profil> onLoeschen;
  final VoidCallback onNeu;

  /// Während des Ziehens und bei Schalter: sofort anwenden und speichern.
  final ValueChanged<Einstellungen> onEinstellungen;

  /// Regler losgelassen: Probe-Ton.
  final ValueChanged<String> onEinstellungenEnde;
  final VoidCallback onZurAuswahl;

  /// Öffnet das Ton-Protokoll (Fehlersuche am Gerät, D17).
  final VoidCallback onTonProtokoll;

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      final e = einstellungen;
      // Review R3-02 / B19: Bei s = 2 waren die beiden Symbol-Knöpfe nur
      // 36 dp groß; die zentrierte Trefferflächen-Erweiterung überlappte sich
      // um 4 dp, und ein Tipp in die Lücke öffnete den Löschen-Dialog. Jetzt
      // werden die Knöpfe selbst auf 48 dp gezeichnet (knopfKante) und die
      // Zeile wächst mit — die 2-px-Lücke bleibt ohne Treffer.
      final knopfK = knopfKante(18, s);
      final zeilenH = max(40.0, 2 * knopfK + 2);
      return [
        ElternSeite(
          m: m,
          oben: [
            Row(
              children: [
                Expanded(
                  child: ElternBanderole(s: s, text: 'Für Eltern', breit: true),
                ),
                SizedBox(width: 4 * s),
                ElternKnopf(
                  s: s,
                  label: 'Schließen',
                  icon: Icons.close,
                  w: 18,
                  h: 18,
                  onTap: onZurAuswahl,
                ),
              ],
            ),
            SizedBox(height: 8 * s),
            elternUeberschrift('Profile', s),
            if (profile.isEmpty)
              SizedBox(
                height: 14 * s,
                child: buehnenText(
                  'Noch kein Profil.',
                  s,
                  size: 0.8,
                  color: elternKarte,
                  alignment: Alignment.centerLeft,
                ),
              ),
            for (final p in profile) ...[
              ElternKarte(
                s: s,
                dunkel: true,
                padding: 2,
                child: SizedBox(
                  height: zeilenH * s,
                  child: Row(
                    children: [
                      ProfilPortrait(
                        s: s,
                        figur: p.figur,
                        haarfarbe: p.haarfarbe,
                        groesse: 24,
                      ),
                      SizedBox(width: 4 * s),
                      Expanded(
                        child: buehnenText(
                          p.name,
                          s,
                          size: 0.9,
                          color: elternText,
                          alignment: Alignment.centerLeft,
                          nurEinZeile: true,
                        ),
                      ),
                      SizedBox(width: 2 * s),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElternKnopf(
                            key: ValueKey('aendern-${p.slot}'),
                            s: s,
                            label: 'Profil ${p.name} ändern',
                            icon: Icons.edit,
                            w: knopfK,
                            h: knopfK,
                            onTap: () => onAendern(p),
                          ),
                          SizedBox(height: 2 * s),
                          ElternKnopf(
                            key: ValueKey('loeschen-${p.slot}'),
                            s: s,
                            label: 'Profil ${p.name} löschen',
                            icon: Icons.delete_outline,
                            art: KnopfArt.gefahr,
                            w: knopfK,
                            h: knopfK,
                            onTap: () => onLoeschen(p),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 4 * s),
            ],
            if (profile.length < maxProfile)
              ElternKnopf(
                s: s,
                label: 'Neues Profil\nanlegen',
                h: 26,
                groesse: 0.8,
                onTap: onNeu,
              ),
            SizedBox(height: 10 * s),
            elternUeberschrift('Ton', s),
            ElternRegler(
              s: s,
              label: 'Musik',
              wert: e.lautstaerkeMusik,
              onChanged: (v) =>
                  onEinstellungen(e.copyWith(lautstaerkeMusik: v)),
              onChangeEnd: (_) => onEinstellungenEnde('musik'),
            ),
            ElternRegler(
              s: s,
              label: 'Effekte',
              wert: e.lautstaerkeEffekte,
              onChanged: (v) =>
                  onEinstellungen(e.copyWith(lautstaerkeEffekte: v)),
              onChangeEnd: (_) => onEinstellungenEnde('effekte'),
            ),
            ElternRegler(
              s: s,
              label: 'Sprache',
              wert: e.lautstaerkeSprache,
              onChanged: (v) =>
                  onEinstellungen(e.copyWith(lautstaerkeSprache: v)),
              onChangeEnd: (_) => onEinstellungenEnde('sprache'),
            ),
            ElternSchalter(
              s: s,
              label: 'Alles stumm',
              wert: e.stumm,
              onChanged: (v) => onEinstellungen(e.copyWith(stumm: v)),
            ),
            SizedBox(height: 4 * s),
            ElternKnopf(
              key: const ValueKey('ton-protokoll'),
              s: s,
              label: 'Ton-Protokoll',
              groesse: 0.8,
              onTap: onTonProtokoll,
            ),
            SizedBox(height: 10 * s),
            ElternKnopf(
              s: s,
              label: 'Zur Profilauswahl',
              art: KnopfArt.primaer,
              h: 26,
              groesse: 0.9,
              onTap: onZurAuswahl,
            ),
            SizedBox(height: 6 * s),
            SizedBox(
              height: 28 * s,
              child: elternInfo(
                'Dreamfall speichert\nalles nur auf diesem\nGerät.',
                s,
              ),
            ),
          ],
        ),
      ];
    },
  );
}

// ------------------------------------------------------------------ A6

/// Ergebnis von A6.
class ProfilAenderung {
  const ProfilAenderung({
    required this.albtraumName,
    required this.alter,
    required this.gruselstufe,
    required this.schwierigkeitNeu,
  });

  final String albtraumName;
  final int alter;
  final Gruselstufe gruselstufe;

  /// Eltern wollen die Schwierigkeit neu zum Alter einstellen.
  final bool schwierigkeitNeu;
}

/// A6 Profil bearbeiten: Monsterchen-Name, Alter, Nebel-Tempo.
class ProfilBearbeitenScreen extends StatefulWidget {
  const ProfilBearbeitenScreen({
    super.key,
    required this.profil,
    required this.onSpeichern,
    required this.onAbbrechen,
    required this.onLoeschen,
  });

  final Profil profil;
  final ValueChanged<ProfilAenderung> onSpeichern;
  final VoidCallback onAbbrechen;
  final VoidCallback onLoeschen;

  @override
  State<ProfilBearbeitenScreen> createState() => _ProfilBearbeitenState();
}

class _ProfilBearbeitenState extends State<ProfilBearbeitenScreen> {
  late final _ctrl = TextEditingController(text: widget.profil.albtraumName);
  late int _alter = widget.profil.alter;
  late Gruselstufe _stufe = widget.profil.gruselstufe;
  bool _alterFrage = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String get _name => PlayerSetup.cleanName(_ctrl.text).trim();
  bool get _nameOk => PlayerSetup.isValidName(_name);
  bool get _geaendert =>
      _name != widget.profil.albtraumName ||
      _alter != widget.profil.alter ||
      _stufe != widget.profil.gruselstufe;

  void _speichern(bool neu) => widget.onSpeichern(
    ProfilAenderung(
      albtraumName: _name,
      alter: _alter,
      gruselstufe: _stufe,
      schwierigkeitNeu: neu,
    ),
  );

  void _klickSpeichern() {
    if (_alter != widget.profil.alter) {
      setState(() => _alterFrage = true);
    } else {
      _speichern(false);
    }
  }

  @override
  Widget build(BuildContext context) => Buehne(
    kinder: false,
    builder: (context, m) {
      final s = m.s;
      final p = widget.profil;
      return [
        ElternSeite(
          m: m,
          oben: [
            Center(
              child: ElternBanderole(s: s, text: 'Profil ändern'),
            ),
            SizedBox(height: 6 * s),
            Row(
              children: [
                ProfilPortrait(
                  s: s,
                  figur: p.figur,
                  haarfarbe: p.haarfarbe,
                  groesse: 24,
                ),
                SizedBox(width: 6 * s),
                Expanded(
                  child: SizedBox(
                    height: 12 * s,
                    child: buehnenText(
                      p.name,
                      s,
                      color: elternCreme,
                      alignment: Alignment.centerLeft,
                      nurEinZeile: true,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 6 * s),
            SizedBox(
              height: 10 * s,
              child: buehnenText(
                'Name des Monsterchens',
                s,
                size: 0.8,
                color: elternKarte,
                alignment: Alignment.centerLeft,
              ),
            ),
            Container(
              height: 18 * s,
              padding: EdgeInsets.symmetric(horizontal: 4 * s),
              decoration: BoxDecoration(
                color: elternKarte,
                border: Border.all(color: elternRahmen, width: 2 * s),
              ),
              alignment: Alignment.center,
              child: TextField(
                key: const ValueKey('albtraum-feld'),
                controller: _ctrl,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.words,
                autocorrect: false,
                enableSuggestions: false,
                cursorColor: elternText,
                style: pixelText(s, color: elternText),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(PlayerSetup.allowedChars),
                  LengthLimitingTextInputFormatter(PlayerSetup.maxNameLength),
                ],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isCollapsed: true,
                  counterText: '',
                ),
              ),
            ),
            SizedBox(
              height: 10 * s,
              child: Row(
                children: [
                  Expanded(
                    child: _nameOk
                        ? const SizedBox.shrink()
                        : buehnenText(
                            'Der Name darf nicht leer sein.',
                            s,
                            size: 0.8,
                            color: elternOrange,
                            alignment: Alignment.centerLeft,
                            nurEinZeile: true,
                          ),
                  ),
                  SizedBox(
                    width: 28 * s,
                    child: buehnenText(
                      '${_ctrl.text.length}/${PlayerSetup.maxNameLength}',
                      s,
                      size: 0.8,
                      color: elternKarte,
                      alignment: Alignment.centerRight,
                      nurEinZeile: true,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 2 * s),
            Wrap(
              spacing: 4 * s,
              runSpacing: 4 * s,
              children: [
                for (final n in PlayerSetup.albtraumChips)
                  SizedBox(
                    width: 56 * s,
                    child: ElternKnopf(
                      s: s,
                      label: n,
                      // R1-10: mindestens 48 dp hoch (sonst 16 px = 43 dp).
                      h: max(16.0, mindestTreffer(s)),
                      groesse: 0.8,
                      onTap: () => setState(() => _ctrl.text = n),
                    ),
                  ),
              ],
            ),
            SizedBox(height: 8 * s),
            elternUeberschrift('Alter', s),
            alterAuswahl(s, _alter, (a) => setState(() => _alter = a)),
            SizedBox(height: 8 * s),
            elternUeberschrift('Nebel-Tempo', s),
            gruselAuswahl(s, _stufe, (g) => setState(() => _stufe = g)),
            SizedBox(height: 4 * s),
            ElternKnopf(
              s: s,
              label: 'Speichern',
              art: KnopfArt.primaer,
              h: 24,
              enabled: _geaendert && _nameOk,
              onTap: _klickSpeichern,
            ),
            SizedBox(height: 4 * s),
            ElternKnopf(
              s: s,
              label: 'Abbrechen',
              h: 20,
              onTap: widget.onAbbrechen,
            ),
            SizedBox(height: 8 * s),
            ElternKnopf(
              s: s,
              label: 'Profil löschen',
              art: KnopfArt.gefahr,
              h: 18,
              groesse: 0.8,
              onTap: widget.onLoeschen,
            ),
          ],
        ),
        if (_alterFrage)
          Positioned.fill(
            child: ElternFrageDialog(
              titel: 'Alter geändert',
              text: 'Soll die Schwierigkeit\nneu zum Alter passen?\nDann starten alle\nRätsel wieder mit der\nStufe für dieses Alter.',
              ja: 'Ja, neu einstellen',
              nein: 'Nein, so lassen',
              onJa: () => _speichern(true),
              onNein: () => _speichern(false),
            ),
          ),
      ];
    },
  );
}

// ------------------------------------------------------------------ A7

/// A7 Profil löschen: zwei Dialoge nacheinander, Standard ist „Behalten“.
/// Zwischen den Dialogen 300 ms Sperre gegen Doppeltipp.
class ProfilLoeschenDialog extends StatefulWidget {
  const ProfilLoeschenDialog({
    super.key,
    required this.name,
    required this.onAbbruch,
    required this.onEndgueltig,
  });

  final String name;
  final VoidCallback onAbbruch;
  final VoidCallback onEndgueltig;

  @override
  State<ProfilLoeschenDialog> createState() => _ProfilLoeschenState();
}

class _ProfilLoeschenState extends State<ProfilLoeschenDialog> {
  int _stufe = 1;
  bool _bereit = true;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _weiter() {
    if (!_bereit) return;
    setState(() {
      _stufe = 2;
      _bereit = false;
    });
    _timer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _bereit = true);
    });
  }

  @override
  Widget build(BuildContext context) => ElternDialogHost(
    key: ValueKey('loeschen-dialog-$_stufe'),
    titel: _stufe == 1 ? 'Profil löschen?' : 'Wirklich alles löschen?',
    inhalt: (s) => [
      SizedBox(
        height: 10 * s,
        child: buehnenText(
          widget.name,
          s,
          color: elternText,
          nurEinZeile: true,
        ),
      ),
      SizedBox(height: 4 * s),
      dialogText(
        _stufe == 1
            ? 'verliert alle\nMut-Sterne und den\nganzen Fortschritt.'
            : 'Das Mut-Buch ist\ndanach weg. Das geht\nnicht rückgängig.',
        s,
      ),
    ],
    knoepfe: (s) => [
      ElternKnopf(
        s: s,
        label: 'Behalten',
        art: KnopfArt.primaer,
        autofocus: true,
        onTap: widget.onAbbruch,
      ),
      if (_stufe == 1)
        ElternKnopf(s: s, label: 'Weiter', onTap: _weiter)
      else
        ElternKnopf(
          s: s,
          label: 'Endgültig löschen',
          art: KnopfArt.gefahr,
          h: 16,
          groesse: 0.8,
          enabled: _bereit,
          onTap: widget.onEndgueltig,
        ),
    ],
  );
}
