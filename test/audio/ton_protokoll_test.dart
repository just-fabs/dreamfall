import 'dart:io';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/core/app_version.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/profile/eltern_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/profile_rig.dart';
import '../helpers/puzzle_tapper.dart' show dismissIntro;

/// Ton-Protokoll im Eltern-Menü (D17): Ringpuffer, Anzeige, Kopieren.
void main() {
  setUp(() {
    TonProtokoll.leeren();
    Sfx.out = SilentAudio();
    ElternSperreScreen.sperreZuruecksetzen();
  });
  tearDown(() => TonProtokoll.uhrFuerTest = null);

  test('Ringpuffer hält nur die letzten 600 Einträge, älteste zuerst', () {
    for (var i = 0; i < 700; i++) {
      TonProtokoll.eintrag('Tipp', 'nr=$i');
    }
    final e = TonProtokoll.ereignisse;
    expect(e, hasLength(TonProtokoll.kapazitaet));
    expect(e.first.text, 'nr=100');
    expect(e.last.text, 'nr=699');
    final zeilen = TonProtokoll.alsText(version: '1.3.2+20').trim().split('\n');
    expect(zeilen.first, contains('1.3.2+20'));
    expect(zeilen.first, contains('600 Einträge'));
    expect(zeilen, hasLength(601));
    expect(zeilen[1], contains('nr=100'));
    TonProtokoll.leeren();
    expect(TonProtokoll.ereignisse, isEmpty);
  });

  test('Zeitstempel in Millisekunden seit App-Start', () {
    var ms = 1234;
    TonProtokoll.uhrFuerTest = () => ms;
    TonProtokoll.eintrag('Ton', 'tap');
    ms = 1500;
    TonProtokoll.eintrag('Lebenszyklus', 'paused');
    expect(TonProtokoll.ereignisse.map((e) => e.ms), [1234, 1500]);
    expect(TonProtokoll.alsText(), contains('1234 ms'));
  });

  test('Version in app_version.dart passt zur pubspec.yaml', () {
    final v = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(appVersion, v);
  });

  testWidgets('Spieluhr schreibt Tipp, Wertung und Vorspiel ins Protokoll', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360, 800) * 3;
    addTearDown(tester.view.reset);
    final p = SpieluhrPuzzle.generate(0, Random(2));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: minigameViewFor(p, scale: 3, onSolved: () {}, onFailed: () {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await dismissIntro(tester);
    for (var k = 0; k < 400 && find.text('Jetzt du!').evaluate().isEmpty; k++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(
      find.byKey(const ValueKey('spieluhr-0')),
      warnIfMissed: false,
    );
    await tester.tap(
      find.byKey(const ValueKey('spieluhr-1')),
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 50));
    final t = TonProtokoll.ereignisse
        .map((e) => '${e.art}: ${e.text}')
        .toList();
    expect(t.where((x) => x.startsWith('Vorspiel: Start')), isNotEmpty);
    expect(t.where((x) => x.startsWith('Vorspiel: Ende')), isNotEmpty);
    expect(t.where((x) => x.startsWith('Tipp: pad=')), isNotEmpty);
    expect(t.where((x) => x.startsWith('Wertung: ')), isNotEmpty);
    expect(
      t.where((x) => x.startsWith('Tipp: pad=1 ignoriert')),
      isNotEmpty,
      reason: 'zweiter Tipp fiel ins neue Vorspiel',
    );
    expect(t.where((x) => x.startsWith('Ton: note')), isNotEmpty);
  });

  testWidgets(
    'Eltern-Menü → Ton-Protokoll: zeigt Ereignisse, Kopieren legt den Text in '
    'die Zwischenablage, Leeren und Zurück gehen',
    (tester) async {
      String? kopiert;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            kopiert = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      setView(tester);
      await tester.pumpWidget(
        DreamfallApp(seed: 3, repository: repoMit([testProfil(name: 'Mira')])),
      );
      await frames(tester, 20);
      await tapKey(tester, 'zahnrad');
      await loeseSperre(tester);
      expect(find.text('Ton'), findsOneWidget);

      TonProtokoll.eintrag('Tipp', 'pad=2 erwartet=2 runde=1 pos=0');
      TonProtokoll.eintrag('Wertung', 'roundComplete runde=2 pos=0 fehler=0');
      await tester.ensureVisible(find.byKey(const ValueKey('ton-protokoll')));
      await tapKey(tester, 'ton-protokoll');
      await frames(tester, 5);
      expect(find.text('Ton-Protokoll'), findsWidgets);
      final text = tester.widget<Text>(
        find.byKey(const ValueKey('protokoll-text')),
      );
      expect(text.data, contains('Tipp'));
      expect(text.data, contains('roundComplete'));
      expect(
        text.data!.indexOf('Wertung'),
        lessThan(text.data!.indexOf('Tipp')),
        reason: 'Anzeige: neueste zuerst',
      );

      await tapKey(tester, 'protokoll-kopieren');
      await frames(tester, 3);
      expect(kopiert, isNotNull);
      expect(kopiert, contains('Dreamfall Ton-Protokoll $appVersion'));
      expect(kopiert, contains('Tipp'));
      expect(find.text('Kopiert!'), findsOneWidget);

      await tapKey(tester, 'protokoll-leeren');
      await frames(tester, 3);
      expect(TonProtokoll.ereignisse, isEmpty);
      expect(find.textContaining('Noch keine Ereignisse'), findsOneWidget);

      await tapKey(tester, 'protokoll-zurueck');
      await frames(tester, 5);
      expect(find.text('Ton'), findsOneWidget, reason: 'zurück im Eltern-Menü');
    },
  );
}
