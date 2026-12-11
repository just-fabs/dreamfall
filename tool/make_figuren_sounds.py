#!/usr/bin/env python3
"""Erzeugt die Figuren-Sounds (ux-spec 8.6): Begleiter + Grummel.

  Schnuffi  hund_1..3   aus CC0-Aufnahme tool/quellen/dog_barking_mono.wav
                        (Brandon Morris / HaelDB, OpenGameArt, CC0): nur
                        Schnitt, Fades, Pegel; hund_3 Tonhöhe x1,08
                        (Band 150 Hz-7 kHz)
  Robi      robi_1..3   synthetisch (Rechteck, 8-Bit-Piepser)
  Bäri      baer_1..3   synthetisch: gemurmeltes „Mmmh-hmm“ (Formantsynthese)
  Grummel   grummel_*   synthetisch (10 Dateien; `kichern` = bestehendes giggle.wav)

Aufruf:
  env -u PYTHONPATH uv run --no-project --with numpy --with scipy python tool/make_figuren_sounds.py
  ... --check     nur prüfen (Dauer, Pegel, Frequenzbänder) der vorhandenen Dateien

Pegel (ux-spec 8.6): Spitze <= -3 dBFS; RMS relativ zu den Effekten
(rms_target 0.14): Begleiter -3 dB, Grummel -6 dB, Schnarchen -9 dB.
Band 200 Hz-4 kHz, nichts unter 120 Hz, nichts über 6 kHz (Hund und Bär
sind Aufnahme bzw. Formantsynthese: Band 150 Hz-7 kHz, Hund >7 kHz geprüft).
Deterministisch (feste Seeds). Format: 16 Bit, 22,05 kHz, mono.
"""

import math
import os
import sys
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sounds as ms  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
DOG_SRC = os.path.join(HERE, 'quellen', 'dog_barking_mono.wav')
RATE = ms.RATE

BEGLEITER = ['hund_1', 'hund_2', 'hund_3', 'robi_1', 'robi_2', 'robi_3',
             'baer_1', 'baer_2', 'baer_3']
GRUMMEL = ['grummel_gluckser', 'grummel_blorp', 'grummel_hicks',
           'grummel_pfffft', 'grummel_muempfel', 'grummel_schnarchen',
           'grummel_quietsch', 'grummel_seufzer', 'grummel_troet',
           'grummel_jauchzer']
NAMES = BEGLEITER + GRUMMEL

DB_BEGLEITER = 10 ** (-3 / 20)
DB_GRUMMEL = 10 ** (-6 / 20)
DB_SCHNARCHEN = 10 ** (-9 / 20)
PEAK_CAP = 10 ** (-3 / 20)          # -3 dBFS
MAX_DUR = {n: 1.2 for n in NAMES}
MAX_DUR['grummel_schnarchen'] = 1.6


# ------------------------------------------------------------- Filter
def highpass(x, fc):
    return [a - b for a, b in zip(x, ms.lowpass(x, fc))]


def band(x, lo=200, hi=4000):
    """Sicherheitsband: 2x Hochpass (kein Grollen), 2x Tiefpass (kein Zischen)."""
    for _ in range(3):
        x = highpass(x, lo * 1.1)
    for _ in range(4):
        x = ms.lowpass(x, hi * 0.85)
    return x


def fade(x, ms_in=6, ms_out=15):
    n = len(x)
    a, b = int(ms_in / 1000 * RATE), int(ms_out / 1000 * RATE)
    y = list(x)
    for i in range(min(a, n)):
        y[i] *= i / a
    for i in range(min(b, n)):
        y[n - 1 - i] *= i / b
    return y


# ------------------------------------------------------------- Robi
def robi():
    def piep(f, d=0.12, glide=None):
        t = ms.tone(f, d, 'pulse', 0.45, duty=0.5, glide_to=glide,
                    attack=0.006, release=0.04)
        return ms.lowpass(t, 3800)
    g = ms.silence
    return {
        'robi_1': piep(ms.hz('G5'), 0.22),
        'robi_2': ms.seq(piep(ms.hz('G5'), 0.1), g(0.07), piep(ms.hz('G5'), 0.1)),
        'robi_3': ms.seq(piep(600, 0.16, 1500), piep(1500, 0.2, 500)),
    }


