import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Barrierefreiheit (ux-spec 2.5/2.7): Mindest-Trefferfläche und
/// „Animationen entfernen“.
void main() {
  tearDown(() => animationenAusOverride = null);

  test('mindestTreffer liefert 48 dp in Bühnen-Pixeln', () {
    // 18 Bühnen-Pixel bei dpr 3 (Referenzgerät), 24 bei dpr 2 (kleines Handy).
    expect(mindestTreffer(3), 16);
    expect(mindestTreffer(2.67), 18);
    expect(mindestTreffer(2), 24);
    expect(mindestTreffer(1.5), 32);
  });

  Future<void> oeffneMutBuch(WidgetTester tester) async {
    setView(tester);
    await tester.pumpWidget(
      DreamfallApp(
        seed: 3,
        repository: repoMit([
          testProfil(
            name: 'Mira',
            naechstesLevel: 3,
            geschafft: [true, true, ...List.filled(14, false)],
            sterne: [4, 3, ...List.filled(14, 0)],
          ),
        ]),
      ),
    );
    await frames(tester, 20);
    await tapText(tester, 'Mira');
    await tapKey(tester, 'mutbuch', nach: 20);
  }

  testWidgets('„Animationen entfernen“: Himmel und Plättchen-Puls ruhen', (
    tester,
  ) async {
    animationenAusOverride = true;
    expect(animationenAus, isTrue);

    await oeffneMutBuch(tester);
    // Kein laufender Ticker mehr: der Test-Renderer hat nichts zu pumpen.
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.text('Mut-Buch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gegenprobe: mit Animationen läuft der Himmel weiter', (
    tester,
  ) async {
    expect(animationenAus, isFalse);
    await oeffneMutBuch(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.binding.transientCallbackCount,
      greaterThan(0),
      reason: 'Wolken, Funkeln und Puls laufen ohne Einschränkung',
    );
  });
}
