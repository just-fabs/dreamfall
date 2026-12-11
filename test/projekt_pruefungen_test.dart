import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Review R1-03: Das Eltern-Menü verspricht „Dreamfall speichert alles nur auf
/// diesem Gerät.“ Damit das stimmt, darf Android die Profildaten nicht ins
/// Cloud-Backup oder in eine Geräte-Übertragung geben.
void main() {
  test('Android-Backup der Profildaten ist abgeschaltet', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'),
        reason: 'Ohne allowBackup="false" landen Kinderprofile im Google-Backup (R1-03)');
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));

    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml');
    expect(rules.existsSync(), isTrue, reason: 'data_extraction_rules.xml fehlt (R1-03)');
    final xml = rules.readAsStringSync();
    final cloud = xml.substring(xml.indexOf('<cloud-backup>'), xml.indexOf('</cloud-backup>'));
    final transfer = xml.substring(xml.indexOf('<device-transfer>'), xml.indexOf('</device-transfer>'));
    expect(cloud, contains('domain="sharedpref"'));
    expect(transfer, contains('domain="sharedpref"'));
  });

  test('Release-Build: lokal laute Warnung, in der CI harter Abbruch '
      '(Quelltext-Prüfung)', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('logger.warn'),
        reason: 'R1-12: stiller Debug-Fallback ist nicht erlaubt');
    expect(gradle, contains('DEBUG-Schlüssel'));
    // R3-05: In der CI (CI=true) darf kein debug-signierter Release-Build
    // entstehen — dort bricht die Konfiguration ab.
    expect(gradle, contains('System.getenv("CI")'),
        reason: 'R3-05: CI erkennen');
    expect(gradle, contains('GradleException'),
        reason: 'R3-05: Abbruch statt Warnung in der CI');
  });

  test('Signaturprüfung sagt ehrlich, was geprüft wurde (Quelltext-Prüfung)', () {
    // R3-06: Der lokale Parser liest nur Struktur und Zertifikat; die
    // kryptografische Prüfung macht ausschließlich apksigner. Beide Zweige
    // müssen unterschiedliche Meldungen ausgeben.
    final skript = File('tool/pruefe_signatur.py').readAsStringSync();
    expect(skript, contains('kryptografisch geprüft (apksigner)'));
    expect(skript, contains('OK (nur Struktur)'));
    expect(skript, contains('NICHT geprüft'));
    expect(
      skript,
      isNot(contains(
          "print('OK: Signatur gültig, kein Debug-Zertifikat, Fingerprint "
          "entspricht dem Release-Schlüssel.')")),
      reason: 'R3-06: pauschales „Signatur gültig“ im lokalen Zweig',
    );
  });

  test('CI prüft die Release-Signatur und schließt Screenshot-Tests nicht doppelt ein', () {
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(ci, contains('--exclude-tags screenshot'), reason: 'R1-17: doppelter Lauf');
    expect(ci, contains('Signatur prüfen'), reason: 'R1-12: CI muss die Signatur belegen');
    expect(ci, contains('apksigner'), reason: 'Runde 2: echte Zertifikatsprüfung');
    expect(ci, contains('tool/pruefe_signatur.py'));
    expect(ci,
        contains('9C:E6:12:09:C9:B6:80:DD:3A:BD:83:1B:36:33:96:E3:15:0B:49:63:27:12:0C:B9:D0:4E:E5:18:49:5D:3D:64'),
        reason: 'erwarteter Release-Fingerprint muss in der CI stehen');
    expect(ci, isNot(contains("b'CN=Android Debug' in data")),
        reason: 'wirkungslose Byte-Suche darf nicht zurückkehren');
    final skript = File('tool/pruefe_signatur.py').readAsStringSync();
    expect(skript, contains('android debug'));
    expect(skript, contains('sys.exit(1)'));
  });
}
