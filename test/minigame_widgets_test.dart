import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/logik.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/minigames/wortraten.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Optionaler Screenshot-Ordner: `--dart-define=SHOTS=/pfad`.
const _shots = String.fromEnvironment('SHOTS');

class PuzzleHost {
  bool solved = false;
  bool failed = false;
}

Future<PuzzleHost> pumpPuzzle(WidgetTester tester, Puzzle p) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  final host = PuzzleHost();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: const Color(0xFF6AB06F),
        body: minigameViewFor(
          p,
          // wie im Spiel: 6 Gerätepixel pro Welt-Pixel bei 1080 Breite
          scale: 2,
          onSolved: () => host.solved = true,
          onFailed: () => host.failed = true,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  expect(
    find.byKey(const ValueKey('minigame-los')),
    findsOneWidget,
    reason: 'Erklärung zuerst',
  );
  await dismissIntro(tester);
  return host;
}

void main() {
  for (final type in topfMinigames) {
    // Stichprobe: leichtester, mittlerer und schwerster Rang.
    for (final rang in [0, 3, 6]) {
      testWidgets('${type.label} R$rang: per Antippen lösbar (5 Seeds)', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        for (var seed = 0; seed < 5; seed++) {
          final p = createPuzzle(type, rang, Random(seed * 31 + rang));
          final host = await pumpPuzzle(tester, p);
          await solveByTapping(tester, p);
          expect(p.solved, isTrue, reason: 'Seed $seed');
          expect(p.mistakes, 0, reason: 'Seed $seed');
          expect(find.text('Geschafft!'), findsOneWidget);
          if (seed == 0 && _shots.isNotEmpty) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.pump(const Duration(milliseconds: 1000));
          expect(host.solved, isTrue, reason: 'Seed $seed meldet nicht');
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets('Fehler-Tipp: Rechenquiz graut falsche Antwort aus', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    final p = RechenPuzzle.generate(1, Random(4));
    await pumpPuzzle(tester, p);
    final wrongIdx = p.current.options.indexWhere((o) => o != p.current.answer);
    await tapKey(tester, 'rechnen-$wrongIdx');
    expect(p.mistakes, 1);
    await tapKey(tester, 'rechnen-$wrongIdx');
    expect(p.mistakes, 1, reason: 'zweimal dieselbe falsche zählt nicht');
  });

  testWidgets('Wortraten: 6 falsche Buchstaben → „Neues Wort!“ → onFailed', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    final p = WortPuzzle.generate(1, Random(2));
    final host = await pumpPuzzle(tester, p);
    final wrong = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
        .split('')
        .where((c) => !p.word.contains(c))
        .take(6);
    for (final c in wrong) {
      await tapKey(tester, 'wort-$c');
    }
    expect(find.text('Neues Wort!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(host.failed, isTrue);
    expect(host.solved, isFalse);
  });

  testWidgets('Code-Knacker: Löschen nimmt letzten Stein zurück', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    final p = CodePuzzle.generate(1, Random(3));
    await pumpPuzzle(tester, p);
    await tapKey(tester, 'code-0');
    await tapKey(tester, 'code-1');
    expect(p.currentFilled, 2);
    await tapKey(tester, 'code-undo');
    expect(p.currentFilled, 1);
    expect(p.slots, [0, null, null]);
  });

  testWidgets('Spieluhr: während der Vorführung zählen Tipps nicht', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    final p = SpieluhrPuzzle.generate(0, Random(1));
    await pumpPuzzle(tester, p);
    await tapKey(tester, 'spieluhr-${(p.sequence[0] + 1) % 4}');
    expect(p.mistakes, 0);
    expect(p.round, 1);
  });

  testWidgets(
    'Spieluhr: 10 schnelle Tipps (60 ms, auch gleiche Taste) → 10 Noten in '
    'der richtigen Reihenfolge, kein Tipp-Ton dazwischen',
    (tester) async {
      addTearDown(tester.view.reset);
      final audio = SilentAudio();
      Sfx.out = audio;
      addTearDown(() => Sfx.out = SilentAudio());
      final p = SpieluhrPuzzle.generate(6, Random(1));
      // Zehn Töne, mit gleichen Tasten hintereinander.
      p.sequence
        ..clear()
        ..addAll([0, 0, 1, 2, 2, 3, 3, 1, 0, 0]);
      p.round = 10;
      await pumpPuzzle(tester, p);
      // Vorspielen abwarten („Jetzt du!“).
      for (var i = 0; i < 200 && find.text('Jetzt du!').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Jetzt du!'), findsOneWidget);
      audio.played.clear();
      for (final pad in [0, 0, 1, 2, 2, 3, 3, 1, 0, 0]) {
        await tester.tap(find.byKey(ValueKey('spieluhr-$pad')));
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(p.mistakes, 0);
      expect(audio.played.where((s) => s == Sound.tap), isEmpty);
      expect(
        audio.played.where((s) => s.name.startsWith('note')).toList(),
        [
          Sound.note0, Sound.note0, Sound.note1, Sound.note2, Sound.note2,
          Sound.note3, Sound.note3, Sound.note1, Sound.note0, Sound.note0,
        ],
      );
    },
  );

  if (_shots.isNotEmpty) {
    for (final type in topfMinigames) {
      testWidgets('Screenshot ${type.label}', (tester) async {
        addTearDown(tester.view.reset);
        final p = createPuzzle(type, 1, Random(7));
        await pumpPuzzle(tester, p);
        // Ein paar Züge, damit der Zustand interessant aussieht.
        switch (p) {
          case RechenPuzzle r:
            await tapKey(
              tester,
              'rechnen-${r.current.options.indexWhere((o) => o != r.current.answer)}',
            );
          case WortPuzzle w:
            await tapKey(tester, 'wort-${w.word[0]}');
            await tapKey(tester, 'wort-Q');
          case CodePuzzle c:
            for (final g in [c.code[1], c.code[0], c.code[2], c.code[3]]) {
              await tapKey(tester, 'code-$g');
            }
            await tapKey(tester, 'code-${c.code[0]}');
          case LogikPuzzle l:
            await tapKey(tester, 'logik-0-${l.solution[0]}');
          case SudokuPuzzle s:
            final i = s.cells.indexOf(-1);
            await tapKey(tester, 'sudoku-cell-$i');
            await tapKey(tester, 'sudoku-sym-${s.solution[i]}');
          case SpieluhrPuzzle _:
            await tester.pump(const Duration(milliseconds: 900));
          default:
        }
        await tester.pump(const Duration(milliseconds: 200));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('$_shots/mg-${type.name}.png'),
        );
      });
    }
  }
}