# ------------------------------------------------------------- Bäri
def _np():
    import numpy as np
    return np


def _sos(x, fc, kind, n=2):
    from scipy.signal import butter, sosfilt
    return sosfilt(butter(n, fc, kind, fs=RATE, output='sos'), x)


def _formant(x, f, bw):
    """Zweipol-Resonator (Formant), Verstärkung bei f ~ 1."""
    from scipy.signal import lfilter
    np = _np()
    r = np.exp(-np.pi * bw / RATE)
    th = 2 * np.pi * f / RATE
    return lfilter([1 - r], [1, -2 * r * np.cos(th), r * r], x)


def _resample(x, factor):
    """Tonhöhe um `factor` verschieben (schneller/langsamer abspielen)."""
    np = _np()
    n = int(len(x) / factor)
    return np.interp(np.arange(n) * factor, np.arange(len(x)), x)


def _fades(x, a, b):
    np = _np()
    x = x.copy()
    na, nb = int(a * RATE), int(b * RATE)
    x[:na] *= np.linspace(0, 1, na)
    x[-nb:] *= np.linspace(1, 0, nb)
    return x


def _sil(d):
    return _np().zeros(int(d * RATE))


def _curve(n, pts):
    xs, ys = zip(*pts)
    return _np().interp(_np().linspace(0, 1, n), xs, ys)


def _saw(f0, rng, noise):
    np = _np()
    s = 2 * ((np.cumsum(f0) / RATE) % 1.0) - 1
    return _sos(s, 5000, 'lp') + noise * rng.standard_normal(len(s))


def _silbe(rng, dur, f_a, f_b, f_c):
    """Eine „m“-Silbe: Sägezahnquelle, Formanten 300/1000/2200 Hz."""
    np = _np()
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    f0 = _curve(n, [(0, f_a), (0.5, f_b), (1, f_c)])
    f0 = f0 * (1 + 0.01 * np.sin(2 * np.pi * 5 * t))
    s = _saw(f0, rng, 0.04)
    y = (_formant(s, 300, 80) * 0.6 + _formant(s, 1000, 160) * 1.0
         + _formant(s, 2200, 300) * 0.5)
    env = np.minimum(1, t / 0.04) * np.sin(np.pi * np.minimum(1, t / dur)) ** 0.5
    return y * env


def _baer_finish(y, fade_out=0.08):
    y = y + 2.0 * _sos(y, 500, 'hp')      # Obertöne präsenter (Handy-Lautsprecher)
    return _fades(_sos(y, 150, 'hp'), 0.02, fade_out)


def baer():
    np = _np()
    rng = np.random.default_rng(31)
    s1 = _silbe(rng, 0.36, 165, 185, 195)        # „Mmmh“ (steigend)
    s2 = _silbe(rng, 0.36, 185, 165, 135)        # „hmm“ (fallend, zufrieden)
    # baer_1 = „Mmmh-hmm“, baer_2 = dasselbe Tonhöhe x0,94, baer_3 = nur „Mmmh“
    c = np.concatenate([s1, _sil(0.08), s2])
    out = {'baer_1': _baer_finish(c),
           'baer_2': _baer_finish(_resample(c, 0.94)),
           'baer_3': _baer_finish(s1, 0.12)}
    return {k: list(v) for k, v in out.items()}


# ------------------------------------------------------------- Grummel
def bubble(f0, f1, d, vol=0.5):
    return ms.tone(f0, d, 'sine', vol, glide_to=f1, attack=0.008,
                   release=0.04, decay=d * 0.6, harmonics=[(2, 0.2)])


