#!/usr/bin/env python3
"""Objektive Prüfung der Dreamfall-Audiodateien (nur Standardbibliothek).

Aufruf:  python3 tool/analyze_audio.py        (Exit-Code 1 bei Verstößen)

Musik:  Dauer, BPM (aus dem Generator), Taktanzahl (ganzzahlig?), Peak,
        RMS (alle ±2 dB), DC-Offset, Loop-Naht (Sprung letztes→erstes Sample,
        RMS letzte vs. erste 50 ms), Klick-Detektor, Tempo-Schätzung aus dem
        Audio (Onset-Autokorrelation) als Gegenprobe zur BPM-Angabe.
Effekte: Peak, Dauer, Anfangs-/Endsample, Klick-Detektor.
"""

import glob
import math
import os
import struct
import sys
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sounds as ms  # noqa: E402
import make_figuren_sounds as mf  # noqa: E402  (nur Namensliste, Stdlib)

AUDIO = ms.OUT
MUSIC_CLICK_MAX = 0.30    # max. Sample-zu-Sample-Sprung (Vollaussteuerung = 2)
FX_CLICK_MAX = 0.50
FX_EDGE_MAX = 0.01        # erstes/letztes Sample ~ 0
FX_PEAK_MAX = 0.89


def load(path):
    with wave.open(path) as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2
        rate = w.getframerate()
        n = w.getnframes()
        data = struct.unpack('<%dh' % n, w.readframes(n))
    return rate, [v / 32768.0 for v in data]


def db(v):
    return 20 * math.log10(max(v, 1e-9))


def rms(x):
    return math.sqrt(sum(v * v for v in x) / max(1, len(x)))


def max_step(x):
    return max(abs(x[i] - x[i - 1]) for i in range(1, len(x)))


def estimate_beat(x, rate, expect_beat_s):
    """Onset-Hüllkurve (10-ms-RMS, positiver Anstieg) → Autokorrelation.
    Gibt die stärkste Periode im Bereich 0.15–2 s zurück."""
    hop = int(0.01 * rate)
    env = [rms(x[i:i + hop]) for i in range(0, len(x) - hop, hop)]
    flux = [max(0.0, env[i] - env[i - 1]) for i in range(1, len(env))]
    m = sum(flux) / len(flux)
    flux = [v - m for v in flux]
    n = len(flux)
    best, best_lag = -1e9, 0
    for lag in range(15, 200):
        s = sum(flux[i] * flux[i + lag] for i in range(n - lag)) / (n - lag)
        if s > best:
            best, best_lag = s, lag
    return best_lag * 0.01


