#!/usr/bin/env python3
"""Erzeugt alle Dreamfall-Sounds als WAV (16-Bit-Chiptune-Stil).

Nur Python-Standardbibliothek, keine fremden Samples, keine Lizenzfragen.
Deterministisch (feste Seeds, kein Zufall in der Musik).

Aufruf:  python3 tool/make_sounds.py          → Selbsttest, dann assets/audio/*.wav
         python3 tool/make_sounds.py --check  → nur Selbsttest

Musik-Fundament (je Stück in PIECES):
  * feste BPM (Viertel pro Minute), Taktart als Sechzehntel pro Takt
  * ALLE Ereignisse liegen auf ganzzahligen Sechzehntel-Schritten
  * gleichstufige Stimmung A4 = 440 Hz (midi_hz / hz)
  * Melodie, Akkorde und Bass werden aus Stufen der Dur-Tonleiter berechnet
    (Töne außerhalb der Tonart sind gar nicht erst erzeugbar) – der
    Selbsttest prüft es zusätzlich an den fertigen MIDI-Noten
  * ein Akkord pro Takt, Wechsel nur auf Taktgrenzen; Melodie startet auf
    den Hauptzählzeiten mit Akkordtönen; Bass spielt Grundton/Quinte
  * Hüllkurven: Attack >= 5 ms, Release >= 30 ms, bandbegrenzte Oszillatoren
  * nahtlose Schleife: Töne und Hall laufen im Ringpuffer über das Ende
    hinaus auf den Anfang zurück (Modulo-Indizierung, Hall nur als
    zirkuläre Echos)
"""

import math
import os
import random
import struct
import sys
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets',
                   'audio')

NOTES = {'C': -9, 'D': -7, 'E': -5, 'F': -4, 'G': -2, 'A': 0, 'B': 2}
C_MAJOR_PCS = {0, 2, 4, 5, 7, 9, 11}
TRACK = None  # Menge; wenn gesetzt, merkt hz() die benutzten Tonhöhenklassen


def midi_hz(m):
    """Gleichstufig, A4 (MIDI 69) = 440 Hz."""
    return 440.0 * 2 ** ((m - 69) / 12)


def hz(name):
    """'C5', 'F#4', 'Bb3' → Frequenz."""
    n = NOTES[name[0]]
    rest = name[1:]
    if rest.startswith('#'):
        n += 1
        rest = rest[1:]
    elif rest.startswith('b'):
        n -= 1
        rest = rest[1:]
    octave = int(rest)
    if TRACK is not None:
        TRACK.add((n + 9) % 12)
    return 440.0 * 2 ** ((n + (octave - 4) * 12) / 12)


# ------------------------------------------------------------ Oszillatoren
# Bandbegrenzt (additiv), damit keine Aliasing-Obertöne „schief“ klingen.

def osc(kind, phase, freq, duty=0.5):
    p = phase % 1.0
    if kind == 'sine':
        return math.sin(2 * math.pi * p)
    nyq = 0.45 * RATE
    if kind == 'tri':
        kmax = max(0, min(4, int((nyq / max(freq, 1.0) - 1) / 2)))
        v = 0.0
        for k in range(kmax + 1):
            n = 2 * k + 1
            v += (-1) ** k * math.sin(2 * math.pi * n * p) / (n * n)
        return v * 8 / (math.pi ** 2)
    if kind == 'pulse':
        nmax = max(1, min(7, int(nyq / max(freq, 1.0))))
        v = 2 * duty - 1
        for n in range(1, nmax + 1):
            v += (4 / (n * math.pi)) * math.sin(n * math.pi * duty) * \
                math.cos(2 * math.pi * n * (p - duty / 2))
        return v * 0.8
    raise ValueError(kind)