def grummel():
    out = {}
    # Gluckser: zwei Wasserblasen, steigende Tonhöhe
    out['grummel_gluckser'] = ms.seq(bubble(350, 950, 0.1), ms.silence(0.04),
                                     bubble(450, 1250, 0.09, 0.4),
                                     ms.silence(0.03), bubble(300, 700, 0.07, 0.25))
    # Blörp: fallender Blubb mit Wabbeln
    out['grummel_blorp'] = ms.tone(950, 0.32, 'sine', 0.5, glide_to=260,
                                   vibrato=40, vib_rate=22, attack=0.01,
                                   release=0.1, harmonics=[(2, 0.3)])
    # Hicks: weiches Einziehen + kurzer Ton nach oben
    out['grummel_hicks'] = ms.seq(
        ms.noise(0.04, 0.25, 0.35, 0.35, attack=0.008, release=0.03, seed=3),
        ms.tone(480, 0.09, 'tri', 0.5, glide_to=720, attack=0.006,
                release=0.05, harmonics=[(2, 0.25)]))
    # Pfffft: Luft aus dem Ballon – fallender Quietschton + Luftrauschen
    out['grummel_pfffft'] = ms.mix(
        ms.tone(1300, 0.7, 'tri', 0.3, glide_to=480, vibrato=70, vib_rate=26,
                attack=0.02, release=0.2),
        ms.noise(0.7, 0.28, 0.45, 0.2, attack=0.02, release=0.25, seed=5,
                 env_shape=lambda x: 1 - 0.5 * x))
    # Mümpfel: schmollendes, leises Mmmbrr (Brummen, ~15 Hz Flattern)
    n = int(0.75 * RATE)
    mump = ms.tone(250, 0.75, 'tri', 0.5, glide_to=215, attack=0.06,
                   release=0.2, harmonics=[(2, 0.4), (3, 0.2)])
    out['grummel_muempfel'] = [v * (0.65 + 0.35 * math.sin(
        2 * math.pi * 13 * i / RATE)) for i, v in enumerate(mump)][:n]
    # Schnarchen: 2 Atemzüge, rauhes Pulsieren (30 Hz) auf Brummton + Rauschen
    breath = []
    for k in range(2):
        d = 0.78
        tn = ms.tone(230, d, 'tri', 0.4, glide_to=205, attack=0.15,
                     release=0.25, harmonics=[(2, 0.5), (3, 0.3)])
        ns = ms.noise(d, 0.3, 0.12, 0.2, attack=0.15, release=0.25, seed=7 + k,
                      env_shape=lambda x: math.sin(math.pi * x))
        m = ms.mix(tn, ns)
        breath.append([v * (0.6 + 0.4 * math.sin(2 * math.pi * 30 * i / RATE))
                       * (0.5 + 0.5 * math.sin(math.pi * i / len(m)))
                       for i, v in enumerate(m)])
    out['grummel_schnarchen'] = ms.seq(*breath)
    # Quietscher: hohes Freudenquietschen, zwei Zwitscher aufwärts
    out['grummel_quietsch'] = ms.seq(
        ms.tone(1200, 0.16, 'sine', 0.45, glide_to=2600, vibrato=40,
                vib_rate=28, attack=0.01, release=0.05),
        ms.silence(0.03),
        ms.tone(1500, 0.14, 'sine', 0.4, glide_to=3000, vibrato=40,
                vib_rate=28, attack=0.01, release=0.05))
    # Seufzer „Hach“: Luft + fallender weicher Ton
    out['grummel_seufzer'] = ms.mix(
        ms.tone(520, 0.6, 'tri', 0.35, glide_to=300, attack=0.05,
                release=0.3, harmonics=[(2, 0.3)]),
        ms.noise(0.6, 0.3, 0.4, 0.15, attack=0.02, release=0.3, seed=9,
                 env_shape=lambda x: (1 - x) ** 1.3))
    # Tröööt: Mini-Trompete (Puls 30 %), Anscoopen auf G4, leichtes Vibrato
    trumpet = ms.tone(350, 0.62, 'pulse', 0.45, duty=0.3, attack=0.03,
                      release=0.1, glide_to=392, vibrato=4, vib_rate=5.5,
                      harmonics=[(2, 0.2)])
    out['grummel_troet'] = ms.lowpass(trumpet, 2800)
    # Juhuu: Glissando aufwärts mit kleinem Vibrato
    out['grummel_jauchzer'] = ms.mix(
        ms.tone(420, 0.6, 'sine', 0.45, glide_to=1050, vibrato=14,
                vib_rate=9, attack=0.03, release=0.15,
                harmonics=[(2, 0.3), (3, 0.1)]))
    return out


