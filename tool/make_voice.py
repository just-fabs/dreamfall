#!/usr/bin/env python3
"""Erzeugt alle vorproduzierten Dreamfall-Sprachclips (Entscheidung D7).

Stimme de-AT-IngridNeural (edge-tts, braucht einmalig Internet), MP3 nach
assets/voice/<id>.mp3, Texte aus tool/voice_lines.tsv.

TSV-Spalten: id, text (Anzeigetext, "/" = Zeilenumbruch), sprechtext
(optional, wenn gesprochen anders als angezeigt), teilt_datei (optional:
ID, deren Datei mitgenutzt wird; dann wird keine eigene MP3 erzeugt).

Pipeline je Clip: edge-tts -> Mono/24 kHz -> Stille am Anfang entfernt
(0 ms), am Ende 80 ms Rest -> leichte Kompression -> Pegel auf -16 LUFS (loudnorm-Messung + exakter Gain,
Limiter -4 dBFS) -> MP3 48 kbit/s -> True-Peak der MP3 nachmessen, ueber -1,5 dBFS
Pegel senken und neu kodieren.  Unveraenderte Clips (Hash aus Text, Stimme,
Rate, Pipeline-Version) werden uebersprungen. Die Hashes stehen in
tool/voice_manifest.json: Die Datei beschreibt die Clips auf diesem Rechner und
liegt wie sie nicht im Repo. Fehlt sie, wird alles neu erzeugt.

Aufruf:
  python3 tool/make_voice.py            alle fehlenden/geaenderten Clips
  python3 tool/make_voice.py --force    alles neu
  python3 tool/make_voice.py --dart-only  nur lib/audio/voice_lines.dart
Das Python-Modul edge_tts muss importierbar sein (venv des Pi), ffmpeg im PATH.
"""

import argparse
import asyncio
import csv
import hashlib
import json
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TSV = ROOT / "tool" / "voice_lines.tsv"
MANIFEST = ROOT / "tool" / "voice_manifest.json"
OUT_DIR = ROOT / "assets" / "voice"
DART = ROOT / "lib" / "audio" / "voice_lines.dart"

VOICE = "de-AT-IngridNeural"
RATE = "-10%"
PIPELINE = "v5-24k-mono-48k-lufs16-gain-limiter-tpfit"
TARGET_LUFS = -16.0
TARGET_TP = -1.5
LIMIT = 0.63  # -4 dBFS Sample-Peak vor dem MP3-Kodieren
# Der MP3-Encoder (je nach ffmpeg-Build) ueberschwingt unterschiedlich weit; darum wird
# der True-Peak der fertigen MP3 nachgemessen und der Pegel bei Bedarf gesenkt.
MAX_TP = -1.5  # dBFS, strenger als die Pruefgrenze -1 dB in check_voice.py
TP_MARGIN = 0.1  # dB Zuschlag je Nachregel-Schritt
TP_TRIES = 6  # Kodierversuche je Clip inkl. des ersten


def read_lines():
    with open(TSV, encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    ids = [r["id"] for r in rows]
    if len(ids) != len(set(ids)):
        sys.exit("Doppelte IDs in voice_lines.tsv")
    return rows


def spoken(row):
    return (row["sprechtext"] or row["text"].replace(" / ", " ")).strip()


def clip_hash(text, rate):
    return hashlib.sha256(f"{text}|{VOICE}|{rate}|{PIPELINE}".encode()).hexdigest()


def run_ffmpeg(args):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-y", *args],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("ffmpeg: " + r.stderr[-600:])
    return r.stderr


def synth(text, rate, dest):
    import edge_tts

    last = None
    for attempt in range(1, 4):
        try:
            asyncio.run(edge_tts.Communicate(text, VOICE, rate=rate).save(str(dest)))
            if dest.exists() and dest.stat().st_size > 0:
                return
            raise RuntimeError("leere Ausgabe")
        except Exception as e:  # Netzwerk/Dienst: wiederholen
            last = e
            print(f"    Versuch {attempt}/3 fehlgeschlagen: {e}", file=sys.stderr)
            time.sleep(3 * attempt)
    raise RuntimeError(f"edge-tts endgueltig fehlgeschlagen: {last}")


# Anfang komplett abschneiden, Ende: areverse-Trick, dann 80 ms Rest anhaengen.
TRIM = ("silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.02,"
        "areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.02,"
        "areverse,apad=pad_dur=0.08")


# Leichte Kompression: Sprachspitzen (Plosive) begrenzen sonst die erreichbare
# Lautheit kurzer Clips.
COMP = "acompressor=threshold=0.1:ratio=4:attack=5:release=100:makeup=1"


def process(raw, dest):
    with tempfile.TemporaryDirectory() as td:
        wav = Path(td) / "t.wav"
        run_ffmpeg(["-i", str(raw), "-ac", "1", "-ar", "24000", "-af", TRIM + "," + COMP,
                    str(wav)])
        # Messung mit loudnorm (Durchgang 1), Pegel per exaktem Gain angleichen;
        # loudnorm selbst unterschreitet das Ziel bei kurzen Clips (TP-Grenze).
        err = run_ffmpeg(["-i", str(wav), "-af",
                          f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TP}:LRA=7:print_format=json",
                          "-f", "null", "-"])
        m = json.loads(re.search(r"\{[^{}]*\"input_i\"[^{}]*\}", err, re.S).group(0))
        gain = TARGET_LUFS - float(m["input_i"])
        return encode_fitted(wav, gain, dest)


def encode(wav, gain, dest, limit=LIMIT):
    second = (f"volume={gain:.2f}dB,"
              f"alimiter=limit={limit}:attack=5:release=60:level=disabled,"
              "aresample=24000")
    run_ffmpeg(["-i", str(wav), "-af", second, "-ac", "1", "-ar", "24000",
                "-c:a", "libmp3lame", "-b:a", "48k", str(dest)])