def main():
    ok = True
    print('=== MUSIK ===')
    rows = []
    for name, p in ms.PIECES.items():
        path = os.path.join(AUDIO, f'music_{name}.wav')
        rate, x = load(path)
        n = len(x)
        dur = n / rate
        spb = rate * 60.0 / p['bpm'] / 4
        bar_s = p['steps_bar'] * spb
        bars = n / bar_s
        peak = max(abs(v) for v in x)
        r = rms(x)
        dc = sum(x) / n
        k = int(0.05 * rate)
        r_first, r_last = rms(x[:k]), rms(x[-k:])
        seam_ratio = db(r_last) - db(r_first)
        seam_jump = abs(x[0] - x[-1])
        typical = sum(abs(x[i] - x[i - 1]) for i in range(1, n)) / (n - 1)
        click = max_step(x)
        beat_est = estimate_beat(x, rate, 60.0 / p['bpm'])
        beat_nom = 60.0 / p['bpm']
        ratio = beat_est / beat_nom
        checks = {
            'Taktanzahl ganzzahlig': abs(bars - round(bars)) * bar_s * rate < 1.5,
            'Peak <= -1 dBFS': db(peak) <= -1.0,
            'DC ~ 0 (<0.001)': abs(dc) < 0.001,
            'Naht: RMS-Unterschied <= 6 dB': abs(seam_ratio) <= 6.0,
            'Naht: Sprung <= 3x typ. Schritt': seam_jump <= 3 * max(typical, 1e-4) + 0.005,
            f'Klick: max Schritt <= {MUSIC_CLICK_MAX}': click <= MUSIC_CLICK_MAX,
            'Rate 22050 Hz': rate == 22050,
        }
        rows.append((name, r))
        print(f'\n{name} ({p["key"]}, {p["meter"]}, {p["form"]})')
        print(f'  Dauer           {dur:8.3f} s  ({n} Samples)')
        print(f'  BPM             {p["bpm"]}  (Viertel);  Takt = {bar_s / rate:.4f} s')
        print(f'  Takte           {bars:8.3f}  → {round(bars)}')
        print(f'  Peak            {db(peak):8.2f} dBFS')
        print(f'  RMS             {db(r):8.2f} dBFS')
        print(f'  DC-Offset       {dc:+.6f}')
        print(f'  Naht            Sprung letztes→erstes Sample {seam_jump:.5f} '
              f'(typ. Schritt {typical:.5f}); RMS letzte/erste 50 ms '
              f'{db(r_last):.1f}/{db(r_first):.1f} dBFS → Δ {seam_ratio:+.1f} dB')
        print(f'  Klick-Detektor  max |s[i]-s[i-1]| = {click:.4f}')
        print(f'  Tempo (Audio)   stärkste Onset-Periode {beat_est:.2f} s = '
              f'{ratio:.2f} × Viertel ({60.0 / beat_est:.1f}/min)')
        for label, good in checks.items():
            if not good:
                ok = False
                print(f'  !! VERSTOSS: {label}')
    levels = [db(r) for _, r in rows]
    spread = max(levels) - min(levels)
    print(f'\nRMS-Spanne aller Stücke: {spread:.2f} dB '
          f'({"OK" if spread <= 4.0 else "VERSTOSS"}; ±2 dB um die Mitte = 4 dB Spanne)')
    if spread > 4.0:
        ok = False

    print('\n=== EFFEKTE ===')
    print(f'{"Name":10s} {"Dauer s":>8s} {"Peak dBFS":>10s} {"RMS aktiv dB":>13s} '
          f'{"Start":>8s} {"Ende":>8s} {"max Schritt":>12s}')
    names = sorted(os.path.basename(f)[:-4] for f in glob.glob(
        os.path.join(AUDIO, '*.wav')) if 'music_' not in f)
    expected = sorted(list(ms.effects().keys()) + mf.NAMES)
    if names != expected:
        ok = False
        print('!! Effektliste weicht ab:', set(names) ^ set(expected))
    for name in names:
        rate, x = load(os.path.join(AUDIO, name + '.wav'))
        peak = max(abs(v) for v in x)
        act = [v for v in x if abs(v) > 0.05 * peak] or x
        click = max_step(x)
        bad = []
        if peak > FX_PEAK_MAX:
            bad.append('Peak')
        if click > FX_CLICK_MAX:
            bad.append('Klick')
        if abs(x[0]) > FX_EDGE_MAX or abs(x[-1]) > FX_EDGE_MAX:
            bad.append('Rand')
        print(f'{name:10s} {len(x) / rate:8.3f} {db(peak):10.2f} {db(rms(act)):13.2f} '
              f'{x[0]:+8.4f} {x[-1]:+8.4f} {click:12.4f}'
              + (f'   !! {",".join(bad)}' if bad else ''))
        if bad:
            ok = False
    print(f'\nEffekte: {len(names)} Dateien')
    total = sum(os.path.getsize(f) for f in glob.glob(os.path.join(AUDIO, '*.wav')))
    print(f'Gesamtgröße assets/audio: {total} Bytes ({total / 1e6:.2f} MB) '
          f'{"OK" if total <= 10e6 else "VERSTOSS (> 10 MB)"}')
    if total > 10e6:
        ok = False
    print('\nGESAMT:', 'ALLE PRÜFUNGEN BESTANDEN' if ok else 'VERSTÖSSE – siehe oben')
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