def tone(freq, dur, kind='tri', vol=0.5, attack=0.006, decay=None,
         release=0.04, duty=0.5, glide_to=None, vibrato=0.0, vib_rate=6.0,
         harmonics=None):
    """Ein Ton. Attack >= 5 ms und Release >= 30 ms werden erzwungen
    (kein Klick). decay = Exponential-Abklingzeit (Spieluhr).
    harmonics = [(Vielfaches, Anteil)] – nur ganzzahlige Vielfache."""
    attack = max(attack, 0.005)
    release = max(release, 0.03)
    n = int(dur * RATE)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = freq
        if glide_to:
            f = freq + (glide_to - freq) * (t / dur)
        if vibrato:
            f += vibrato * math.sin(2 * math.pi * vib_rate * t)
        phase += f / RATE
        v = osc(kind, phase, f, duty)
        if harmonics:
            for mult, amp in harmonics:
                if f * mult < 0.45 * RATE:
                    v += amp * math.sin(2 * math.pi * phase * mult)
        env = 1.0
        if t < attack:
            env = t / attack
        if decay:
            env *= math.exp(-t / decay)
        if t > dur - release:
            env *= max(0.0, (dur - t) / release)
        out.append(v * env * vol)
    return out


def lowpass(x, fc):
    """Einpol-Tiefpass (weicht Pulsflanken auf)."""
    a = 1 - math.exp(-2 * math.pi * fc / RATE)
    y = 0.0
    out = []
    for v in x:
        y += a * (v - y)
        out.append(y)
    return out


def noise(dur, vol=0.4, cutoff_from=0.2, cutoff_to=0.2, attack=0.03,
          release=0.05, env_shape=None, seed=1):
    """Gefiltertes Rauschen (Wind, Pusten, Papier), fester Seed."""
    attack = max(attack, 0.005)
    release = max(release, 0.03)
    rnd = random.Random(seed)
    n = int(dur * RATE)
    out = []
    y = 0.0
    for i in range(n):
        t = i / RATE
        k = cutoff_from + (cutoff_to - cutoff_from) * (t / dur)
        y += k * (rnd.uniform(-1, 1) - y)
        env = 1.0
        if env_shape:
            env = env_shape(t / dur)
        if t < attack:
            env *= t / attack
        if t > dur - release:
            env *= max(0.0, (dur - t) / release)
        out.append(y * env * vol * 2.2)
    return out


def silence(dur):
    return [0.0] * int(dur * RATE)


def seq(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for tr in tracks:
        for i, v in enumerate(tr):
            out[i] += v
    return out


def at(offset, track):
    return [0.0] * int(offset * RATE) + track


def box(note_hz, dur, vol=0.45, tau=None, release=0.05):
    """Spieluhr-Klang: Sinus + harmonische Obertöne (2, 3, 4), die schneller
    abklingen als der Grundton – weich, ohne Klick."""
    tau = tau or dur / 3
    n = int(dur * RATE)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / RATE
        ph += note_hz / RATE
        v = math.sin(2 * math.pi * ph)
        if note_hz * 2 < 0.45 * RATE:
            v += 0.32 * math.sin(4 * math.pi * ph) * math.exp(-t / (tau * 0.5))
        if note_hz * 3 < 0.45 * RATE:
            v += 0.12 * math.sin(6 * math.pi * ph) * math.exp(-t / (tau * 0.33))
        if note_hz * 4 < 0.45 * RATE:
            v += 0.05 * math.sin(8 * math.pi * ph) * math.exp(-t / (tau * 0.25))
        env = math.exp(-t / tau)
        if t < 0.005:
            env *= t / 0.005
        if t > dur - release:
            env *= max(0.0, (dur - t) / release)
        out.append(v * env * vol)
    return out


def musicbox(note, dur=0.6, vol=0.45):
    return box(hz(note), dur, vol, tau=dur / 3)


def arp(notes, step, vol=0.3, tail=0.05, color=0.35):
    """Weiches Arpeggio: Dreieck + leiser (tiefpassgefilterter) Puls."""
    parts = []
    for n in notes:
        f = hz(n)
        a = tone(f, step, 'tri', vol, release=tail)
        b = lowpass(tone(f, step, 'pulse', vol * color, duty=0.25,
                         release=tail), 2200)
        parts.append(mix(a, b))
    return seq(*parts)


def write_wav(path, samples):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(
            struct.pack('<h', int(round(max(-1.0, min(1.0, s)) * 32767)))
            for s in samples))


def rms_of(x):
    return math.sqrt(sum(v * v for v in x) / max(1, len(x)))


def write_effect(name, samples, rms_target=0.14, peak_cap=0.8, quiet=1.0):
    """Gleiche Lautheit: gemessen wird der RMS nur dort, wo der Sound
    tatsächlich klingt (> 5 % der Spitze); die Spitze bleibt <= peak_cap."""
    os.makedirs(OUT, exist_ok=True)
    peak = max(1e-9, max(abs(s) for s in samples))
    thr = 0.05 * peak
    active = [s for s in samples if abs(s) > thr] or samples
    gain = min(peak_cap / peak, rms_target * quiet / max(1e-9, rms_of(active)))
    write_wav(os.path.join(OUT, name + '.wav'), [s * gain for s in samples])


