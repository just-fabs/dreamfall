import 'helpers/maze_lagen.dart';

// N8, N7 für Alter 9, fester Fall, N7 mit weiteren Seeds (Level 15, 16).
// Gleiche Messlatte wie `maze_qualitaet_test.dart`, auf Dateien verteilt, damit
// sie parallel läuft (Laufzeit, RG-08).

void main() {
  lagenTests(['Alter 9']);
  festerFallTests(9);
  n7WeitereSeedsTests([15, 16]);
}
