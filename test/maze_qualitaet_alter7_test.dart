import 'helpers/maze_lagen.dart';

// N8, N7 für Alter 7, fester Fall, N7 mit weiteren Seeds (Level 13, 14).
// Gleiche Messlatte wie `maze_qualitaet_test.dart`, auf Dateien verteilt, damit
// sie parallel läuft (Laufzeit, RG-08).

void main() {
  lagenTests(['Alter 7']);
  festerFallTests(7);
  n7WeitereSeedsTests([13, 14]);
}