# ------------------------------------------------------------- Effekte
# Alle Tonhöhen in C-Dur (meist Pentatonik C D E G A), passend zur Musik.

def effects():
    fx = {}
    fx['tap'] = mix(tone(hz('C6'), 0.09, 'sine', 0.5, decay=0.03),
                    tone(hz('C7'), 0.09, 'sine', 0.12, decay=0.02))
    fx['start'] = arp(['C5', 'E5', 'G5', 'C6'], 0.09, 0.32)
    fx['crystal'] = mix(
        musicbox('G6', 0.5, 0.35),
        at(0.07, musicbox('C7', 0.45, 0.30)),
        at(0.14, musicbox('E7', 0.4, 0.22)))
    fx['open'] = noise(0.28, 0.3, 0.3, 0.12, attack=0.06, release=0.1,
                       env_shape=lambda x: math.sin(math.pi * x))
    fx['correct'] = arp(['G5', 'C6'], 0.1, 0.34, tail=0.06)
    # sanft und nicht strafend: zwei weiche, fallende Spieluhr-Töne
    fx['wrong'] = seq(musicbox('E5', 0.22, 0.4), musicbox('C5', 0.4, 0.4))
    fx['solved'] = seq(
        arp(['C5', 'E5', 'G5', 'C6'], 0.09, 0.3),
        mix(tone(hz('C6'), 0.6, 'sine', 0.2, decay=0.25, release=0.1),
            tone(hz('E5'), 0.6, 'tri', 0.22, decay=0.3, release=0.1),
            tone(hz('G4'), 0.6, 'tri', 0.22, decay=0.3, release=0.1),
            tone(hz('C4'), 0.6, 'tri', 0.2, decay=0.3, release=0.1)))
    fx['fail'] = seq(*[tone(hz(n), 0.16, 'tri', 0.4, decay=0.12, release=0.08)
                       for n in ('G4', 'E4', 'C4')])
    fx['light'] = mix(
        arp(['C5', 'D5', 'E5', 'G5', 'A5', 'C6', 'E6'], 0.05, 0.3, tail=0.03),
        at(0.05, noise(0.3, 0.07, 0.5, 0.8, release=0.15,
                       env_shape=lambda x: 1 - x)))
    fx['door'] = seq(*[musicbox(n, 0.3, 0.4) for n in ('G5', 'C6', 'E6')],
                     musicbox('G6', 0.9, 0.4))
    g = 0.15  # Achtel
    melody = ['C5', 'E5', 'G5', 'E5', 'F5', 'A5', 'C6', 'A5',
              'G5', 'B5', 'D6', 'B5']
    fx['win'] = mix(
        arp(melody, g, 0.26),
        seq(*[tone(hz(n), 4 * g, 'tri', 0.3, decay=0.4, release=0.08)
              for n in ('C3', 'F3', 'G3')]),
        at(12 * g, mix(
            tone(hz('C6'), 0.9, 'sine', 0.3, decay=0.4, release=0.15),
            tone(hz('E5'), 0.9, 'tri', 0.2, decay=0.4, release=0.15),
            tone(hz('G4'), 0.9, 'tri', 0.2, decay=0.4, release=0.15),
            tone(hz('C3'), 0.9, 'tri', 0.3, decay=0.4, release=0.15))))
    fx['giggle'] = seq(*[
        seq(tone(hz(n), 0.12, 'sine', 0.45, vibrato=14, vib_rate=20,
                 attack=0.01, release=0.05), silence(0.04))
        for n in ('E5', 'G5', 'A5', 'C6')])
    fx['wake'] = mix(tone(hz('G4'), 0.8, 'sine', 0.45, glide_to=hz('C4'),
                          vibrato=4, vib_rate=5, attack=0.1, release=0.3),
                     tone(hz('G3'), 0.8, 'tri', 0.2, glide_to=hz('C3'),
                          attack=0.1, release=0.3))
    fx['puff'] = noise(0.28, 0.4, 0.5, 0.05, attack=0.01, release=0.1,
                       env_shape=lambda x: (1 - x) ** 2)
    # note4 (E6): fünfte Taste der Spieluhr ab Rang 5 (ux-spec 8.7.2), gleiche
    # Klangfarbe, nächster Dreiklangston über C6.
    for i, n in enumerate(['C5', 'E5', 'G5', 'C6', 'E6']):
        fx[f'note{i}'] = musicbox(n, 0.7, 0.5)
    fx['pling'] = tone(hz('C6'), 0.2, 'sine', 0.45, decay=0.07,
                       harmonics=[(2, 0.2)])
    fx['gem'] = seq(tone(hz('E6'), 0.05, 'sine', 0.35, release=0.03),
                    tone(hz('G6'), 0.12, 'sine', 0.35, decay=0.05,
                         harmonics=[(2, 0.15)]))
    fx['pop'] = tone(hz('C4'), 0.1, 'sine', 0.55, glide_to=hz('C5'),
                     attack=0.006, release=0.04)
    fx['inhale'] = noise(1.4, 0.3, 0.03, 0.2, attack=0.3, release=0.3,
                         env_shape=lambda x: 0.4 + 0.6 * x)
    fx['exhale'] = noise(1.8, 0.4, 0.3, 0.02, attack=0.03, release=0.5,
                         env_shape=lambda x: (1 - x) ** 1.5)
    fx['chime'] = mix(musicbox('C6', 0.9, 0.4),
                      at(0.12, musicbox('G6', 0.8, 0.35)))
    # Laterne anzünden (ux-spec 11.3): weiches „Fwupp“, dann ein Glöckchen.
    fx['laterne'] = mix(
        noise(0.16, 0.34, 0.06, 0.3, attack=0.03, release=0.08,
              env_shape=lambda x: math.sin(math.pi * x)),
        tone(hz('C4'), 0.13, 'sine', 0.32, glide_to=hz('G4'), attack=0.02,
             release=0.07),
        at(0.08, box(hz('E6'), 0.21, 0.22, tau=0.07, release=0.08)))
    # Schäfchen wacht auf (ux-spec 11.2): kleines, verschlafenes Mäh. Ein
    # weicher Puls sinkt ab und meckert dabei in der Lautstärke.
    fx['maeh'] = [
        v * (0.66 + 0.34 * math.cos(2 * math.pi * 13 * i / RATE))
        for i, v in enumerate(lowpass(
            tone(hz('E4'), 0.36, 'pulse', 0.4, duty=0.3, glide_to=hz('C4'),
                 vibrato=7, vib_rate=13, attack=0.05, release=0.14), 1500))]
    return fx


