# Dreamfall

Pixel-Rätselspiel für Kinder (4–9 Jahre): Das Kind durchquert eine Traumwelt, gibt seinem Schlechte-Träume-Monsterchen einen Namen, macht es mit Schlauheit kleiner und am Ende zum Freund. Flutter / Flame, Android.

## Dokumentation

Die gesamte Projektdokumentation (Konzept, UX-Spec, Entscheidungen, Development, Review, Bugs, Mockups) liegt **nicht im Repo**, sondern in Fabians Obsidian-Vault:
`2ndBrain/2_PROJEKTE/Coding-Projekte/Dreamfall/` — Einstieg `_Index.md` (Entscheidung D10, 09.11.26).
Das Repo enthält nur Code, Tests, Werkzeuge und CI.

## Entwicklung

```bash
flutter pub get
flutter run          # Gerät/Emulator
flutter test
```

Anforderungen: Flutter SDK (Version siehe `pubspec.yaml`), Android Toolchain.
Integration nur per Pull Request; GitHub Actions (`.github/workflows/ci.yml`) prüft Analyze, Tests, Screenshot-Tests und baut die signierte Release-APK.

## Lizenzen

- Schrift „Press Start 2P“ von CodeMan38, [SIL Open Font License 1.1](assets/fonts/OFL.txt) (`assets/fonts/`).
