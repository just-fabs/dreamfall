import 'dart:convert';

import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Test-Profil mit sinnvollen Standardwerten.
///
/// B9: `grummelStufe` ist eine Funktion des Fortschritts (`stufeNachLevel`).
/// Ohne Angabe leitet der Helfer sie deshalb aus [naechstesLevel] ab — sonst
/// entstehen Testzustände, die die App nie erzeugt („Stufe 0“ bei Level 3).
Profil testProfil({
  int slot = 1,
  String name = 'Mira',
  String albtraum = 'Grummel',
  int alter = 6,
  int naechstesLevel = 1,
  List<int>? sterne,
  List<bool>? geschafft,
  int? grummelStufe,
  int reisen = 0,
  List<String?>? enden,
  ItemBestand? items,
  bool? abspannGesehen,
  int? hilfen,
}) {
  final stufe =
      grummelStufe ??
      (naechstesLevel > 1 ? stufeNachLevel(naechstesLevel - 1) : 0);
  return Profil(
    slot: slot,
    angelegtAm: DateTime.utc(2026, 11, 8, 20),
    name: name,
    albtraumName: albtraum,
    alter: alter,
    naechstesLevel: naechstesLevel,
    sterneLevel: sterne,
    geschafft: geschafft,
    endeLevel: enden,
    itemBestand: items,
    grummelStufe: stufe,
    hoechsteGrummelStufe: stufe,
    reisen: reisen,
    // R2b-10(d): Wer schon eine Reise hinter sich hat, hat den Abspann
    // gesehen — alles andere ist ein Zustand, den die App nie erzeugt.
    abspannGesehen: abspannGesehen ?? reisen >= 1,
    hilfen: hilfen,
  );
}

/// Repository mit vorbereiteten Daten (synchron, damit Widget-Tests nichts
/// awaiten müssen).
InMemoryProfilRepository repoMit(
  List<Profil> profile, {
  Einstellungen einstellungen = const Einstellungen(),
}) => InMemoryProfilRepository({
  KeyValueProfilRepository.profileKey: KeyValueProfilRepository.profileZuText(
    profile,
  ),
  KeyValueProfilRepository.einstellungenKey: jsonEncode(
    einstellungen.toJson(),
  ),
});

/// Profile aus dem Fake-Speicher lesen.
List<Profil> gespeicherteProfile(InMemoryProfilRepository repo) =>
    KeyValueProfilRepository.profileAusText(
      repo.store.daten[KeyValueProfilRepository.profileKey]!,
    );

Einstellungen gespeicherteEinstellungen(InMemoryProfilRepository repo) =>
    Einstellungen.fromJson(
      jsonDecode(repo.store.daten[KeyValueProfilRepository.einstellungenKey]!),
    );

void setView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> tapText(WidgetTester tester, String t, {int nach = 10}) async {
  expect(find.text(t), findsOneWidget, reason: 'Text „$t“ nicht gefunden');
  await tester.ensureVisible(find.text(t));
  await tester.tap(find.text(t), warnIfMissed: false);
  await frames(tester, nach);
}

Future<void> tapKey(WidgetTester tester, String key, {int nach = 10}) async {
  final f = find.byKey(ValueKey(key));
  expect(f, findsOneWidget, reason: 'Knopf $key fehlt');
  await tester.ensureVisible(f);
  await tester.tap(f, warnIfMissed: false);
  await frames(tester, nach);
}

/// Löst die Eltern-Sperre über die Oberfläche: liest die Aufgabe „a × b = ?“
/// und tippt das Ergebnis.
Future<void> loeseSperre(WidgetTester tester) async {
  final aufgabe = find.textContaining('×');
  expect(aufgabe, findsOneWidget, reason: 'Keine Rechenaufgabe sichtbar');
  final text = tester.widget<Text>(aufgabe).data!;
  final m = RegExp(r'(\d+) × (\d+)').firstMatch(text)!;
  final ergebnis = int.parse(m.group(1)!) * int.parse(m.group(2)!);
  await tester.tap(find.text('$ergebnis'), warnIfMissed: false);
  await frames(tester, 30); // 300 ms Häkchen, dann weiter
}

/// Falsche Antwort der Sperre antippen.
Future<void> falscheSperreAntwort(WidgetTester tester) async {
  final text = tester.widget<Text>(find.textContaining('×')).data!;
  final m = RegExp(r'(\d+) × (\d+)').firstMatch(text)!;
  final ergebnis = int.parse(m.group(1)!) * int.parse(m.group(2)!);
  final knoepfe = [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.data != null && RegExp(r'^\d+$').hasMatch(t.data!)) t.data!,
  ];
  final falsch = knoepfe.firstWhere((t) => t != '$ergebnis');
  await tester.tap(find.text(falsch), warnIfMissed: false);
  await frames(tester, 20);
}
