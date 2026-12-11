import 'package:dreamfall/core/setup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerSetup.cleanName', () {
    test('kürzt auf 10 Zeichen (Lesbarkeits-Regel)', () {
      expect(PlayerSetup.cleanName('Maximiliane-Sophie'), 'Maximilian');
      expect(PlayerSetup.cleanName('Maximiliane').length, 10);
    });

    test('erster Buchstabe groß, Umlaute bleiben', () {
      expect(PlayerSetup.cleanName('jörg'), 'Jörg');
      expect(PlayerSetup.cleanName('ömer'), 'Ömer');
    });

    test('entfernt Ziffern und Sonderzeichen', () {
      expect(PlayerSetup.cleanName('Finn123!'), 'Finn');
      expect(PlayerSetup.cleanName('  Lea   Marie'), 'Lea Marie');
    });
  });

  test('Chips passen alle in 10 Zeichen', () {
    for (final c in PlayerSetup.albtraumChips) {
      expect(PlayerSetup.isValidName(c), isTrue, reason: c);
    }
  });

  group('Ablauf', () {
    test('Reihenfolge Figur → Begleiter → Intro → Albtraum (F2)', () {
      expect(SetupStep.figur.next, SetupStep.begleiter);
      expect(SetupStep.begleiter.next, SetupStep.intro);
      expect(SetupStep.intro.next, SetupStep.albtraum);
      expect(SetupStep.albtraum.next, isNull);
      expect(SetupStep.figur.previous, isNull);
    });

    test('ohne Namen geht es nicht weiter, Albtraum-Feld startet leer', () {
      const s = PlayerSetup();
      expect(s.albtraumName, isEmpty);
      expect(canContinue(SetupStep.figur, s), isFalse);
      expect(canContinue(SetupStep.figur, s.copyWith(name: 'Mira')), isTrue);
      expect(canContinue(SetupStep.albtraum, s), isFalse);
      expect(
        canContinue(SetupStep.albtraum, s.copyWith(albtraumName: 'Wusel')),
        isTrue,
      );
    });

    test('nur Leerzeichen zählt nicht als Name', () {
      expect(PlayerSetup.isValidName('   '), isFalse);
    });
  });
}
