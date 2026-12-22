# Lizenzen und Quellen der Audiodateien

Stand: Figuren-Sounds (ux-spec 8.6, Entscheidung D11). Nur CC0 bzw. selbst erzeugt.

## Fremdquelle

| Dateien | Quelle | Autor | Lizenz |
|---|---|---|---|
| `hund_1.wav`, `hund_2.wav`, `hund_3.wav` (Schnuffi) | https://opengameart.org/content/dog-barking-mono (Datei `dog_barking_mono.wav`, 2011-03-27) | Brandon Morris (hochgeladen von HaelDB) | Die Quellseite nennt **OGA-BY 3.0 und CC0** (Doppellizenz). **Gewählt: CC0** (https://creativecommons.org/publicdomain/zero/1.0/), keine Namensnennung nötig. Lizenzangabe am 2026-11-09 auf der Quellseite gelesen. |

Bearbeitung: Bellen ausgeschnitten (`hund_1` ein Bellen, `hund_2` zwei Bellen),
Fades, Band 150 Hz–7 kHz, Pegel; `hund_3` = `hund_2` mit Tonhöhe ×1,08. Auf
22,05 kHz mono. Original liegt unverändert unter
`tool/quellen/dog_barking_mono.wav` (SHA-256
`bbd0f908b3514dd3bd7d2bc04dcf64f8d360a161e7f43cac5d6761e7add79451`).
Reproduzierbar mit `tool/make_figuren_sounds.py`.

## Selbst erzeugt (keine fremde Lizenz)

Alle übrigen Dateien (`robi_1–3`, `baer_1–3`, `grummel_*`, alle früheren
Effekte und Musikstücke) entstehen synthetisch durch `tool/make_sounds.py` bzw.
`tool/make_figuren_sounds.py` aus Oszillatoren, Formantfiltern und Rauschen.
Keine Samples.

`laterne.wav` (Laterne anzünden): `tool/make_sounds.py`, aus Rauschen, Sinus und
Spieluhr-Ton.

`maeh.wav` (Schäfchen wacht auf): `tool/make_sounds.py`, aus einem gefilterten
Pulston.
