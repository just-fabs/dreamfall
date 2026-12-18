#!/usr/bin/env python3
"""Selbsttest: make_voice.encode_fitted regelt einen zu lauten Clip nach.

Aufruf: python3 tool/test_make_voice_truepeak.py   (ffmpeg im PATH, kein Netz noetig)
Der Testclip ist ein Rechteck mit Sample-Spitze 0 dBFS (Limiter 0.99): Nach dem
MP3-Kodieren liegt der True-Peak deutlich ueber -1,5 dBFS. Ohne Nachregeln
(ein Kodierdurchgang) bleibt er dort, mit encode_fitted darunter.
"""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_voice as mv  # noqa: E402

LOUD_LIMIT = 0.99


class TruePeakFit(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        self.dir = Path(self.td.name)
        self.wav = self.dir / "loud.wav"
        mv.run_ffmpeg(["-f", "lavfi", "-i", "aevalsrc='if(gt(sin(2*PI*700*t)\\,0)\\,0.95\\,-0.95)':d=1:s=24000",
                       "-ac", "1", "-ar", "24000", str(self.wav)])

    def tearDown(self):
        self.td.cleanup()

    def test_ohne_nachregeln_zu_laut(self):
        dest = self.dir / "alt.mp3"
        mv.encode(self.wav, 0.0, dest, LOUD_LIMIT)
        tp = mv.measure_true_peak(dest)
        print(f"ohne Nachregeln: True-Peak {tp} dBFS (Grenze {mv.MAX_TP})")
        self.assertGreater(tp, mv.MAX_TP)

    def test_mit_nachregeln_unter_grenze(self):
        dest = self.dir / "neu.mp3"
        tp, lowered = mv.encode_fitted(self.wav, 0.0, dest, limit=LOUD_LIMIT)
        print(f"mit Nachregeln: True-Peak {tp} dBFS, Pegel um {lowered:.1f} dB gesenkt")
        self.assertLessEqual(tp, mv.MAX_TP)
        self.assertGreater(lowered, 0)
        self.assertEqual(tp, mv.measure_true_peak(dest))

    def test_leiser_clip_bleibt_unveraendert(self):
        dest = self.dir / "leise.mp3"
        tp, lowered = mv.encode_fitted(self.wav, -20.0, dest, limit=LOUD_LIMIT)
        self.assertEqual(lowered, 0.0)
        self.assertLessEqual(tp, mv.MAX_TP)

    def test_abbruch_wenn_grenze_unerreichbar(self):
        dest = self.dir / "x.mp3"
        with self.assertRaises(RuntimeError) as cm:
            mv.encode_fitted(self.wav, 0.0, dest, limit=LOUD_LIMIT, max_tp=-90.0, tries=2)
        self.assertIn("2 Versuchen", str(cm.exception))
        self.assertFalse(dest.exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
