import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart' as rig;
import 'helpers/puzzle_tapper.dart' as tapper;

/// RN1-03: Ein gelöstes Rätsel zählt immer. Ab dem Moment, in dem das
/// Rätsel gelöst ist, bis es geschlossen wird, steht die Spiel-Uhr: Der Nebel
/// kann das Kind in der Pause („Geschafft!“, Wölkchen) nicht mehr einholen.
/// Vor dem Lösen holt er weiter ein wie bisher.

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<void> _pumpe(WidgetTester tester, double sekunden) async {
  final n = (sekunden * 20).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Nebel-Zeit, bei der er die Figur gerade erreicht.
double _fangZeit(DreamfallGame g) {
  final f = g.session.fog;
  return (g.session.mover.y + 1) * f.timeLimit / f.height;
}

void main() {
  late StilleStimme stimme;

  setUp(() {
    Sfx.out = SilentAudio();
    stimme = StilleStimme();
    Sprache.out = stimme;
  });
  tearDown(() => Sfx.einstellungen(const Einstellungen()));

  Future<(DreamfallGame, InMemoryProfilRepository)> start(
    WidgetTester tester,
  ) async {
    rig.setView(tester);
    final repo = rig.repoMit([rig.testProfil(name: 'Mira')]);
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
    await rig.frames(tester, 20);
    await rig.tapText(tester, 'Mira');
    await rig.tapText(tester, 'Weiter träumen');
    await rig.frames(tester, 25);
    return (_game(tester), repo);
  }

  /// Öffnet ein Rätsel am ersten Kristall, wie nach dem Erreichen, und
  /// lässt das Spiel laufen (Erklärung weggetippt, Nebel unterwegs).
  Future<Puzzle> oeffnen(
    WidgetTester tester,
    DreamfallGame g,
    MinigameType type,
  ) async {
    g.session.activePuzzle = g.session.plan.crystals.first;
    g.session.started = true;
    g.puzzleOeffnen(type);
    await rig.frames(tester, 5);
    await tapper.dismissIntro(tester);
    return g.currentPuzzle!;
  }

  /// Tippt, bis das Rätsel gelöst ist, und wartet NICHT auf das Ende.
  Future<void> loeseOhneWarten(WidgetTester tester, Puzzle p) async {
    switch (p) {
      case SchattenPuzzle s:
        for (var n = 0; !s.solved; n++) {
          expect(n, lessThan(3));
          for (final i in s.aufgabe.richtigeKarten) {
            await tapper.tapKey(tester, 'schatten-karte-$i');
          }
          if (!s.solved) await tester.pump(const Duration(milliseconds: 850));
        }
      case SpiegelPuzzle s:
        // Felder weiterschalten, bis der Teich das Spiegelbild zeigt; nicht
        // auf das Ende warten.
        for (var i = 0; i < s.aufgabe.felder; i++) {
          for (var n = 0; s.feld(i) != s.aufgabe.loesung[i]; n++) {
            expect(n, lessThan(3));
            await tapper.tapKey(tester, 'spiegel-feld-$i');
          }
        }
      case SternbildPuzzle s:
        // Sterne der Reihe nach; nicht auf das Bild warten.
        for (var i = 0; i < s.aufgabe.anzahl; i++) {
          await tapper.tapKey(tester, 'stern-$i');
        }
      case WasPasstNichtPuzzle w:
        for (var n = 0; !w.solved; n++) {
          expect(n, lessThan(3));
          await tapper.tapKey(tester, 'passt-karte-${w.aufgabe.zielIndex}');
          if (!w.solved) await tester.pump(const Duration(milliseconds: 850));
        }
      default:
        await tapper.solveByTapping(tester, p);
    }
    expect(p.solved, isTrue);
  }

  /// Die Stimme darf „eingeholt“ nicht sagen.
  void keinEingeholt() {
    expect(stimme.gesagt, isNot(contains(VoiceLine.eingeholt)));
    expect(stimme.gesagt, isNot(contains(VoiceLine.eingeholtHihi)));
  }

  /// Gelöst, Nebel stünde 0,3 s später am Kind: nicht eingeholt, das
  /// Rätsel zählt (Mut-Sterne, Kristall gelöst, Lichtstoß).
  Future<void> zaehlt(
    WidgetTester tester,
    DreamfallGame g,
    Puzzle p,
    int sterneVorher,
  ) async {
    final fog = g.session.fog;
    final fang = _fangZeit(g);
    fog.elapsed = fang - 0.3;
    final eingefroren = fog.elapsed;
    // Die Lösungs-Pause läuft (0,9 s bis 2,9 s): der Nebel steht.
    await _pumpe(tester, 0.5);
    expect(
      g.session.status,
      LevelStatus.playing,
      reason: 'Nebel holt das gelöste Rätsel nicht ein',
    );
    expect(fog.elapsed, eingefroren, reason: 'die Spiel-Uhr steht');
    expect(g.currentPuzzle, isNotNull, reason: 'Pause noch nicht vorbei');
    await _pumpe(tester, 4);
    expect(g.currentPuzzle, isNull, reason: 'Rätsel geschlossen');
    expect(g.session.status, LevelStatus.playing);
    expect(g.mutSterne, greaterThan(sterneVorher), reason: 'Rätsel zählt');
    expect(g.session.solved, contains(g.session.plan.crystals.first));
    // Lichtstoß: der Nebel liegt jetzt weiter hinten als vorher.
    expect(fog.elapsed, lessThan(eingefroren), reason: 'Lichtstoß');
    keinEingeholt();
    expect(tester.takeException(), isNull);
  }

  group('Gelöst zählt immer', () {
    for (final type in [
      MinigameType.schatten,
      MinigameType.spiegel,
      MinigameType.sternbild,
      MinigameType.wasPasstNicht,
      MinigameType.rechnen,
    ]) {
      testWidgets('${type.label}: Nebel 0,3 s vor dem Kind, gelöst', (
        tester,
      ) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        final vorher = g.mutSterne;
        await loeseOhneWarten(tester, p);
        await zaehlt(tester, g, p, vorher);
      });
    }

    testWidgets('Schattenbilder mit Wölkchen (erstes Rätsel): bis 2,9 s Pause', (
      tester,
    ) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.schatten);
      final vorher = g.mutSterne;
      await loeseOhneWarten(tester, p);
      // Mit Wölkchen dauert die Pause länger als 0,9 s.
      g.session.fog.elapsed = _fangZeit(g) - 0.3;
      await _pumpe(tester, 1.5);
      expect(g.currentPuzzle, isNotNull, reason: 'Wölkchen-Pause läuft noch');
      expect(g.session.status, LevelStatus.playing);
      await _pumpe(tester, 4);
      expect(g.currentPuzzle, isNull);
      expect(g.mutSterne, greaterThan(vorher));
      keinEingeholt();
    });

    for (final type in [
      MinigameType.schatten,
      MinigameType.spiegel,
      MinigameType.sternbild,
      MinigameType.wasPasstNicht,
      MinigameType.rechnen,
    ]) {
      testWidgets('${type.label}: nach der Hilfe', (tester) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        final vorher = g.mutSterne;
        await tapper.tapKey(tester, 'hilfe');
        for (var i = 0; i < 2; i++) {
          final flaeche = find.byKey(const ValueKey('atem-flaeche'));
          final geste = await tester.startGesture(tester.getCenter(flaeche));
          await tester.pump(const Duration(milliseconds: 2600));
          await geste.up();
          await tester.pump(const Duration(milliseconds: 2300));
        }
        for (var i = 0; i < 160 && !p.solved; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(p.solved, isTrue);
        expect(p.mitHilfe, isTrue);
        await zaehlt(tester, g, p, vorher);
      });
    }
  });

  group('Vor dem Lösen holt der Nebel weiter ein', () {
    for (final type in [
      MinigameType.schatten,
      MinigameType.spiegel,
      MinigameType.sternbild,
      MinigameType.rechnen,
    ]) {
      testWidgets('${type.label}: offen, Zeit läuft ab', (tester) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        g.session.fog.elapsed = _fangZeit(g) - 0.3;
        await _pumpe(tester, 1);
        expect(p.solved, isFalse);
        expect(g.session.status, LevelStatus.caught);
        expect(g.currentPuzzle, isNull);
        expect(stimme.gesagt, contains(VoiceLine.eingeholt));
      });
    }
  });

  group('Danach läuft der Nebel wieder', () {
    /// Nebel läuft nach dem Schließen wieder (Uhr nicht angehalten).
    Future<void> laeuftWieder(WidgetTester tester, DreamfallGame g) async {
      expect(g.currentPuzzle, isNull);
      expect(g.session.paused, isFalse, reason: 'Uhr freigegeben');
      final vorher = g.session.fog.elapsed;
      await _pumpe(tester, 1);
      expect(g.session.fog.elapsed, greaterThan(vorher + 0.9));
    }

    testWidgets('einfach gelöst und geschlossen', (tester) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.rechnen);
      await loeseOhneWarten(tester, p);
      expect(g.session.paused, isTrue, reason: 'Uhr steht ab dem Lösen');
      await _pumpe(tester, 3);
      await laeuftWieder(tester, g);
    });

    testWidgets('Pause-Karte in der Lösungs-Pause', (tester) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.schatten);
      await loeseOhneWarten(tester, p);
      g.pausieren();
      await _pumpe(tester, 0.5);
      final e = g.session.fog.elapsed;
      g.weiterTraeumen();
      expect(
        g.session.paused,
        isTrue,
        reason: 'Pause-Karte gibt die Uhr des gelösten Rätsels nicht frei',
      );
      await _pumpe(tester, 0.5);
      expect(g.session.fog.elapsed, e);
      await _pumpe(tester, 4);
      await laeuftWieder(tester, g);
    });

    testWidgets('App-Wechsel in der Lösungs-Pause', (tester) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.schatten);
      await loeseOhneWarten(tester, p);
      g.appImHintergrund(true);
      await _pumpe(tester, 0.5);
      g.appImHintergrund(false);
      expect(g.session.paused, isTrue, reason: 'Uhr steht weiter');
      await _pumpe(tester, 4);
      await laeuftWieder(tester, g);
    });

    testWidgets('„Zum Start“ in der Lösungs-Pause, neues Spiel läuft', (
      tester,
    ) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.schatten);
      await loeseOhneWarten(tester, p);
      g.pausieren();
      await rig.frames(tester, 10);
      await rig.tapKey(tester, 'pause-zum-start', nach: 30);
      await rig.tapText(tester, 'Mira');
      await rig.tapText(tester, 'Weiter träumen');
      await rig.frames(tester, 25);
      final neu = _game(tester);
      expect(neu.session.paused, isFalse);
      expect(neu.currentPuzzle, isNull);
      neu.session.started = true;
      final vorher = neu.session.fog.elapsed;
      await _pumpe(tester, 1);
      expect(neu.session.fog.elapsed, greaterThan(vorher + 0.9));
    });
  });

  group('Pause-Karte hält die Uhr nicht dauerhaft an (RN1-05, RN1-06)', () {
    /// Nebel läuft, Figur läuft: die Uhr ist wirklich frei.
    Future<void> spielLaeuft(WidgetTester tester, DreamfallGame g) async {
      expect(g.pausiert, isFalse);
      expect(g.currentPuzzle, isNull);
      expect(g.session.paused, isFalse, reason: 'Uhr freigegeben');
      final vorher = g.session.fog.elapsed;
      Direction? richtung;
      for (final d in Direction.values) {
        g.session.steer(d);
        if (g.session.mover.isMoving) {
          richtung = d;
          break;
        }
      }
      expect(richtung, isNotNull, reason: 'Figur lässt sich losschicken');
      final (x, y) = (g.session.mover.x, g.session.mover.y);
      await _pumpe(tester, 1);
      expect(g.session.fog.elapsed, greaterThan(vorher + 0.9), reason: 'Nebel');
      expect(
        (g.session.mover.x, g.session.mover.y),
        isNot((x, y)),
        reason: 'Figur bewegt sich',
      );
    }

    for (final type in [
      MinigameType.rechnen,
      MinigameType.wasPasstNicht,
      MinigameType.schatten,
      MinigameType.spiegel,
      MinigameType.sternbild,
    ]) {
      testWidgets('${type.label}: Karte 6 s in der Lösungs-Pause', (
        tester,
      ) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        final sterne = g.mutSterne;
        await loeseOhneWarten(tester, p);
        g.pausieren();
        // Test 2: Solange die Karte offen ist, steht der Nebel, auch nachdem
        // das Rätsel dahinter geschlossen hat.
        await _pumpe(tester, 4.5);
        expect(g.currentPuzzle, isNull, reason: 'Rätsel dahinter geschlossen');
        expect(g.pausiert, isTrue);
        expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
        final e = g.session.fog.elapsed;
        await _pumpe(tester, 1.5);
        expect(g.session.fog.elapsed, e, reason: 'Nebel steht hinter Karte');
        g.weiterTraeumen();
        // Das Rätsel zählt genau einmal.
        expect(g.mutSterne, sterne + (p.mitHilfe ? 1 : 2));
        expect(g.session.solved, contains(g.session.plan.crystals.first));
        await spielLaeuft(tester, g);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (type, sekunden) in [
      (MinigameType.rechnen, 0.3),
      (MinigameType.rechnen, 10.0),
      (MinigameType.spiegel, 0.3),
      (MinigameType.spiegel, 10.0),
      (MinigameType.sternbild, 0.3),
      (MinigameType.sternbild, 10.0),
    ]) {
      testWidgets('${type.label}: Begleiter hilft, Zurück, Karte $sekunden s', (tester) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        await tapper.tapKey(tester, 'hilfe');
        for (var i = 0; i < 2; i++) {
          final flaeche = find.byKey(const ValueKey('atem-flaeche'));
          final geste = await tester.startGesture(tester.getCenter(flaeche));
          await tester.pump(const Duration(milliseconds: 2600));
          await geste.up();
          if (i == 0) await tester.pump(const Duration(milliseconds: 2300));
        }
        // Atemübung zu Ende, der Begleiter kommt (1,4 s).
        await _pumpe(tester, 0.2);
        expect(p.solved, isFalse, reason: 'Begleiter hilft noch');
        expect(g.session.paused, isTrue);
        g.pausieren();
        await _pumpe(tester, sekunden);
        if (sekunden > 2) {
          expect(p.solved, isTrue, reason: 'Hilfe fertig hinter der Karte');
        }
        expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
        g.weiterTraeumen();
        await _pumpe(tester, 8);
        expect(p.solved, isTrue);
        await spielLaeuft(tester, g);
      });
    }

    for (final (type, sekunden) in [
      (MinigameType.rechnen, 0.3),
      (MinigameType.rechnen, 10.0),
      (MinigameType.spiegel, 0.3),
      (MinigameType.spiegel, 10.0),
      (MinigameType.sternbild, 0.3),
      (MinigameType.sternbild, 10.0),
    ]) {
      testWidgets('${type.label}: Zurück in der Atemübung, Karte $sekunden s', (tester) async {
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, type);
        await tapper.tapKey(tester, 'hilfe');
        expect(g.session.paused, isTrue);
        g.pausieren();
        await _pumpe(tester, sekunden);
        expect(g.session.paused, isTrue);
        g.weiterTraeumen();
        expect(g.session.paused, isTrue, reason: 'Atemübung hält weiter an');
        await _pumpe(tester, 0.5);
        for (var i = 0; i < 2; i++) {
          final flaeche = find.byKey(const ValueKey('atem-flaeche'));
          final geste = await tester.startGesture(tester.getCenter(flaeche));
          await tester.pump(const Duration(milliseconds: 2600));
          await geste.up();
          await tester.pump(const Duration(milliseconds: 2300));
        }
        for (var i = 0; i < 160 && !p.solved; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(p.solved, isTrue);
        await _pumpe(tester, 5);
        await spielLaeuft(tester, g);
      });
    }

    testWidgets('Atem-Ende hinter der Karte gibt die Uhr nicht frei', (
      tester,
    ) async {
      // Die Hilfe endet (onPause(false)), während die Karte offen ist: Die
      // Uhr bleibt hinter der Karte stehen und gilt erst nach „Weiter
      // träumen“. Im echten Ablauf überdeckt „gelöst“ (Zeile 551) das gleich
      // wieder, darum hier direkt auf dem Spiel.
      final (g, _) = await start(tester);
      await oeffnen(tester, g, MinigameType.rechnen);
      await tapper.tapKey(tester, 'hilfe');
      expect(g.session.paused, isTrue);
      g.pausieren();
      g.setBreathing(false);
      expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
      final e = g.session.fog.elapsed;
      await _pumpe(tester, 1);
      expect(g.session.fog.elapsed, e);
      g.weiterTraeumen();
      expect(g.session.paused, isFalse, reason: 'Atem-Ende gilt jetzt');
    });

    testWidgets('Atem-Pause im HUD endet hinter der Pause-Karte (RN1-08)', (
      tester,
    ) async {
      // `endBreathPause` (HUD-Knopf „Atmen“) läuft über `_uhr`: Ist die
      // Karte offen, steht die Uhr weiter und gilt erst nach „Weiter
      // träumen“.
      final (g, _) = await start(tester);
      g.session.started = true;
      expect(g.canBreathPause, isTrue);
      g.startBreathPause();
      expect(g.session.paused, isTrue, reason: 'Atem-Pause hält an');
      g.pausieren();
      g.endBreathPause();
      expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
      final e = g.session.fog.elapsed;
      await _pumpe(tester, 1);
      expect(g.session.fog.elapsed, e, reason: 'Nebel steht hinter Karte');
      g.weiterTraeumen();
      expect(g.session.paused, isFalse, reason: 'Atem-Ende gilt jetzt');
      await spielLaeuft(tester, g);
    });

    for (final sekunden in [0.3, 10.0]) {
      testWidgets('Rätsel scheitert hinter der Pause-Karte, Karte '
          '$sekunden s (RN1-09)', (tester) async {
        // `puzzleFailed` gibt die Uhr über `_uhr` frei und öffnet ein neues
        // Rätsel. Hinter der Karte bleibt die Uhr stehen; danach steht sie
        // wegen der Erklärung des neuen Rätsels, nach „Los!“ läuft sie.
        final (g, _) = await start(tester);
        final p = await oeffnen(tester, g, MinigameType.rechnen);
        expect(g.session.paused, isFalse, reason: 'Rätsel läuft');
        g.pausieren();
        g.puzzleFailed();
        await _pumpe(tester, sekunden);
        expect(g.pausiert, isTrue);
        expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
        final neu = g.currentPuzzle;
        expect(neu, isNotNull, reason: 'neues Rätsel derselben Art');
        expect(neu, isNot(same(p)));
        final e = g.session.fog.elapsed;
        await _pumpe(tester, 1);
        expect(g.session.fog.elapsed, e, reason: 'Nebel steht hinter Karte');
        g.weiterTraeumen();
        await _pumpe(tester, 0.5);
        await tapper.dismissIntro(tester);
        await _pumpe(tester, 0.3);
        expect(g.session.paused, isFalse, reason: 'Rätsel läuft wieder');
        final vorher = g.session.fog.elapsed;
        await _pumpe(tester, 1);
        expect(g.session.fog.elapsed, greaterThan(vorher + 0.9));
      });
    }

    testWidgets('Karte offen und App-Wechsel (Lösungs-Pause)', (tester) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.rechnen);
      await loeseOhneWarten(tester, p);
      g.pausieren();
      g.appImHintergrund(true);
      await _pumpe(tester, 6);
      g.appImHintergrund(false);
      expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
      g.weiterTraeumen();
      await spielLaeuft(tester, g);
    });

    testWidgets('App im Hintergrund, Karte geht auf, App kommt zurück', (
      tester,
    ) async {
      final (g, _) = await start(tester);
      g.session.started = true;
      g.appImHintergrund(true);
      g.pausieren();
      g.appImHintergrund(false);
      expect(g.session.paused, isTrue, reason: 'Karte offen: Uhr steht');
      await _pumpe(tester, 1);
      g.weiterTraeumen();
      await spielLaeuft(tester, g);
    });
  });

  group('Wie vorher', () {
    testWidgets('Offenes Rätsel: Uhr läuft, nichts hält sie an', (
      tester,
    ) async {
      final (g, _) = await start(tester);
      final p = await oeffnen(tester, g, MinigameType.rechnen);
      expect(p.solved, isFalse);
      final e = g.session.fog.elapsed;
      await _pumpe(tester, 1);
      expect(g.session.paused, isFalse);
      expect(g.session.fog.elapsed, greaterThan(e + 0.9));
    });
  });
}
