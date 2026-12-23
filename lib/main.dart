import 'dart:async';
import 'dart:math' show min;

import 'package:dreamfall/audio/flame_audio_out.dart';
import 'package:dreamfall/audio/frame_statistik.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/core/app_version.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/shared_prefs_store.dart';
import 'package:dreamfall/core/startschwierigkeit.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/ui/breathing_card.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/profile/eltern_screens.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/profile/ton_protokoll_screen.dart';
import 'package:dreamfall/ui/schatzkaestchen.dart';
import 'package:dreamfall/ui/setup_screen.dart';
import 'package:dreamfall/ui/swipe_controls.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  FrameStatistik.starten();
  // Tests laufen ohne main() und bleiben damit stumm.
  Sfx.out = FlameAudioOut();
  Sfx.out.preload();
  // Sprachausgabe: vorproduzierte Clips, offline (ux-spec 6, D7).
  ElternSperreScreen.sperreZuruecksetzen();
  // Musik duckt, solange die Stimme spricht (ux-spec 6.2).
  Sprache.out = GeraeteStimme(beiSprechen: Sfx.stimmeSpricht);
  Sprache.vorbereiten();
  runApp(const DreamfallApp());
}

/// Wohin die Eltern-Sperre (A3) führt.
enum SperreZiel { neuesProfil, menue, neuAnfangen }

/// Seiten der App (ux-spec 3.1).
enum AppSeite {
  laedt,
  auswahl, // A1
  hub, // A2
  sperre, // A3
  alter, // A4a
  grusel, // A4b
  uebergabe, // A4c
  kinder, // Figur → Begleiter → Intro → Monsterchen taufen
  level,
  mutBuch, // A8
  schatz, // A8b Schatzkästchen
  menue, // A5
  tonProtokoll, // A5b Ton-Protokoll (Eltern, D17)
  bearbeiten, // A6
  neuAnfangen, // Dialog nach unlesbaren Daten
}

class DreamfallApp extends StatefulWidget {
  const DreamfallApp({
    super.key,
    this.seed,
    this.startLevel = 1,
    this.setup,
    this.repository,
  });

  /// Fester Seed für Tests und Screenshots.
  final int? seed;

  /// Start-Level (zum Testen der Welten).
  final int startLevel;

  /// Fertige Auswahl ohne Profil: startet direkt das Spiel (Tests,
  /// Schwierigkeit dann aus dem Level, nichts wird gespeichert).
  final PlayerSetup? setup;

  /// Ablage der Profile. Standard: shared_preferences (D4). Tests geben
  /// einen `InMemoryProfilRepository`.
  final ProfilRepository? repository;

  @override
  State<DreamfallApp> createState() => _DreamfallAppState();
}