# ============================================================ MUSIK
# Stufen-Notation: Zahl = Stufe der Dur-Tonleiter (0 = Tonika, 7 = Oktave
# darüber), Dauer in Sechzehnteln. 'r' = Pause.

MAJ = [0, 2, 4, 5, 7, 9, 11]
CHORD_IDX = [0, 2, 4, 7, 9, 11, 6]  # Grundton, Terz, Quinte, +Oktave …, Septime


def deg_midi(tonic, d):
    return tonic + MAJ[d % 7] + 12 * (d // 7)


PIECES = {
    'menu': dict(
        title='Schlaflied', key='C-Dur', tonic=60, bpm=90, steps_bar=16,
        meter='4/4', moct=12, mel_gate=1.0, tau=0.9,
        form='A (8 Takte) + B (8 Takte)',
        chords=[0, 5, 3, 4, 0, 5, 3, 4,   3, 4, 2, 5, 3, 0, 4, 0],
        melody=[
            '2:6 4:2 2:4 0:4', '2:6 1:2 0:8', '5:6 4:2 3:4 0:4',
            '4:6 2:2 1:8', '0:4 2:4 4:8', '5:6 4:2 2:8',
            '3:4 5:4 7:8', '6:4 4:4 1:8',
            '7:8 5:4 3:4', '4:4 6:4 8:8', '6:6 4:2 2:8', '5:4 4:4 2:8',
            '3:6 5:2 7:4 5:4', '4:6 2:2 0:8', '1:4 4:4 6:4 4:4',
            '4:4 2:4 0:8'],
        arp=[(0, 4, [0]), (4, 4, [1]), (8, 4, [2]), (12, 4, [1])],
        stab=[], bass=[(0, 8, 'r'), (8, 8, 'f')], pad=True),
    'wiese': dict(
        title='Wolkenwiese (Walzer)', key='G-Dur', tonic=67, bpm=96,
        steps_bar=12, meter='3/4', moct=0, mel_gate=1.0, tau=0.7,
        form='A (8 Takte) + B (8 Takte)',
        chords=[0, 3, 0, 4, 0, 5, 3, 4,   5, 3, 0, 4, 3, 0, 4, 0],
        melody=[
            '0:4 2:4 4:4', '5:6 4:2 3:4', '2:4 4:4 2:4', '6:4 4:4 1:4',
            '7:6 6:2 4:4', '5:4 7:4 9:4', '7:6 5:2 3:4', '6:6 4:2 1:4',
            '5:6 7:2 5:4', '3:4 5:4 7:4', '9:6 7:2 4:4', '8:6 6:2 4:4',
            '7:4 5:4 3:4', '4:6 2:2 0:4', '1:4 4:4 6:4', '7:12'],
        arp=[], stab=[(4, 4, [0, 1, 2]), (8, 4, [0, 1, 2])],
        bass=[(0, 8, 'r')], pad=True),
    'spielzimmer': dict(
        title='Spielzimmer', key='F-Dur', tonic=65, bpm=96, steps_bar=16,
        meter='4/4', moct=12, mel_gate=0.85, tau=0.5,
        form='A (8 Takte) + B (8 Takte)',
        chords=[0, 4, 5, 3, 0, 4, 3, 4,   5, 3, 0, 4, 1, 4, 0, 0],
        melody=[
            '0:2 2:2 4:2 2:2 0:2 2:2 4:4',
            '1:2 4:2 6:2 4:2 1:2 4:2 6:4',
            '2:2 5:2 7:2 5:2 2:2 5:2 7:4',
            '0:2 3:2 5:2 3:2 5:4 3:2 0:2',
            '4:2 2:2 0:2 2:2 4:4 7:2 4:2',
            '6:2 4:2 1:2 4:2 6:4 4:4',
            '5:2 3:2 5:2 7:2 5:4 3:4',
            '4:2 6:2 8:2 6:2 4:4 r:4',
            '7:4 5:4 7:4 9:4', '5:4 7:2 5:2 3:4 5:4', '4:4 7:4 9:4 7:4',
            '8:4 6:4 4:4 6:4', '5:4 3:2 5:2 3:4 1:4', '6:4 4:4 1:4 4:4',
            '7:2 4:2 2:2 4:2 7:8', '4:4 2:4 0:8'],
        arp=[], stab=[(6, 2, [0, 1, 2]), (14, 2, [0, 1, 2])],
        bass=[(0, 4, 'r'), (4, 4, 'f'), (8, 4, 'r'), (12, 4, 'f')],
        pad=True),
    'unterwasser': dict(
        title='Unterwasser-Traum', key='D-Dur', tonic=62, bpm=90,
        steps_bar=12, meter='6/8', moct=12, mel_gate=1.0, tau=0.9,
        form='A (8 Takte) + B (8 Takte)', chorus=True,
        chords=[0, 3, 0, 2, 3, 0, 4, 4,   5, 2, 3, 0, 5, 3, 4, 0],
        melody=[
            '4:6 2:2 0:2 2:2', '5:6 3:2 5:2 7:2', '4:4 2:2 0:6',
            '2:4 4:2 6:6', '7:6 5:2 3:4', '4:6 7:2 4:2 2:2',
            '6:4 4:2 1:6', '4:6 6:2 8:4',
            '5:6 7:2 9:4', '6:6 4:2 2:4', '7:6 5:2 3:2 5:2', '4:6 2:2 4:2 7:2',
            '9:6 7:2 5:4', '5:4 3:2 5:6', '6:6 4:2 1:4', '2:6 0:6'],
        arp=[(0, 2, [0]), (2, 2, [1]), (4, 2, [2]), (6, 2, [3]),
             (8, 2, [2]), (10, 2, [1])],
        stab=[], bass=[(0, 12, 'r')], pad=True),
    'suesswald': dict(
        title='Süßigkeitenwald', key='B-Dur', tonic=70, bpm=96, steps_bar=16,
        meter='4/4', moct=0, mel_gate=0.7, tau=0.45,
        form='A (8 Takte) + B (8 Takte)',
        chords=[0, 3, 0, 4, 0, 3, 4, 5,   0, 5, 3, 4, 0, 3, 4, 0],
        melody=[
            '4:2 4:2 7:4 4:2 2:2 4:4', '5:2 5:2 7:4 5:2 3:2 5:4',
            '4:2 7:2 9:4 7:2 4:2 2:4', '6:2 4:2 1:4 4:2 6:2 4:4',
            '7:2 7:2 9:2 7:2 4:4 r:4', '7:2 5:2 3:2 5:2 7:4 5:4',
            '6:2 6:2 8:4 6:2 4:2 1:4', '5:4 7:4 9:4 7:4',
            '4:2 7:2 9:2 7:2 4:2 2:2 4:4', '2:2 5:2 7:2 5:2 2:2 5:2 7:4',
            '3:2 5:2 7:2 5:2 3:4 0:4', '4:2 6:2 8:2 6:2 4:4 1:4',
            '7:2 4:2 2:2 4:2 7:4 4:4', '5:2 7:2 5:2 3:2 5:4 7:4',
            '6:2 8:2 6:2 4:2 6:4 4:4', '7:4 4:4 7:8'],
        arp=[], stab=[(4, 2, [0, 1, 2]), (12, 2, [0, 1, 2])],
        bass=[(0, 4, 'r'), (8, 4, 'f')], pad=True),
}

# Anteile der Stimmen (vor der Lautheits-Normierung)
VOL = dict(mel=0.34, pulse=0.07, arp=0.15, stab=0.11, bass=0.24, pad=0.07)


def parse_bar(s, steps_bar):
    out = []
    pos = 0
    for tok in s.split():
        d, n = tok.split(':')
        n = int(n)
        out.append((None if d == 'r' else int(d), pos, n))
        pos += n
    assert pos == steps_bar, f'Takt hat {pos} statt {steps_bar} Schritte: {s}'
    return out


def chord_tones(tonic, root_deg):
    """Pitchclasses des Dreiklangs auf Stufe [root_deg]."""
    return {deg_midi(tonic, root_deg + k) % 12 for k in (0, 2, 4)}


def bass_midi(tonic, root_deg, which):
    base = tonic - 12
    while base > 54:
        base -= 12
    m = base + MAJ[root_deg % 7]
    if m > 58:
        m -= 12
    if which == 'f':
        m += 7
    return m


def build_events(p):
    """Alle Noten des Stücks als Dicts (step ist int – Sechzehntel-Raster)."""
    ev = []
    sb = p['steps_bar']
    tonic = p['tonic']
    acc_tonic = tonic - 12
    for bar, root in enumerate(p['chords']):
        t0 = bar * sb
        for d, pos, n in parse_bar(p['melody'][bar], sb):
            if d is not None:
                ev.append(dict(role='mel', bar=bar, step=t0 + pos, len=n,
                               pos=pos, midi=deg_midi(tonic + p['moct'], d)))
        for role in ('arp', 'stab'):
            for pos, n, idxs in p[role]:
                for k in idxs:
                    ev.append(dict(
                        role=role, bar=bar, step=t0 + pos, len=n, pos=pos,
                        midi=deg_midi(acc_tonic, root + CHORD_IDX[k])))
        for pos, n, which in p['bass']:
            ev.append(dict(role='bass', bar=bar, step=t0 + pos, len=n, pos=pos,
                           midi=bass_midi(tonic, root, which), which=which))
        if bar == len(p['chords']) - 1:
            # Auftakt: Tonika-Puls auf dem letzten Sechzehntel des
            # letzten Taktes (gleicher Akkord, keine Harmonie-Änderung) –
            # führt hörbar in die Schleife zurück, statt auszuklingen.
            pos = sb - 1
            ev.append(dict(role='bass', bar=bar, step=t0 + pos, len=1, pos=pos,
                           midi=bass_midi(tonic, root, 'r'), which='r', gain=2.2))
            for k in (0, 1, 2):
                ev.append(dict(role='stab', bar=bar, step=t0 + pos, len=1,
                               pos=pos, gain=2.2,
                               midi=deg_midi(acc_tonic, root + CHORD_IDX[k])))
        if p['pad']:
            for k in (0, 1, 2, 6):
                ev.append(dict(role='pad', bar=bar, step=t0, len=sb, pos=0,
                               midi=deg_midi(acc_tonic, root + CHORD_IDX[k])))
    return ev


_cache = {}


def render_voice(ev, p, step_s):
    """Rendert eine Note (mit Cache – gleiche Noten klingen identisch)."""
    role = ev['role']
    f = midi_hz(ev['midi'])
    sus = ev['len'] * step_s
    gain = ev.get('gain', 1.0)
    key = (role, ev['midi'], ev['len'], gain, id(p))
    if key in _cache:
        return _cache[key]
    if role == 'mel':
        rel = 0.12
        dur = sus * p['mel_gate'] + rel
        a = box(f, dur, VOL['mel'], tau=p['tau'], release=rel)
        b = lowpass(tone(f, dur, 'pulse', VOL['pulse'], duty=0.25,
                         decay=p['tau'] * 0.4, release=rel), 2400)
        s = mix(a, b)
    elif role == 'arp':
        rel = 0.1
        s = box(f, sus + rel, VOL['arp'], tau=p['tau'], release=rel)
    elif role == 'stab':
        rel = 0.08
        s = tone(f, sus + rel, 'tri', VOL['stab'], decay=0.18, release=rel)
    elif role == 'bass':
        rel = 0.12
        s = tone(f, sus + rel, 'tri', VOL['bass'], attack=0.012,
                 decay=max(0.3, sus * 0.7), release=rel)
    else:  # pad: weich, langsames An- und Abschwellen
        rel = 0.45
        s = tone(f, sus + rel, 'sine', VOL['pad'], attack=0.35, release=rel)
    if gain != 1.0:
        s = [v * gain for v in s]
    _cache[key] = s
    return s


def add_wrapped(buf, start, snd):
    """Addiert [snd] ab [start]; was über das Ende hinausragt, läuft am
    Anfang weiter (Ringpuffer) – so entsteht die nahtlose Schleife."""
    n = len(buf)
    start %= n
    for i, v in enumerate(snd):
        buf[(start + i) % n] += v


def echo_circular(x, taps):
    """Hall als Mehrfach-Echo im Ring (keine Zustandsfilter → kein
    Einschwingen, Anfang = Ende)."""
    n = len(x)
    out = list(x)
    for delay, g in taps:
        d = int(delay * RATE) % n
        rot = x[-d:] + x[:-d]
        out = [a + g * b for a, b in zip(out, rot)]
    return out


def chorus_circular(x, wet=0.5, base=0.014, depth=0.004, rate=0.25):
    """Weicher Chorus: zeitmodulierte Verzögerung, LFO-Zyklen ganzzahlig
    über die Stücklänge → nahtlos."""
    n = len(x)
    cycles = max(1, round(rate * n / RATE))
    out = [0.0] * n
    for i in range(n):
        d = (base + depth * math.sin(2 * math.pi * cycles * i / n)) * RATE
        pos = i - d
        i0 = math.floor(pos)
        fr = pos - i0
        v = x[i0 % n] * (1 - fr) + x[(i0 + 1) % n] * fr
        out[i] = x[i] + wet * v
    return out


def render_piece(name):
    p = PIECES[name]
    spb = RATE * 60.0 / p['bpm'] / 4   # Samples pro Sechzehntel
    step_s = spb / RATE
    total_steps = len(p['chords']) * p['steps_bar']
    n = round(total_steps * spb)
    buf = [0.0] * n
    for ev in build_events(p):
        add_wrapped(buf, round(ev['step'] * spb), render_voice(ev, p, step_s))
    taps = [(0.137, 0.22), (0.231, 0.16), (0.347, 0.11), (0.5, 0.07)]
    if p.get('chorus'):
        buf = chorus_circular(buf, 0.55)
        taps = [(0.19, 0.3), (0.31, 0.24), (0.47, 0.18), (0.71, 0.12),
                (0.97, 0.08)]
    buf = echo_circular(buf, taps)
    mean = sum(buf) / n
    return [v - mean for v in buf]


MUSIC_RMS = 0.125       # ≈ −18 dBFS, für alle Stücke gleich
MUSIC_PEAK_MAX = 0.89   # ≈ −1 dBFS


def finish_music(buf):
    g = MUSIC_RMS / rms_of(buf)
    peak = max(abs(v) for v in buf) * g
    if peak > MUSIC_PEAK_MAX:
        g *= MUSIC_PEAK_MAX / peak
    return [v * g for v in buf]


# --------------------------------------------------------- Selbsttest

def selftest(verbose=True):
    """Prüft Tonart, Raster, Takte, Akkordwechsel, Bass und Schleife."""
    global TRACK
    problems = []

    for name, p in PIECES.items():
        scale = {(p['tonic'] + s) % 12 for s in MAJ}
        sb = p['steps_bar']
        spb = RATE * 60.0 / p['bpm'] / 4
        bars = len(p['chords'])
        errs = []
        if len(p['melody']) != bars:
            errs.append(f'{len(p["melody"])} Melodietakte, {bars} Akkorde')
        if bars < 16:
            errs.append(f'nur {bars} Takte')
        if p['chords'][-1] != 0:
            errs.append('letzter Takt nicht Tonika')
        if not 70 <= p['bpm'] <= 96:
            errs.append('BPM außerhalb 70–96')
        evs = build_events(p)
        pcs_off = [e for e in evs if e['midi'] % 12 not in scale]
        if pcs_off:
            errs.append(f'{len(pcs_off)} Noten außerhalb der Tonart')
        off_grid = [e for e in evs if not isinstance(e['step'], int)
                    or abs(round(e['step'] * spb) - e['step'] * spb) > 0.5]
        if off_grid:
            errs.append(f'{len(off_grid)} Onsets neben dem Raster')
        # Hauptzählzeiten: 4/4 → Schritt 0 und 8, 6/8 → 0 und 6, 3/4 → 0
        strong = (0, 8) if p['meter'] == '4/4' else \
            (0, 6) if p['meter'] == '6/8' else (0,)
        weak = 0
        for e in evs:
            if e['role'] == 'mel' and e['pos'] in strong:
                tones = chord_tones(p['tonic'], p['chords'][e['bar']])
                if e['midi'] % 12 not in tones:
                    weak += 1
        if weak:
            errs.append(f'{weak} Melodietöne auf Hauptzählzeit nicht im Akkord')
        for e in evs:
            if e['role'] == 'bass':
                root_pc = deg_midi(p['tonic'], p['chords'][e['bar']]) % 12
                want = root_pc if e['which'] == 'r' else (root_pc + 7) % 12
                if e['midi'] % 12 != want:
                    errs.append('Bass nicht auf Grundton/Quinte')
                    break
        mel_notes = sum(e['role'] == 'mel' for e in evs)
        oth = len(evs) - mel_notes
        status = 'OK' if not errs else 'FEHLER: ' + '; '.join(errs)
        if verbose:
            print(f'[Selbsttest] {name:12s} {p["key"]:6s} {p["meter"]} '
                  f'{p["bpm"]} BPM, {bars} Takte, {mel_notes} Melodie- + '
                  f'{oth} Begleitnoten: alle in {p["key"]}, alle Onsets auf '
                  f'1/16-Raster, Hauptzählzeiten = Akkordtöne, Bass = '
                  f'Grundton/Quinte, letzter Akkord = Tonika → {status}')
        problems += errs
    # Effekte: alle benannten Töne in C-Dur
    TRACK = set()
    effects()
    used, TRACK = TRACK, None
    bad = used - C_MAJOR_PCS
    if verbose:
        print(f'[Selbsttest] Effekte: benutzte Tonhöhenklassen {sorted(used)} '
              f'→ {"alle in C-Dur OK" if not bad else "FEHLER " + str(sorted(bad))}')
    if bad:
        problems.append('Effekt-Töne außerhalb C-Dur')
    return problems


def main():
    problems = selftest()
    if problems:
        print('Selbsttest fehlgeschlagen – keine Dateien geschrieben.')
        sys.exit(1)
    if '--check' in sys.argv:
        return
    os.makedirs(OUT, exist_ok=True)
    quiet = {'inhale': 0.7, 'exhale': 0.7, 'open': 0.7, 'puff': 0.7,
             'tap': 0.9, 'maeh': 0.55}
    for name, s in effects().items():
        write_effect(name, s, quiet=quiet.get(name, 1.0))
    for name in PIECES:
        write_wav(os.path.join(OUT, f'music_{name}.wav'),
                  finish_music(render_piece(name)))
        print('Musik:', name)
    print('fertig:', os.path.normpath(OUT))


if __name__ == '__main__':
    main()
