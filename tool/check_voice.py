#!/usr/bin/env python3
"""Prüft assets/voice objektiv (ffprobe/ffmpeg): Anzahl, Dauer, Lautheit, Clipping, Größe."""

import csv
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "voice"
TARGET = -16.0
TOL = 1.5


def sh(*a):
    return subprocess.run(a, capture_output=True, text=True)


rows = list(csv.DictReader(open(ROOT / "tool/voice_lines.tsv", encoding="utf-8"),
                           delimiter="\t", quoting=csv.QUOTE_NONE))
expected = {r["id"] for r in rows if not r["teilt_datei"]}
files = {p.stem: p for p in OUT.glob("*.mp3")}
fail = []
print(f"TSV-Zeilen: {len(rows)} (davon {len(rows) - len(expected)} Alias), "
      f"erwartete Dateien: {len(expected)}, vorhanden: {len(files)}")
if set(files) != expected:
    fail.append(f"Dateien != IDs: fehlt {sorted(expected - set(files))} extra {sorted(set(files) - expected)}")

durs, lufs, peaks, leads, trails = {}, {}, {}, {}, {}
for id_, p in sorted(files.items()):
    d = float(sh("ffprobe", "-v", "error", "-show_entries", "format=duration",
                 "-of", "csv=p=0", str(p)).stdout)
    st = sh("ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
            "stream=channels,sample_rate", "-of", "csv=p=0", str(p)).stdout.strip()
    if st != "24000,1":
        fail.append(f"{id_}: Format {st}")
    e = sh("ffmpeg", "-nostats", "-i", str(p), "-af", "ebur128=peak=true", "-f", "null", "-").stderr
    summ = e[e.rfind("Summary:"):]
    i = float(re.search(r"I:\s+(-?[\d.]+) LUFS", summ).group(1))
    tp = float(re.search(r"Peak:\s+(-?[\d.]+) dBFS", summ).group(1))
    durs[id_], lufs[id_], peaks[id_] = d, i, tp
    sd = sh("ffmpeg", "-nostats", "-i", str(p), "-af", "silencedetect=noise=-40dB:d=0.005",
            "-f", "null", "-").stderr
    starts = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", sd)]
    ends = [float(x) for x in re.findall(r"silence_end: (-?[\d.]+)", sd)]
    lead = ends[0] if starts and starts[0] <= 0.001 and ends else 0.0
    rd = sh("ffmpeg", "-nostats", "-i", str(p), "-af",
            "areverse,silencedetect=noise=-40dB:d=0.001", "-f", "null", "-").stderr
    rs = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", rd)]
    re_ = [float(x) for x in re.findall(r"silence_end: (-?[\d.]+)", rd)]
    trail = re_[0] if rs and rs[0] <= 0.001 and re_ else 0.0
    leads[id_], trails[id_] = lead, trail
    if lead > 0.05:
        fail.append(f"{id_}: Stille am Anfang {lead*1000:.0f} ms")
    if trail > 0.15:
        fail.append(f"{id_}: Stille am Ende {trail*1000:.0f} ms")
    if not 0 < d < 15:
        fail.append(f"{id_}: Dauer {d:.2f}")
    if abs(i - TARGET) > TOL:
        fail.append(f"{id_}: Lautheit {i} LUFS")
    if tp > -1.0:
        fail.append(f"{id_}: Clipping/True-Peak > -1 dB (Peak {tp} dBFS)")

lo = min(durs, key=durs.get); hi = max(durs, key=durs.get)
print(f"Dauer: min {durs[lo]:.2f}s ({lo}), max {durs[hi]:.2f}s ({hi}), Summe {sum(durs.values()):.0f}s")
ll = min(lufs, key=lufs.get); lh = max(lufs, key=lufs.get)
print(f"Lautheit: min {lufs[ll]} LUFS ({ll}), max {lufs[lh]} LUFS ({lh}), Spanne {lufs[lh]-lufs[ll]:.1f} LU")
ph = max(peaks, key=peaks.get)
print(f"Höchster True-Peak: {peaks[ph]} dBFS ({ph})")
print(f"Stille Anfang: max {max(leads.values())*1000:.0f} ms, Ende: max {max(trails.values())*1000:.0f} ms (Grenzen 50/150 ms, Schwelle -40 dB)")
size = sum(p.stat().st_size for p in files.values())
print(f"Gesamtgröße assets/voice: {size/1e6:.2f} MB ({size} Bytes)")
for f in fail:
    print("FEHLER:", f)
print("ERGEBNIS:", "FEHLER" if fail else "OK")
sys.exit(1 if fail else 0)