class _DreamfallAppState extends State<DreamfallApp>
    with WidgetsBindingObserver {
  late final ProfilVerwaltung _v = ProfilVerwaltung(
    widget.repository ?? KeyValueProfilRepository(SharedPreferencesStore()),
  );

  AppSeite _seite = AppSeite.laedt;
  SperreZiel _ziel = SperreZiel.menue;
  int? _aktivSlot;
  int? _alter;
  Gruselstufe _grusel = Gruselstufe.kuscheltier;
  int? _bearbeitenSlot;
  int? _loeschenSlot;
  bool _loeschFehler = false;
  SpeicherFehler? _speicherDialog;
  String? _hinweis;
  Timer? _hinweisTimer;
  Timer? _ladeTimer;
  bool _ladeText = false;
  bool _anlegenLaeuft = false;
  int _durchgang = 0;
  DreamfallGame? _game;
  int _gameDurchgang = 0;

  /// Die App war im Hintergrund (`paused`) und ist noch nicht zurück.
  bool _warPausiert = false;

  /// Level, dessen Sticker im Mut-Buch gerade eingeklebt wird (3.9), sonst
  /// `null`. Wird beim Verlassen des Mut-Buchs zurückgesetzt.
  int? _mutBuchSticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.setup != null) {
      // Ohne Profil direkt ins Spiel (Tests).
      _seite = AppSeite.level;
    } else {
      _ladeTimer = Timer(const Duration(seconds: 1), () {
        if (mounted && _seite == AppSeite.laedt) {
          setState(() => _ladeText = true);
        }
      });
      unawaited(_laden());
    }
  }

  /// Review R1-02: Beim Weglegen des Handys steht das Level still.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final imHintergrund = state != AppLifecycleState.resumed;
    TonProtokoll.eintrag('Lebenszyklus', state.name);
    // Nach `paused` → `resumed` Ton neu aufbauen (Effekte, Musik, Sprache);
    // `inactive` allein (Benachrichtigungsleiste) genügt nicht.
    if (state == AppLifecycleState.paused) {
      _warPausiert = true;
      unawaited(Sfx.vorHintergrund());
    }
    if (state == AppLifecycleState.resumed && _warPausiert) {
      _warPausiert = false;
      unawaited(Sfx.nachHintergrund());
      unawaited(Sprache.neuAufbauen());
    }
    _game?.appImHintergrund(imHintergrund);
    // R2b-04: Die Erzählstimme spricht nicht weiter, wenn das Handy
    // weggelegt wird.
    if (imHintergrund) Sprache.stopp();
    // Prozess endet: Ton-Pools freigeben.
    if (state == AppLifecycleState.detached) unawaited(Sfx.out.freigeben());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hinweisTimer?.cancel();
    _ladeTimer?.cancel();
    super.dispose();
  }

  Future<void> _laden() async {
    await _v.laden();
    if (!mounted) return;
    Sfx.einstellungen(_v.einstellungen);
    Sprache.einstellungen(_v.einstellungen);
    _ladeTimer?.cancel();
    setState(() => _seite = AppSeite.auswahl);
    Sfx.music(Music.menu);
  }

  // ---------------------------------------------------------- Navigation

  void _gehe(AppSeite s) {
    setState(() {
      _seite = s;
      _loeschenSlot = null;
      _loeschFehler = false;
      _speicherDialog = null;
      if (s != AppSeite.mutBuch) _mutBuchSticker = null;
    });
    if (s != AppSeite.level) Sfx.music(Music.menu);
    if (s == AppSeite.auswahl || s == AppSeite.hub) {
      // Speicherfehler (3.12): im Kinder-Look einmal ein Wölkchen.
      if (_v.speicherFehlerAbholen() != null) {
        _zeigeHinweis('Speichern hat\nnicht geklappt');
      }
    }
  }

  void _zeigeHinweis(String text) {
    _hinweisTimer?.cancel();
    setState(() => _hinweis = text);
    _hinweisTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _hinweis = null);
    });
  }

  /// Nach einer Eltern-Änderung: offenen Speicherfehler als Dialog zeigen.
  void _pruefeSpeichern() {
    if (!mounted) return;
    final f = _v.speicherFehlerAbholen();
    if (f != null) setState(() => _speicherDialog = f);
  }

  void _oeffneSperre(SperreZiel ziel) {
    _ziel = ziel;
    _durchgang++;
    _gehe(AppSeite.sperre);
  }

  void _sperreGeloest() {
    switch (_ziel) {
      case SperreZiel.neuesProfil:
        _neuesProfilStarten();
      case SperreZiel.menue:
        _gehe(AppSeite.menue);
      case SperreZiel.neuAnfangen:
        _gehe(AppSeite.neuAnfangen);
    }
  }

  void _neuesProfilStarten() {
    if (!_v.kannNeuesProfil) {
      _gehe(AppSeite.menue);
      return;
    }
    _alter = null;
    _grusel = Gruselstufe.kuscheltier;
    _gehe(AppSeite.alter);
  }

  void _waehleProfil(Profil p) {
    _aktivSlot = p.slot;
    unawaited(_v.waehle(p.slot));
    _gehe(AppSeite.hub);
  }

  void _levelStarten() {
    _game = null;
    _gameDurchgang++;
    _gehe(AppSeite.level);
  }

  void _verlasseLevel(AppSeite ziel) {
    Sfx.musikLeise(false);
    _game = null;
    _gehe(ziel);
  }

  Future<void> _profilAnlegen(PlayerSetup setup) async {
    if (_anlegenLaeuft) return;
    _anlegenLaeuft = true;
    try {
      final p = await _v.anlegen(
        setup: setup,
        alter: _alter ?? minAlter,
        gruselstufe: _grusel,
      );
      if (!mounted) return;
      if (p == null) {
        _gehe(AppSeite.auswahl);
        return;
      }
      _aktivSlot = p.slot;
      _levelStarten();
    } finally {
      _anlegenLaeuft = false;
    }
  }

  Future<void> _aenderungSpeichern(Profil p, ProfilAenderung a) async {
    await _v.aendern(
      p.slot,
      (alt) => alt.copyWith(
        albtraumName: a.albtraumName,
        alter: a.alter,
        gruselstufe: a.gruselstufe,
        schwierigkeit: a.schwierigkeitNeu ? startSchwierigkeit(a.alter) : null,
        // D16: Vorrat auf den neuen Höchstwert kappen, nie automatisch füllen.
        hilfen: min(alt.hilfen, hilfenMaxFuer(a.alter)),
      ),
    );
    if (!mounted) return;
    _gehe(AppSeite.menue);
    _zeigeHinweis('Gespeichert');
    _pruefeSpeichern();
  }

  Future<void> _loescheEndgueltig() async {
    final slot = _loeschenSlot;
    if (slot == null) return;
    final ok = await _v.loeschen(slot);
    if (!mounted) return;
    if (!ok) {
      setState(() => _loeschFehler = true);
      return;
    }
    final leer = _v.profile.isEmpty;
    setState(() {
      _loeschenSlot = null;
      _loeschFehler = false;
      if (_seite == AppSeite.bearbeiten) _seite = AppSeite.menue;
      if (leer) _seite = AppSeite.auswahl;
    });
    _zeigeHinweis('Profil gelöscht');
  }

  Future<void> _nochmalSpeichern() async {
    setState(() => _speicherDialog = null);
    await _v.erneutSpeichern();
    _pruefeSpeichern();
  }

  /// Android-Zurück-Taste.
  void _zurueck() {
    if (_loeschenSlot != null) {
      setState(() {
        _loeschenSlot = null;
        _loeschFehler = false;
      });
      return;
    }
    if (_speicherDialog != null) {
      setState(() => _speicherDialog = null);
      return;
    }
    switch (_seite) {
      case AppSeite.laedt:
      case AppSeite.auswahl:
      case AppSeite.uebergabe:
      case AppSeite.kinder:
        break;
      case AppSeite.hub:
      case AppSeite.sperre:
      case AppSeite.alter:
      case AppSeite.menue:
      case AppSeite.neuAnfangen:
        _gehe(AppSeite.auswahl);
      case AppSeite.grusel:
        _gehe(AppSeite.alter);
      case AppSeite.mutBuch:
        _gehe(_aktivSlot != null ? AppSeite.hub : AppSeite.auswahl);
      case AppSeite.schatz:
        _gehe(AppSeite.mutBuch);
      case AppSeite.bearbeiten:
      case AppSeite.tonProtokoll:
        _gehe(AppSeite.menue);
      case AppSeite.level:
        final g = _game;
        if (g == null) break;
        if (g.pausiert) {
          g.weiterTraeumen();
        } else {
          g.pausieren();
        }
    }
  }

  // --------------------------------------------------------------- Bauen

  Profil? get _aktiv => _aktivSlot == null ? null : _v.profil(_aktivSlot!);

  DreamfallGame _neuesSpiel() {
    final p = _aktiv;
    if (p == null) {
      final s = widget.setup ?? const PlayerSetup();
      return DreamfallGame(
        seed: widget.seed,
        startLevel: widget.startLevel,
        figur: s.figur,
        haarfarbe: s.haarfarbe,
        begleiter: s.begleiter,
        playerName: s.name,
        albtraumName: s.albtraumName.isEmpty ? 'Grummel' : s.albtraumName,
      );
    }
    final start = widget.startLevel > 1 ? widget.startLevel : p.naechstesLevel;
    return DreamfallGame(
      seed: widget.seed,
      startLevel: start,
      grummelStufe: p.grummelStufe,
      letztesItem: start > 1 ? p.itemLevel[start - 2] : null,
      besitz: p.items.toSet(),
      getragen: p.getragen,
      beschenkteLevel: {
        for (var n = 1; n <= anzahlLevel; n++)
          if (p.itemLevel[n - 1] != null) n,
      },
      // B3: „Überspringen“ in Zwischensequenz und Finale erst ab der
      // zweiten Reise (4.9).
      ueberspringbar: p.reisen >= 1,
      gruselstufe: p.gruselstufe,
      figur: p.figur,
      haarfarbe: p.haarfarbe,
      begleiter: p.begleiter,
      playerName: p.name,
      albtraumName: p.albtraumName.isEmpty ? 'Grummel' : p.albtraumName,
      alter: p.alter,
      mischSeed: p.mischSeed,
      durchlauf: p.durchlauf,
      neueSpieleAb: p.neueSpieleAb,
      difficultyTracker: DifficultyTracker(
        alter: p.alter,
        raenge: p.schwierigkeit,
      ),
      erklaerungen: p.erklaerungen,
      onRaetselBeendet: (stufen) =>
          unawaited(_v.raetselBeendet(p.slot, stufen)),
      onErklaerung: (t) => unawaited(_v.erklaerungGesehen(p.slot, t)),
      hinweiseGesehen: p.hinweiseGesehen,
      onHinweiseGezaehlt: (level) =>
          unawaited(_v.hinweiseGezaehlt(p.slot, level)),
      torHinweise: p.torHinweise,
      onTorHinweisGezaehlt: (wert) =>
          unawaited(_v.torHinweisGezaehlt(p.slot, wert)),
      laterneHinweise: p.laterneHinweise,
      onLaterneHinweisGezaehlt: (wert) =>
          unawaited(_v.laterneHinweisGezaehlt(p.slot, wert)),
      schafHinweise: p.schafHinweise,
      onSchafHinweisGezaehlt: (wert) =>
          unawaited(_v.schafHinweisGezaehlt(p.slot, wert)),
      versteckHinweise: p.versteckHinweise,
      onVersteckHinweisGezaehlt: (wert) =>
          unawaited(_v.versteckHinweisGezaehlt(p.slot, wert)),
      onLevelEnde: (level, sterne, itemId, funde, schaefchen) => unawaited(
        _v.levelEnde(
          p.slot,
          level,
          sterne,
          itemId,
          funde: funde,
          schaefchen: schaefchen,
        ),
      ),
      onAbspannFertig: () => unawaited(_abspannFertig(p.slot)),
      hilfen: p.hilfen,
      onHilfeGenutzt: () => unawaited(_v.hilfeVerbraucht(p.slot)),
    );
  }

  /// Abspann zu Ende (4.9): Reise speichern, dann ins Mut-Buch.
  Future<void> _abspannFertig(int slot) async {
    await _v.abspannFertig(slot);
    if (!mounted) return;
    _verlasseLevel(AppSeite.mutBuch);
  }

  /// „Nochmal träumen“ (4.9): Level 1, Mut-Sterne bleiben.
  Future<void> _nochmalTraeumen(int slot) async {
    await _v.nochmalTraeumen(slot);
    if (!mounted) return;
    _levelStarten();
  }

  @override
  Widget build(BuildContext context) {
    final dialogOffen = _loeschenSlot != null || _speicherDialog != null;
    return MaterialApp(
      title: 'Dreamfall',
      debugShowCheckedModeBanner: false,
      home: PopScope(
        canPop: _seite == AppSeite.auswahl && !dialogOffen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _zurueck();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF1A2D45),
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Positioned.fill(child: _seitenInhalt()),
              if (_loeschenSlot != null)
                Positioned.fill(child: _loeschenDialog()),
              if (_speicherDialog != null)
                Positioned.fill(
                  child: SpeicherFehlerDialog(
                    zuWenigPlatz: _speicherDialog!.zuWenigPlatz,
                    onNochmal: _nochmalSpeichern,
                    onSpaeter: () => setState(() => _speicherDialog = null),
                  ),
                ),
              if (_hinweis != null) _hinweisWolke(_hinweis!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hinweisWolke(String text) => Positioned.fill(
    child: IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final m = BuehneMass.von(box, MediaQuery.devicePixelRatioOf(context));
          return Stack(
            children: [
              m.at(8, buehneH - 66, 112, 28, Woelkchen(s: m.s, text: text)),
            ],
          );
        },
      ),
    ),
  );

  Widget _loeschenDialog() {
    final p = _v.profil(_loeschenSlot!);
    if (p == null) return const SizedBox.shrink();
    if (_loeschFehler) {
      return ElternFrageDialog(
        titel: 'Löschen',
        text: 'Das Profil konnte\nnicht gelöscht werden.\nBitte noch einmal\nversuchen.',
        ja: 'Nochmal',
        nein: 'Abbrechen',
        onJa: _loescheEndgueltig,
        onNein: () => setState(() {
          _loeschenSlot = null;
          _loeschFehler = false;
        }),
      );
    }
    return ProfilLoeschenDialog(
      name: p.name,
      onAbbruch: () => setState(() => _loeschenSlot = null),
      onEndgueltig: _loescheEndgueltig,
    );
  }

  Widget _eltern(Widget child) => LeerlaufWaechter(
    key: ValueKey(_seite),
    onLeerlauf: () => _gehe(AppSeite.auswahl),
    child: child,
  );

  Widget _seitenInhalt() {
    switch (_seite) {
      case AppSeite.laedt:
        return ProfilAuswahlScreen(
          profile: const [],
          letzterSlot: null,
          laedt: true,
          ladeText: _ladeText,
          onProfil: (_) {},
          onNeu: () {},
          onZahnrad: () {},
        );
      case AppSeite.auswahl:
        return ProfilAuswahlScreen(
          profile: _v.profile,
          letzterSlot: _v.einstellungen.letztesProfil,
          datenDefekt: _v.datenDefekt,
          onProfil: _waehleProfil,
          onNeu: () => _oeffneSperre(SperreZiel.neuesProfil),
          onZahnrad: () => _oeffneSperre(
            _v.datenDefekt ? SperreZiel.neuAnfangen : SperreZiel.menue,
          ),
        );
      case AppSeite.hub:
        final p = _aktiv;
        if (p == null) return const SizedBox.shrink();
        return WeiterspielenScreen(
          profil: p,
          onWeiter: _levelStarten,
          onMutBuch: () => _gehe(AppSeite.mutBuch),
          onZurueck: () => _gehe(AppSeite.auswahl),
          onNochmalTraeumen: p.reiseFertig
              ? () => unawaited(_nochmalTraeumen(p.slot))
              : null,
          // Einmaliges Wölkchen `items_neu` (8.10): danach `neuesGezeigt`.
          onNeuesGezeigt: () {
            unawaited(_v.neuesGezeigt(p.slot));
            if (mounted) setState(() {});
          },
        );
      case AppSeite.sperre:
        return ElternSperreScreen(
          key: ValueKey('sperre-$_durchgang'),
          onGeloest: _sperreGeloest,
          onAbbrechen: () => _gehe(AppSeite.auswahl),
        );
      case AppSeite.alter:
        return _eltern(
          EinrichtungAlterScreen(
            alter: _alter,
            onAlter: (a) => setState(() => _alter = a),
            onWeiter: () => _gehe(AppSeite.grusel),
            onZurueck: () => _gehe(AppSeite.auswahl),
          ),
        );
      case AppSeite.grusel:
        return _eltern(
          EinrichtungGruselScreen(
            stufe: _grusel,
            onStufe: (g) => setState(() => _grusel = g),
            onWeiter: () {
              _durchgang++;
              _gehe(AppSeite.uebergabe);
            },
            onZurueck: () => _gehe(AppSeite.alter),
          ),
        );
      case AppSeite.uebergabe:
        return UebergabeScreen(onLos: () => _gehe(AppSeite.kinder));
      case AppSeite.kinder:
        return SetupScreen(
          key: ValueKey('setup-$_durchgang'),
          introUeberspringbar: _v.profile.isNotEmpty,
          onDone: _profilAnlegen,
        );
      case AppSeite.level:
        final game = _game ??= _neuesSpiel();
        return KeyedSubtree(
          key: ValueKey('level-$_gameDurchgang'),
          child: _gameView(game),
        );
      case AppSeite.mutBuch:
        final p = _aktiv;
        if (p == null) return const SizedBox.shrink();
        return MutBuchScreen(
          profil: p,
          onWeiter: _levelStarten,
          onZahnrad: () => _oeffneSperre(SperreZiel.menue),
          onZurueck: () => _gehe(AppSeite.hub),
          neuerSticker: _mutBuchSticker,
          onSchatz: () => _gehe(AppSeite.schatz),
          onNochmalTraeumen: p.reiseFertig
              ? () => unawaited(_nochmalTraeumen(p.slot))
              : null,
        );
      case AppSeite.schatz:
        final p = _aktiv;
        if (p == null) return const SizedBox.shrink();
        return SchatzkaestchenScreen(
          profil: p,
          // Anziehen/Ausziehen speichert `getragen` sofort (8.10); der Stand
          // der Verwaltung ist sofort aktuell, das Bild baut gleich neu.
          onUmschalten: (id) {
            unawaited(_v.itemUmschalten(p.slot, id));
            if (mounted) setState(() {});
          },
          onWeiter: _levelStarten,
          onZurueck: () => _gehe(AppSeite.mutBuch),
        );
      case AppSeite.menue:
        return _eltern(
          ElternMenueScreen(
            profile: _v.profile,
            einstellungen: _v.einstellungen,
            onAendern: (p) {
              _bearbeitenSlot = p.slot;
              _gehe(AppSeite.bearbeiten);
            },
            onLoeschen: (p) => setState(() => _loeschenSlot = p.slot),
            onNeu: _neuesProfilStarten,
            onEinstellungen: _einstellungenAendern,
            onEinstellungenEnde: _probeTon,
            onZurAuswahl: () => _gehe(AppSeite.auswahl),
            onTonProtokoll: () => _gehe(AppSeite.tonProtokoll),
          ),
        );
      case AppSeite.tonProtokoll:
        return _eltern(
          ElternTonProtokollScreen(
            version: appVersion,
            onZurueck: () => _gehe(AppSeite.menue),
          ),
        );
      case AppSeite.bearbeiten:
        final p = _bearbeitenSlot == null ? null : _v.profil(_bearbeitenSlot!);
        if (p == null) return const SizedBox.shrink();
        return _eltern(
          ProfilBearbeitenScreen(
            key: ValueKey('bearbeiten-${p.slot}'),
            profil: p,
            onSpeichern: (a) => unawaited(_aenderungSpeichern(p, a)),
            onAbbrechen: () => _gehe(AppSeite.menue),
            onLoeschen: () => setState(() => _loeschenSlot = p.slot),
          ),
        );
      case AppSeite.neuAnfangen:
        return Stack(
          children: [
            Positioned.fill(
              child: Buehne(kinder: false, builder: (context, m) => const []),
            ),
            Positioned.fill(
              child: ElternFrageDialog(
                titel: 'Neu anfangen?',
                text: 'Die Profile konnten\nnicht gelesen werden.\nNeu anfangen löscht\nsie. Vorher wurde\nautomatisch eine\nSicherung versucht,\nsie war leider auch\nkaputt.',
                ja: 'Neu anfangen',
                nein: 'Abbrechen',
                jaGefahr: true,
                onJa: () async {
                  await _v.neuAnfangen();
                  if (mounted) _gehe(AppSeite.auswahl);
                },
                onNein: () => _gehe(AppSeite.auswahl),
              ),
            ),
          ],
        );
    }
  }

  void _einstellungenAendern(Einstellungen e) {
    Sfx.einstellungen(e);
    Sprache.einstellungen(e);
    final speichern = _v.setzeEinstellungen(e);
    setState(() {});
    unawaited(speichern.then((_) => _pruefeSpeichern()));
  }

  /// Regler losgelassen: kurze Hörprobe (Effekte: pling; Musik läuft im
  /// Menü ohnehin; Sprache: „So klingt die Sprache.“).
  void _probeTon(String regler) {
    if (regler == 'effekte') Sfx.play(Sound.pling);
    if (regler == 'musik') Sfx.music(Music.menu);
    if (regler == 'sprache') Sprache.sage(VoiceLine.tonTest);
  }

  Widget _gameView(DreamfallGame game) {
    final name = game.albtraumName;
    return SwipeControls(
      onSwipe: game.steer,
      child: GameWidget<DreamfallGame>(
        game: game,
        overlayBuilderMap: {
          Overlays.hud: (context, game) => Hud(game: game),
          Overlays.puzzle: (context, game) {
            final p = game.currentPuzzle;
            if (p == null) return const SizedBox.shrink();
            final pad = MediaQuery.paddingOf(context);
            return ErklaerungKontext(
              zaehler: game.erklaerungen[p.type] ?? 0,
              onLos: () => game.erklaerungGestartet(p.type),
              child: minigameViewFor(
                p,
                scale: game.pixelScale.value,
                topInset: pad.top,
                bottomInset: pad.bottom,
                onSolved: game.puzzleSolved,
                onFailed: game.puzzleFailed,
                buddy: game.begleiter,
                onPause: game.setBreathing,
                hilfen: game.hilfen,
                hilfenMax: game.hilfenMax,
                onHilfeGenutzt: game.hilfeGenutzt,
              ),
            );
          },
          Overlays.atem: (context, game) {
            final pad = MediaQuery.paddingOf(context);
            return BreathingCard(
              scale: game.pixelScale.value,
              buddy: game.begleiter,
              breaths: 3,
              // Spec 6.5.4: Atem-Pause-Knopf getippt → `atem_pause`, dann die
              // Anleitung.
              start: const [VoiceLine.atemPause, VoiceLine.atemAnleitung],
              title: 'Atem-Pause',
              topInset: pad.top,
              bottomInset: pad.bottom,
              onDone: game.endBreathPause,
            );
          },
          Overlays.pause: (context, game) => PauseKarte(
            onWeiter: game.weiterTraeumen,
            onMutBuch: () {
              // Review R1-20: Der Weg über das Mut-Buch baut das Level neu.
              // Das Kind soll das wissen, bevor es seine Sticker anschaut.
              _zeigeHinweis('Dein Level beginnt\ndann von vorn');
              _verlasseLevel(
                _aktiv != null ? AppSeite.mutBuch : AppSeite.auswahl,
              );
            },
            onZumStart: () => _verlasseLevel(AppSeite.auswahl),
          ),
          Overlays.caught: (context, game) => MessageCard(
            game: game,
            sprechen: () => Sprache.sageEingeholt(game.albtraumName),
            title: 'Hihi!',
            text:
                '$name hat dich eingeholt\n'
                'und kitzelt dich.\n'
                'Morgen Nacht schaffst du\'s!',
            button: 'Nochmal',
            onPressed: game.restartLevel,
          ),
          Overlays.ende: (context, game) => EndeAuswahlScreen(game: game),
          Overlays.zwischen: (context, game) =>
              ZwischensequenzScreen(game: game),
          Overlays.finale: (context, game) => FinaleScreen(game: game),
          Overlays.abspann: (context, game) =>
              AbspannScreen(game: game, mutSterne: _aktiv?.mutSterne ?? 0),
          Overlays.won: (context, game) {
            // Spec 4.3, 11.6: r Rätsel-Sterne (dieses Durchgangs, höchstens
            // 4), f gefundene Sternchen und s Schäfchen, am Tor abgegeben oder
            // mit durch die Tür gegangen; gespeichert wird der Bestwert.
            final r = min(4, game.mutSterneLevel);
            final f = game.session.sternchenGefunden;
            final s = game.session.schaefchenAbgegeben;
            return MessageCard(
              game: game,
              // Spec 11.6: `level_geschafft` → `sterne_N` →
              // `sterne_gefunden_f` → `schaefchen_bett_s`.
              sprechen: () => Sprache.sageGeschafft(
                r + f + s,
                funde: f,
                schaefchen: s,
                hilfeZurueck: game.hilfeErstattet,
              ),
              title: 'Guten Morgen!',
              text: 'Du hast es\ngeschafft!',
              sterne: (raetsel: r, gefunden: f, schaefchen: s),
              zusatzzeile: game.hilfeErstattet ? '+1 Hilfe zurück!' : null,
              // B2: zwei Wege (4.3) und das Aufwach-Bild statt Grummel.
              button: 'Nächste Nacht',
              onPressed: game.nextLevel,
              zweiterKnopf: 'Mut-Buch',
              onZweit: () {
                // Das Level ist gespeichert; das Mut-Buch klebt den neuen
                // Sticker ein (3.9). Ohne Profil (Tests) zurück zur Auswahl.
                _mutBuchSticker = game.level;
                _verlasseLevel(
                  _aktiv != null ? AppSeite.mutBuch : AppSeite.auswahl,
                );
              },
              aufwachen: true,
              grummelStufe: stufeNachLevel(game.level),
              grummelSize: 9,
            );
          },
        },
      ),
    );
  }
}