# ------------------------------------------------------------- Hund
def load_dog():
    from math import gcd
    from scipy.signal import resample_poly
    np = _np()
    with wave.open(DOG_SRC) as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2
        x = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768.0
        sr = w.getframerate()
    g = gcd(RATE, sr)
    return resample_poly(x, RATE // g, sr // g)


def hund():
    np = _np()
    x = load_dog()

    def cut(t0, t1):
        return x[int(t0 * RATE):int(t1 * RATE)].copy()
    b1 = _fades(cut(0.45, 0.92), 0.004, 0.08)       # Bellen inkl. Ausklang
    b2 = _fades(cut(1.60, 2.03), 0.004, 0.08)
    zwei = np.concatenate([b1, _sil(0.28), b2])
    hoch = _resample(zwei, 1.08)

    def band(y):                  # Sicherheitsband 150 Hz-7 kHz
        return list(_sos(_sos(y, 150, 'hp'), 7000, 'lp'))
    return {'hund_1': band(b1), 'hund_2': band(zwei), 'hund_3': band(hoch)}


# ------------------------------------------------------------- Ausgabe
def build():
    snd = {}
    snd.update(hund())
    snd.update(robi())
    snd.update(baer())
    snd.update(grummel())
    return snd


def level_for(name):
    if name == 'grummel_schnarchen':
        return DB_SCHNARCHEN
    return DB_BEGLEITER if name in BEGLEITER else DB_GRUMMEL


def main():
    if '--check' not in sys.argv:
        for name, s in build().items():
            if not name.startswith(('hund', 'baer')):
                s = fade(band(s), 8, 20)
            # write_effect-Pegelung, aber Spitze <= -3 dBFS
            peak = max(1e-9, max(abs(v) for v in s))
            act = [v for v in s if abs(v) > 0.05 * peak] or s
            gain = min(PEAK_CAP / peak,
                       0.14 * level_for(name) / max(1e-9, ms.rms_of(act)))
            ms.write_wav(os.path.join(ms.OUT, name + '.wav'),
                         [v * gain for v in s])
            print('geschrieben:', name)
    return check()


def check():
    import numpy as np
    ok = True
    print(f'{"Name":20s} {"Dauer":>6s} {"Peak dB":>8s} {"RMS dB":>7s} '
          f'{"<120Hz dB":>10s} {">6k dB":>8s} {"Median Hz":>9s}')
    for name in NAMES:
        p = os.path.join(ms.OUT, name + '.wav')
        if not os.path.exists(p):
            print(name, 'FEHLT')
            ok = False
            continue
        with wave.open(p) as w:
            assert (w.getnchannels(), w.getsampwidth(), w.getframerate()) == \
                (1, 2, 22050)
            x = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768.0
        dur = len(x) / RATE
        pk = np.abs(x).max()
        act = x[np.abs(x) > 0.05 * pk]
        sp = np.abs(np.fft.rfft(x)) ** 2
        fr = np.fft.rfftfreq(len(x), 1 / RATE)
        tot = sp.sum()
        lo = sp[fr < 120].sum() / tot
        hi = sp[fr > (7000 if name.startswith('hund') else 6000)].sum() / tot
        med = fr[np.searchsorted(np.cumsum(sp) / tot, 0.5)]
        rel = 20 * np.log10(np.sqrt((act ** 2).mean()) / 0.14)
        bad = []
        if dur > MAX_DUR[name]:
            bad.append('Dauer')
        if pk > PEAK_CAP + 1e-3:
            bad.append('Peak')
        if lo > 0.001:           # > -30 dB Anteil unter 120 Hz
            bad.append('<120Hz')
        if hi > 0.001:
            bad.append('>6kHz' if not name.startswith('hund') else '>7kHz')
        if name.startswith('baer') and med < 150:
            bad.append('Bär<150Hz')
        print(f'{name:20s} {dur:6.2f} {20 * np.log10(pk):8.2f} {rel:7.2f} '
              f'{10 * np.log10(max(lo, 1e-12)):10.1f} '
              f'{10 * np.log10(max(hi, 1e-12)):8.1f} {med:9.0f}'
              + (f'   !! {",".join(bad)}' if bad else ''))
        ok &= not bad
    print('Figuren-Sounds:', 'OK' if ok else 'VERSTÖSSE')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