def measure_true_peak(path):
    """True-Peak der fertigen Datei in dBFS (wie tool/check_voice.py)."""
    err = run_ffmpeg(["-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"])
    summ = err[err.rfind("Summary:"):]
    return float(re.search(r"Peak:\s+(-?[\d.]+) dBFS", summ).group(1))


def encode_fitted(wav, gain, dest, limit=LIMIT, max_tp=MAX_TP, tries=TP_TRIES):
    """Kodiert; liegt der True-Peak der MP3 ueber max_tp, Pegel senken und neu kodieren.

    Gibt (true_peak, gesenkt_um_dB) zurueck. Haelt ein Clip die Grenze schon, bleibt
    es bei einem Durchgang (gesenkt_um_dB = 0)."""
    lowered = 0.0
    for attempt in range(1, tries + 1):
        encode(wav, gain - lowered, dest, limit)
        tp = measure_true_peak(dest)
        if tp <= max_tp:
            return tp, lowered
        lowered += tp - max_tp + TP_MARGIN
        if attempt < tries:
            print(f"    True-Peak {tp:.1f} dBFS > {max_tp} dBFS, Pegel um "
                  f"{lowered:.1f} dB gesenkt, neu (Versuch {attempt + 1}/{tries})")
    dest.unlink(missing_ok=True)
    raise RuntimeError(f"True-Peak bleibt ueber {max_tp} dBFS nach {tries} Versuchen "
                       f"(zuletzt {tp:.1f} dBFS)")


def camel(id_):
    parts = id_.split("_")
    return parts[0] + "".join(p[:1].upper() + p[1:] for p in parts[1:])


def dart_str(s):
    s = s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
    return "'" + s.replace(" / ", "\\n") + "'"


# Kommentar vor der Konstante einer ID in voice_lines.dart.
DART_KOMMENTAR = {
    "ende_titel": [
        "// ENTFALLEN (UX-Spec 8.9.3, `ende_*`/`elabel_*`): Die guten Enden gibt es",
        "// nicht mehr. IDs, Texte und Clips bleiben stabil, werden aber nirgends",
        "// mehr gespielt (test/items_ui_test.dart prüft das).",
    ],
}


def write_dart(rows):
    names = {r["id"]: camel(r["id"]) for r in rows}
    if len(set(names.values())) != len(names):
        sys.exit("Dart-Namenskollision")
    o = ["// Generiert von tool/make_voice.py, nicht von Hand ändern.",
         "// Quelle: tool/voice_lines.tsv (ux-spec 6.4 / 6.5, Entscheidung D7).",
         "// Platzhalter im Anzeigetext: {K} Kindername, {N} Name des Monsterchens, {B} Begleiter",
         "// (werden nicht gesprochen bzw. als Baustein, siehe ux-spec 6.1).",
         "",
         "/// IDs aller Sprechtexte. Die Datei liegt unter `assets/voice/<id>.mp3`,",
         "/// außer bei den IDs in [voiceFileAlias].",
         "abstract final class VoiceLine {"]
    for r in rows:
        o += [f"  {zeile}" for zeile in DART_KOMMENTAR.get(r["id"], [])]
        o.append(f"  static const {names[r['id']]} = '{r['id']}';")
    o += ["}", "",
          "/// Anzeigetext je ID (`\\n` = Zeilenumbruch), dieselbe Quelle wie der Ton.",
          "const Map<String, String> voiceLineText = {"]
    o += [f"  '{r['id']}': {dart_str(r['text'])}," for r in rows]
    o += ["};", "",
          "/// IDs, die die Audiodatei einer anderen ID mitnutzen.",
          "const Map<String, String> voiceFileAlias = {"]
    o += [f"  '{r['id']}': '{r['teilt_datei']}'," for r in rows if r["teilt_datei"]]
    o += ["};", ""]
    DART.parent.mkdir(parents=True, exist_ok=True)
    DART.write_text("\n".join(o), encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--dart-only", action="store_true")
    ap.add_argument("--rate", default=RATE)
    a = ap.parse_args()
    rows = read_lines()
    write_dart(rows)
    print(f"Dart: {DART.relative_to(ROOT)} ({len(rows)} IDs)")
    if a.dart_only:
        return
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    made = skipped = 0
    adjusted = []
    files = [r for r in rows if not r["teilt_datei"]]
    for i, r in enumerate(files, 1):
        id_, text = r["id"], spoken(r)
        h = clip_hash(text, a.rate)
        dest = OUT_DIR / f"{id_}.mp3"
        if not a.force and dest.exists() and manifest.get(id_) == h:
            skipped += 1
            continue
        print(f"[{i}/{len(files)}] {id_}: {text}")
        with tempfile.TemporaryDirectory() as td:
            raw = Path(td) / "raw.mp3"
            synth(text, a.rate, raw)
            tp, lowered = process(raw, dest)
            if lowered:
                adjusted.append((id_, lowered, tp))
        manifest[id_] = h
        MANIFEST.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")
        made += 1
    # verwaiste Clips (ID aus TSV entfernt) melden
    known = {r["id"] for r in files}
    for f in OUT_DIR.glob("*.mp3"):
        if f.stem not in known:
            print(f"Hinweis: verwaiste Datei {f.name}", file=sys.stderr)
    for id_, lowered, tp in adjusted:
        print(f"Nachgeregelt: {id_}: -{lowered:.1f} dB, True-Peak jetzt {tp:.1f} dBFS")
    print(f"Nachgeregelte Clips: {len(adjusted)}")
    print(f"Fertig: {made} erzeugt, {skipped} unverändert.")


if __name__ == "__main__":
    main()
