import 'package:dreamfall/ui/farben.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review R1-08/R1-09: Text auf Holz und Banderole muss 4,5 : 1 erreichen,
/// Aktionen dürfen nicht blau sein (ux-spec 2.1).
void main() {
  test('Creme-Schrift auf Holz erfüllt 4,5 : 1', () {
    final wert = KinderFarben.kontrast(KinderFarben.creme, KinderFarben.holz);
    expect(wert, greaterThanOrEqualTo(4.5), reason: 'HUD-Text auf Holz, Kontrast $wert');
  });

  test('Statuszeile auf Holz erfüllt 4,5 : 1', () {
    final wert = KinderFarben.kontrast(KinderFarben.status, KinderFarben.holz);
    expect(wert, greaterThanOrEqualTo(4.5), reason: 'Statuszeile, Kontrast $wert');
  });

  test('Banderolen-Text erfüllt 4,5 : 1', () {
    final wert = KinderFarben.kontrast(KinderFarben.creme, KinderFarben.banderole);
    expect(wert, greaterThanOrEqualTo(4.5), reason: 'Banderole, Kontrast $wert');
  });

  test('Aktions-Knopf: Schrift auf Gold erfüllt 4,5 : 1', () {
    final wert = KinderFarben.kontrast(KinderFarben.aktionText, KinderFarben.aktion);
    expect(wert, greaterThanOrEqualTo(4.5), reason: 'Knopftext, Kontrast $wert');
  });

  test('Aktionsfarbe ist kein Blau (Farbregel 2.1)', () {
    final a = KinderFarben.aktion;
    expect(a.b, lessThanOrEqualTo(a.r), reason: 'Blau darf kein UI-Akzent sein');
  });
}
