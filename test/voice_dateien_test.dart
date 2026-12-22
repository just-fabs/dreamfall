import 'dart:io';

import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// R2b-10(e): Jede Voice-ID hat ihre Audiodatei, jede Datei gehört zu einer
/// ID, jeder Eintrag der TSV existiert als Dart-Konstante, und jede in `lib/`
/// benutzte ID ist bekannt. So fällt ein Tippfehler im Code oder ein
/// vergessener Clip in CI auf statt erst auf dem Gerät.
void main() {
  String datei(String id) => 'assets/voice/${voiceFileAlias[id] ?? id}.mp3';

  test('jede ID aus voiceLineText hat eine nicht leere Datei', () {
    final fehlt = <String>[];
    for (final id in voiceLineText.keys) {
      final f = File(datei(id));
      if (!f.existsSync() || f.lengthSync() == 0) fehlt.add(id);
    }
    expect(fehlt, isEmpty, reason: 'Datei fehlt oder ist leer: $fehlt');
  });

  test('keine überzählige Datei in assets/voice', () {
    final erwartet = {
      for (final id in voiceLineText.keys) '${voiceFileAlias[id] ?? id}.mp3',
    };
    final vorhanden = Directory('assets/voice')
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        // .gitkeep hält den Ordner im Repo, die MP3s entstehen im Bau.
        .where((n) => n != '.gitkeep')
        .toSet();
    expect(vorhanden.difference(erwartet), isEmpty);
    expect(erwartet.difference(vorhanden), isEmpty);
    // 145 (6.6) + 18 aus Strang A (16 Erklärungen 8.1.7, fehler_waage,
    // code_aufloesung) + 40 aus Strang C1 (28 ilabel, 7 item_<slot>,
    // item_titel, item_ersetzt, schatz_titel, schatz_leer, items_neu).
    expect(
      vorhanden.length,
      238,
      reason: '145 + 18 + 40 + 1 (hilfe_zurueck, D15) + 4 (Stufe 2d: sterne_5, '
          'sterne_6, sterne_gefunden_1/2) + 2 (Stufe 3d: level_tor_zu/auf) + 17 (Minispiele 2: 16 Erklärungen, schatten_aha) '
          '+ 11 (Aufgaben im Labyrinth: level_laterne, 3 level_schaf_*, 3 versteck_*, '
          'sterne_7/8, schaefchen_bett_1/2)',
    );
  });

  test('jeder TSV-Eintrag existiert als Konstante und in voiceLineText', () {
    final zeilen = File('tool/voice_lines.tsv').readAsLinesSync();
    final ids = [
      for (final z in zeilen.skip(1))
        if (z.trim().isNotEmpty) z.split('\t').first,
    ];
    expect(ids.length, voiceLineText.length);
    final quelle = File('lib/audio/voice_lines.dart').readAsStringSync();
    for (final id in ids) {
      expect(voiceLineText.containsKey(id), isTrue, reason: 'Map: $id');
      expect(
        RegExp("static const \\w+ = '$id';").hasMatch(quelle),
        isTrue,
        reason: 'Konstante in VoiceLine fehlt: $id',
      );
    }
  });

  test('jede in lib/ als Literal benutzte Voice-ID ist bekannt', () {
    const vorsilben =
        'finale|abspann|grummel|ende|elabel|sterne|lob|fehler|atem|mg|level|'
        'setup|taufe|profil|buch|pause|intro|hilfe|bs|name|sperre|uebergabe|'
        'eingeholt|ton|item|ilabel|schatz|versteck|schaefchen';
    final muster = RegExp("'((?:$vorsilben)_[A-Za-z0-9_]+)'");
    final unbekannt = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('voice_lines.dart')) continue;
      for (final m in muster.allMatches(f.readAsStringSync())) {
        final id = m.group(1)!;
        if (!voiceLineText.containsKey(id)) unbekannt.add('${f.path}: $id');
      }
    }
    expect(unbekannt, isEmpty);
  });

  test('gebildete IDs (Minigames, Sterne, Items) haben eine Datei', () {
    final ids = <String>[
      for (final t in MinigameType.values) ...[
        for (var s = 0; s < 3; s++) Sprache.minigameId(t, s),
        Sprache.minigameId(t, 0, kurz: true),
      ],
      for (var n = 0; n <= 8; n++) 'sterne_$n',
      'sterne_gefunden_1',
      'sterne_gefunden_2',
      'schaefchen_bett_1',
      'schaefchen_bett_2',
      for (final i in itemPool) i.sprechId!,
      for (final s in ItemSlot.values) s.sprechId,
      'item_titel',
      'item_ersetzt',
      'schatz_titel',
      'schatz_leer',
      'items_neu',
    ];
    expect(ids.length, greaterThan(30));
    for (final id in ids) {
      expect(voiceLineText.containsKey(id), isTrue, reason: id);
      expect(File(datei(id)).existsSync(), isTrue, reason: id);
    }
  });
}
