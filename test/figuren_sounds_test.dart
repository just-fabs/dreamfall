import 'dart:io';
import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flutter_test/flutter_test.dart';

/// Figuren-Sounds (UX-Spec (Vault) 8.6): Auslöser → Datei-Gruppe,
/// Zufall ohne Wiederholung, Mindestabstand, Stumm/Lautstärke/Stimme.
void main() {
  late List<Sound> gespielt;
  late Duration jetzt;
  late double effekte;
  late bool stimme;
  late FigurenSounds f;

  FigurenSounds bauen({int seed = 1}) => FigurenSounds(
    spielen: gespielt.add,
    effekteLautstaerke: () => effekte,
    stimmeSpricht: () => stimme,
    rng: Random(seed),
    uhr: () => jetzt,
  );

  void warte(int sekunden) => jetzt += Duration(seconds: sekunden);

  setUp(() {
    gespielt = [];
    jetzt = const Duration(seconds: 100);
    effekte = 0.8;
    stimme = false;
    f = bauen();
  });

  const hunde = {Sound.hund1, Sound.hund2, Sound.hund3};
  const roboter = {Sound.robi1, Sound.robi2, Sound.robi3};
  const baeren = {Sound.baer1, Sound.baer2, Sound.baer3};

  group('Gruppen und Pools', () {
    test('je Begleiter 3 Dateien (8.6.1)', () {
      expect(begleiterGruppe(Begleiter.schnuffi), hunde);
      expect(begleiterGruppe(Begleiter.robi), roboter);
      expect(begleiterGruppe(Begleiter.baeri), baeren);
    });

    test('Freude und Zwischensequenz je Begleiter (8.6.3)', () {
      expect(begleiterFreude(Begleiter.schnuffi), Sound.hund2);
      expect(begleiterFreude(Begleiter.robi), Sound.robi3);
      expect(begleiterFreude(Begleiter.baeri), Sound.baer3);
      expect(begleiterZwischensequenz(Begleiter.schnuffi), Sound.hund2);
      expect(begleiterZwischensequenz(Begleiter.baeri), Sound.baer3);
      expect(begleiterZwischensequenz(Begleiter.robi), Sound.robi2);
    });

    test('Pool-Größen mit Schnarchen laut Tabelle: 7 / 8 / 10 (8.6.2)', () {
      for (final s in [0, 1]) {
        expect(grummelPoolMitSchlaf(s), hasLength(7), reason: 'Stufe $s');
      }
      // Spec-Text sagt 9, die Tabelle ergibt 8 (siehe PR-Beschreibung).
      for (final s in [2, 3, 4]) {
        expect(grummelPoolMitSchlaf(s), hasLength(8), reason: 'Stufe $s');
      }
      for (final s in [5, 6, 7, 8]) {
        expect(grummelPoolMitSchlaf(s), hasLength(10), reason: 'Stufe $s');
      }
    });

    test('Stufe 0–1: Mümpfel ja; Quietsch, Seufzer, Tröt, Jauchzer nein', () {
      for (final s in [0, 1]) {
        final p = grummelPool(s).map((e) => e.sound).toSet();
        expect(p, contains(Sound.grummelMuempfel));
        expect(p, contains(Sound.giggle));
        expect(
          p.intersection({
            Sound.grummelQuietsch,
            Sound.grummelSeufzer,
            Sound.grummelTroet,
            Sound.grummelJauchzer,
          }),
          isEmpty,
        );
      }
    });

    test('Stufe 2–4: Quietsch und Seufzer dazu, kein Mümpfel/Tröt/Jauchzer', () {
      for (final s in [2, 3, 4]) {
        final p = grummelPool(s).map((e) => e.sound).toSet();
        expect(p, containsAll([Sound.grummelQuietsch, Sound.grummelSeufzer]));
        expect(p, isNot(contains(Sound.grummelMuempfel)));
        expect(p, isNot(contains(Sound.grummelTroet)));
        expect(p, isNot(contains(Sound.grummelJauchzer)));
      }
    });

    test('Stufe 5–8: Tröt und Jauchzer dazu, kein Mümpfel', () {
      for (final s in [5, 6, 7, 8]) {
        final p = grummelPool(s).map((e) => e.sound).toSet();
        expect(p, containsAll([Sound.grummelTroet, Sound.grummelJauchzer]));
        expect(p, isNot(contains(Sound.grummelMuempfel)));
      }
    });

    test('Schnarchen liegt nie im Pool des wachen Grummels', () {
      for (var s = 0; s <= 8; s++) {
        expect(
          grummelPool(s).map((e) => e.sound),
          isNot(contains(Sound.grummelSchnarchen)),
        );
      }
    });

    test('Kichern-Gewicht: selten 0,3 / normal 1 / häufig 3', () {
      double w(int s) =>
          grummelPool(s).firstWhere((e) => e.sound == Sound.giggle).gewicht;
      expect(w(0), 0.3);
      expect(w(1), 0.3);
      expect(w(3), 1);
      expect(w(5), 3);
      expect(w(8), 3);
    });

    test('Item-Slot-Reaktionen (8.6.3)', () {
      expect(grummelItem(ItemSlot.gesicht, 3), Sound.grummelHicks);
      expect(grummelItem(ItemSlot.hals, 3), Sound.giggle);
      expect(grummelItem(ItemSlot.hand, 3), Sound.grummelPfffft);
      expect(grummelItem(ItemSlot.koerper, 3), Sound.grummelBlorp);
      expect(grummelItem(ItemSlot.fuesse, 3), Sound.grummelGluckser);
      expect(grummelItem(ItemSlot.kopf, 3), Sound.grummelQuietsch);
      expect(grummelItem(ItemSlot.kopf, 6), Sound.grummelJauchzer);
      expect(grummelItem(ItemSlot.daneben, 3), Sound.grummelSeufzer);
      // Seufzer fehlt im Pool von Stufe 0–1 → Kichern.
      expect(grummelItem(ItemSlot.daneben, 1), Sound.giggle);
    });
  });

  group('Auslöser: Antippen', () {
    test('Begleiter antippen → 1 aus 3 seiner Gruppe', () {
      for (final (b, gruppe) in [
        (Begleiter.schnuffi, hunde),
        (Begleiter.robi, roboter),
        (Begleiter.baeri, baeren),
      ]) {
        gespielt.clear();
        f = bauen();
        expect(f.begleiterAntippen(b), isTrue);
        expect(gespielt, hasLength(1));
        expect(gruppe, contains(gespielt.single), reason: '$b');
      }
    });

    test('Grummel antippen → ein Laut aus dem Stufenpool', () {
      for (final stufe in [0, 3, 7]) {
        gespielt.clear();
        f = bauen();
        expect(f.grummelAntippen(stufe), isTrue);
        final erlaubt = grummelPool(stufe).map((e) => e.sound);
        expect(erlaubt, contains(gespielt.single), reason: 'Stufe $stufe');
      }
    });

    test('über viele Würfe kommt nur Erlaubtes und jedes Pool-Mitglied vor', () {
      for (final stufe in [0, 3, 8]) {
        final erlaubt = grummelPool(stufe).map((e) => e.sound).toSet();
        gespielt.clear();
        f = bauen(seed: stufe);
        for (var i = 0; i < 600; i++) {
          warte(5);
          f.grummelAntippen(stufe);
        }
        expect(gespielt.toSet(), erlaubt, reason: 'Stufe $stufe');
      }
    });

    test('Kichern ist ab Stufe 5 häufiger als bei Stufe 0', () {
      int kichern(int stufe) {
        gespielt.clear();
        f = bauen(seed: 7);
        for (var i = 0; i < 1000; i++) {
          warte(5);
          f.grummelAntippen(stufe);
        }
        return gespielt.where((s) => s == Sound.giggle).length;
      }

      expect(kichern(8), greaterThan(kichern(0) * 3));
    });
  });

  group('Keine direkte Wiederholung', () {
    test('Begleiter: nie zweimal derselbe Laut hintereinander', () {
      for (var seed = 0; seed < 20; seed++) {
        gespielt.clear();
        f = bauen(seed: seed);
        for (var i = 0; i < 50; i++) {
          warte(4);
          f.begleiterAntippen(Begleiter.robi);
        }
        for (var i = 1; i < gespielt.length; i++) {
          expect(gespielt[i], isNot(gespielt[i - 1]), reason: 'seed $seed');
        }
        expect(gespielt.toSet(), roboter, reason: 'alle 3 kommen vor');
      }
    });

    test('Grummel: nie zweimal derselbe Laut hintereinander', () {
      for (var seed = 0; seed < 20; seed++) {
        gespielt.clear();
        f = bauen(seed: seed);
        for (var i = 0; i < 80; i++) {
          warte(5);
          f.grummelAntippen(i % 9);
        }
        for (var i = 1; i < gespielt.length; i++) {
          expect(gespielt[i], isNot(gespielt[i - 1]), reason: 'seed $seed');
        }
      }
    });

    test('waehleOhneWiederholung: ein einziger Kandidat bleibt erlaubt', () {
      final s = waehleOhneWiederholung(
        [(sound: Sound.hund1, gewicht: 1)],
        Random(1),
        letzter: Sound.hund1,
      );
      expect(s, Sound.hund1);
    });
  });

  group('Entprellung (Mindestabstand)', () {
    test('Begleiter: 3 s', () {
      expect(f.begleiterAntippen(Begleiter.baeri), isTrue);
      warte(2);
      expect(f.begleiterAntippen(Begleiter.baeri), isFalse);
      expect(gespielt, hasLength(1));
      jetzt += const Duration(milliseconds: 1000);
      expect(f.begleiterAntippen(Begleiter.baeri), isTrue);
      expect(gespielt, hasLength(2));
    });

    test('Grummel: 4 s', () {
      expect(f.grummelAntippen(4), isTrue);
      warte(3);
      expect(f.grummelAntippen(4), isFalse);
      warte(1);
      expect(f.grummelAntippen(4), isTrue);
      expect(gespielt, hasLength(2));
    });

    test('verworfene Sounds verlängern den Abstand nicht', () {
      f.grummelAntippen(4);
      warte(3);
      f.grummelAntippen(4); // verworfen
      warte(1); // 4 s seit dem ersten
      expect(f.grummelAntippen(4), isTrue);
    });

    test('Begleiter und Grummel entprellen unabhängig', () {
      expect(f.begleiterAntippen(Begleiter.robi), isTrue);
      expect(f.grummelAntippen(2), isTrue);
      expect(gespielt, hasLength(2));
    });
  });

  group('Tore: Stumm, Lautstärke 0, Stimme, Hintergrund', () {
    test('Effekt-Lautstärke 0 (auch Stumm) → nichts erklingt', () {
      effekte = 0;
      expect(f.begleiterAntippen(Begleiter.schnuffi), isFalse);
      expect(f.grummelAntippen(2), isFalse);
      f.levelStart(Begleiter.schnuffi, 1);
      f.raetselGeloest(Begleiter.schnuffi, 2);
      f.eingeholt();
      expect(f.aufwachen(), isFalse);
      expect(gespielt, isEmpty);
    });

    test('Stumm-Einstellung ergibt Effekt-Lautstärke 0', () {
      const stumm = Einstellungen(stumm: true);
      expect(stumm.effekte, 0);
      Sfx.einstellungen(stumm);
      expect(Sfx.effekteLautstaerke, 0);
      Sfx.einstellungen(const Einstellungen());
      expect(Sfx.effekteLautstaerke, closeTo(0.8, 1e-9));
    });

    test('Grummel schweigt, solange die Erzählstimme spricht (verworfen)', () {
      stimme = true;
      expect(f.grummelAntippen(2), isFalse);
      expect(f.aufwachen(), isFalse);
      f.eingeholt();
      expect(gespielt, isEmpty);
      // Nicht verzögert: nach der Stimme kommt nichts nach.
      stimme = false;
      expect(gespielt, isEmpty);
      // Und der Mindestabstand wurde nicht verbraucht.
      expect(f.grummelAntippen(2), isTrue);
    });

    test('Begleiter spielt auch während die Stimme spricht', () {
      stimme = true;
      expect(f.begleiterAntippen(Begleiter.baeri), isTrue);
    });

    test('App im Hintergrund → still', () {
      f.imHintergrund = true;
      expect(f.begleiterAntippen(Begleiter.robi), isFalse);
      expect(f.grummelAntippen(2), isFalse);
      expect(gespielt, isEmpty);
      f.imHintergrund = false;
      expect(f.begleiterAntippen(Begleiter.robi), isTrue);
    });

    test('Effekte-Regler im Einstellungs-Pfad: Lautstärke 0 % → still', () {
      Sfx.einstellungen(const Einstellungen(lautstaerkeEffekte: 0));
      expect(Sfx.effekteLautstaerke, 0);
      Sfx.einstellungen(const Einstellungen());
    });
  });

  group('Auslöser: Level-Start', () {
    test('Level 1–3 und jedes 5.: Begleiter dabei', () {
      expect(
        [for (var l = 1; l <= 16; l++) begleiterBeiLevelStart(l)],
        [
          true, true, true, false, true, false, false, false, false, //
          true, false, false, false, false, true, false,
        ],
      );
    });

    test('Level 2: 1 Begleiter-Laut plus Schnarchen (einmal)', () {
      f.levelStart(Begleiter.schnuffi, 2);
      expect(gespielt, hasLength(2));
      expect(hunde, contains(gespielt[0]));
      expect(gespielt[1], Sound.grummelSchnarchen);
    });

    test('Level 4: kein Begleiter, nur Schnarchen', () {
      f.levelStart(Begleiter.schnuffi, 4);
      expect(gespielt, [Sound.grummelSchnarchen]);
    });

    test('Schnarchen nur einmal je Level; neues Level wieder', () {
      f.levelStart(Begleiter.robi, 4);
      warte(10);
      f.levelStart(Begleiter.robi, 4);
      expect(gespielt, [Sound.grummelSchnarchen]);
      f.neuesLevel();
      f.levelStart(Begleiter.robi, 4);
      expect(gespielt, [Sound.grummelSchnarchen, Sound.grummelSchnarchen]);
    });

    test('Schnarchen schweigt bei Stimme und zählt dann nicht als gespielt', () {
      stimme = true;
      f.levelStart(Begleiter.robi, 4);
      expect(gespielt, isEmpty);
      stimme = false;
      f.levelStart(Begleiter.robi, 4);
      expect(gespielt, [Sound.grummelSchnarchen]);
    });

    test('Erster Wisch: Aufwachen = Gluckser, auch direkt nach dem Schnarchen', () {
      f.levelStart(Begleiter.robi, 4);
      expect(f.aufwachen(), isTrue);
      expect(gespielt, [Sound.grummelSchnarchen, Sound.grummelGluckser]);
    });
  });

  group('Auslöser: Rätsel, Minigame, Hilfe', () {
    test('Rätsel gelöst: Freude + Blörp (Stufe 0–3)', () {
      for (final stufe in [0, 1, 2, 3]) {
        gespielt.clear();
        f = bauen();
        f.raetselGeloest(Begleiter.schnuffi, stufe);
        expect(gespielt, [Sound.hund2, Sound.grummelBlorp], reason: '$stufe');
      }
    });

    test('Rätsel gelöst: Freude + Kichern (ab Stufe 4)', () {
      for (final stufe in [4, 6, 8]) {
        gespielt.clear();
        f = bauen();
        f.raetselGeloest(Begleiter.robi, stufe);
        expect(gespielt, [Sound.robi3, Sound.giggle], reason: '$stufe');
      }
    });

    test('Rätsel gelöst: Bäri → baer_3', () {
      f.raetselGeloest(Begleiter.baeri, 2);
      expect(gespielt.first, Sound.baer3);
    });

    test('Hilfe kommt: 1 aus 3', () {
      f.hilfeKommt(Begleiter.baeri);
      expect(baeren, contains(gespielt.single));
    });
  });

  group('Auslöser: Eingeholt, Zwischensequenz, Finale', () {
    test('Eingeholt: Kichern + Pfffft, freundlich', () {
      f.eingeholt();
      expect(gespielt, [Sound.giggle, Sound.grummelPfffft]);
    });

    test('Eingeholt: Mindestabstand gilt', () {
      f.grummelAntippen(1);
      gespielt.clear();
      warte(2);
      f.eingeholt();
      expect(gespielt, isEmpty);
    });

    test('Zwischensequenz Bild 2: Begleiter-Reaktion + Grummel Nr. 1/3', () {
      f.zwischensequenz(Begleiter.schnuffi, nummer: 1);
      expect(gespielt, [Sound.hund2, Sound.giggle]);
      gespielt.clear();
      f = bauen();
      f.zwischensequenz(Begleiter.robi, nummer: 3);
      expect(gespielt, [Sound.robi2, Sound.grummelJauchzer]);
      gespielt.clear();
      f = bauen();
      f.zwischensequenz(Begleiter.baeri, nummer: 2);
      expect(gespielt, [Sound.baer3]);
    });

    test('Finale: Freude; Bild 4 Jauchzer, Bild 5 Kichern, Bild 6 nur Freude', () {
      f.finale(Begleiter.robi, bild: 4);
      expect(gespielt, [Sound.robi3, Sound.grummelJauchzer]);
      gespielt.clear();
      f = bauen();
      f.finale(Begleiter.robi, bild: 5);
      expect(gespielt, [Sound.robi3, Sound.giggle]);
      gespielt.clear();
      f = bauen();
      f.finale(Begleiter.robi, bild: 6);
      expect(gespielt, [Sound.robi3]);
    });
  });

  group('Die App-Instanz (Figuren)', () {
    tearDown(() {
      Sfx.out = SilentAudio();
      Sfx.einstellungen(const Einstellungen());
      Sfx.stimmeSpricht(false);
    });

    test('spielt über Sfx.out; Wechsel der Ausgabe setzt die Entprellung zurück',
        () {
      final a = SilentAudio();
      Sfx.out = a;
      expect(Figuren.sounds.begleiterAntippen(Begleiter.schnuffi), isTrue);
      expect(Figuren.sounds.begleiterAntippen(Begleiter.schnuffi), isFalse);
      expect(a.played, hasLength(1));
      final b = SilentAudio();
      Sfx.out = b;
      expect(Figuren.sounds.begleiterAntippen(Begleiter.schnuffi), isTrue);
      expect(b.played, hasLength(1));
    });

    test('Stumm gilt in der App-Instanz', () {
      final a = SilentAudio();
      Sfx.out = a;
      Sfx.einstellungen(const Einstellungen(stumm: true));
      expect(Figuren.sounds.begleiterAntippen(Begleiter.robi), isFalse);
      expect(a.played, isEmpty);
    });

    test('Stimme gilt in der App-Instanz (Grummel verworfen)', () {
      final a = SilentAudio();
      Sfx.out = a;
      Sfx.stimmeSpricht(true);
      expect(Figuren.sounds.grummelAntippen(3), isFalse);
      expect(a.played, isEmpty);
    });
  });

  group('Dateien', () {
    final dir = Directory('assets/audio');

    test('jeder Sound hat eine Datei unter assets/audio', () {
      for (final s in Sound.values) {
        expect(
          File('${dir.path}/${s.datei}').existsSync(),
          isTrue,
          reason: 'fehlt: ${s.datei} (${s.name})',
        );
      }
    });

    test('die 19 Figuren-Dateien und giggle gehören zu Sound-Werten', () {
      const erwartet = [
        'hund_1', 'hund_2', 'hund_3', 'robi_1', 'robi_2', 'robi_3', //
        'baer_1', 'baer_2', 'baer_3', 'grummel_gluckser', 'grummel_blorp',
        'grummel_hicks', 'grummel_pfffft', 'grummel_muempfel',
        'grummel_schnarchen', 'grummel_quietsch', 'grummel_seufzer',
        'grummel_troet', 'grummel_jauchzer',
      ];
      final dateien = Sound.values.map((s) => s.datei).toSet();
      for (final n in erwartet) {
        expect(dateien, contains('$n.wav'), reason: n);
      }
      expect(dateien, contains('giggle.wav'));
    });

    test('jede in figuren_sounds.dart genannte Sound-Konstante existiert', () {
      final quelle = File('lib/audio/figuren_sounds.dart').readAsStringSync();
      final namen = RegExp(
        r'Sound\.(\w+)',
      ).allMatches(quelle).map((m) => m.group(1)!).toSet();
      final bekannt = Sound.values.map((s) => s.name).toSet();
      for (final n in namen) {
        expect(bekannt, contains(n), reason: 'Sound.$n');
      }
    });

    test('Vorladen: jeder vorgeladene Dateiname existiert, ohne Doppel-.wav', () {
      final namen = vorladeDateien();
      expect(namen, hasLength(Sound.values.length));
      for (final n in namen) {
        expect(n, isNot(contains('.wav.wav')), reason: n);
        expect(File('${dir.path}/$n').existsSync(), isTrue, reason: 'fehlt: $n');
      }
    });

    test('flame_audio_out lädt über vorladeDateien()', () {
      final quelle = File('lib/audio/flame_audio_out.dart').readAsStringSync();
      expect(quelle, contains('loadAll(vorladeDateien())'));
      // D18: kein `FlameAudio.play` mehr (legte je Ton einen nie freigegebenen
      // Spieler an); alle Effekte laufen über feste Spieler.
      expect(quelle, isNot(contains('FlameAudio.play(')));
    });

    test('pubspec führt assets/audio/ als Ordner', () {
      expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/audio/\n'));
    });

    test('woof/beep/hug sind ersetzt und gelöscht', () {
      for (final n in ['woof', 'beep', 'hug']) {
        expect(File('${dir.path}/$n.wav').existsSync(), isFalse, reason: n);
        expect(Sound.values.map((s) => s.name), isNot(contains(n)));
      }
    });
  });
}
