#!/usr/bin/env python3
"""Erzeugt lib/minigames/descriptions.dart aus tool/voice_lines.tsv.

Einzige Wahrheit für die Minigame-Erklärtexte ist die UX-Spec (6.4) — dort
liegen sie als Sprechtexte. Damit Text auf dem Pergament und Sprachausgabe
nie auseinanderlaufen (Review R1-05/R1-18), wird die Dart-Datei generiert.

Aufruf: python3 tool/make_descriptions.py
"""
from __future__ import annotations

import csv
import pathlib
import sys

WURZEL = pathlib.Path(__file__).resolve().parent.parent
TSV = WURZEL / "tool" / "voice_lines.tsv"
ZIEL = WURZEL / "lib" / "minigames" / "descriptions.dart"

# Dart-Enum-Wert -> ID-Präfix in der TSV
TYPEN = {
    "rechnen": "rechnen",
    "lichterAus": "lichterAus",
    "wasKommt": "wasKommt",
    "spieluhr": "spieluhr",
    "wortraten": "wortraten",
    "codeKnacker": "codeKnacker",
    "sudoku": "sudoku",
    "logik": "logik",
    "schiebepuzzle": "schiebepuzzle",
    "rohre": "rohre",
    "waage": "waage",
    "memory": "memory",
    "schatten": "schatten",
    "spiegel": "spiegel",
    "sternbild": "sternbild",
    "wasPasstNicht": "wasPasstNicht",
}

MAX_ZEICHEN = 20
MAX_ZEILEN = 4


def lade_texte() -> dict[str, str]:
    with TSV.open(encoding="utf-8") as f:
        return {row["id"]: row["text"] for row in csv.DictReader(f, delimiter="\t")}


def dart_text(roh: str) -> str:
    """TSV-Text (` / ` trennt Zeilen) in Dart-String mit \\n umwandeln."""
    zeilen = [z.strip() for z in roh.split(" / ")]
    return "\\n".join(zeilen)


def pruefe(mg: str, stufe: str, roh: str) -> None:
    zeilen = [z.strip() for z in roh.split(" / ")]
    if len(zeilen) > MAX_ZEILEN:
        sys.exit(f"{mg}/{stufe}: {len(zeilen)} Zeilen (max {MAX_ZEILEN})")
    for z in zeilen:
        if len(z) > MAX_ZEICHEN:
            sys.exit(f"{mg}/{stufe}: Zeile zu lang ({len(z)}): {z!r}")


def main() -> None:
    texte = lade_texte()
    koerper: list[str] = []
    for dart_typ, praefix in TYPEN.items():
        zweige: list[str] = []
        for stufe in (0, 1, 2):
            key = f"mg_{praefix}_s{stufe}"
            roh = texte.get(key)
            if roh is None:
                sys.exit(f"Fehlender Text in der TSV: {key}")
            pruefe(dart_typ, str(stufe), roh)
            zweige.append(f"      {stufe} => '{dart_text(roh)}',")
        koerper.append(
            f"  MinigameType.{dart_typ} => switch (stufe) {{\n"
            + "\n".join(zweige)
            + "\n      _ => '" + dart_text(texte[f'mg_{praefix}_s2']) + "',\n    },"
        )

    inhalt = f"""// GENERIERT von tool/make_descriptions.py — nicht von Hand ändern.
// Quelle: tool/voice_lines.tsv (aus docs/ux-spec.md 6.4), Review R1-05.
import 'package:dreamfall/minigames/puzzle.dart';

/// Erklärung vor jedem Minigame: höchstens {MAX_ZEILEN} Zeilen à {MAX_ZEICHEN} Zeichen
/// (Zeilenbudget für „Press Start 2P“, ux-spec 2.4).
String minigameIntro(MinigameType type, int stufe) => switch (type) {{
{chr(10).join(koerper)}
}};
"""
    ZIEL.write_text(inhalt, encoding="utf-8")
    print(f"{ZIEL.relative_to(WURZEL)} geschrieben ({len(TYPEN)} Minigames × 3 Erklärstufen)")


if __name__ == "__main__":
    main()
