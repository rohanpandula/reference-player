"""The FEL benchmark's controls and comparison logic need no engine or test media."""

import copy
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("fel_reference", Path(__file__).resolve().parents[1] / "fel_reference.py")
ref = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ref)


class FelReferenceTests(unittest.TestCase):
    def test_wrong_archive_refused_before_decoding(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "pattern.zip"
            path.write_bytes(b"wrong set")
            with self.assertRaisesRegex(ValueError, "set2"):
                ref.prepare(path, Path(tmp))

    def test_skipped_metal_test_is_not_a_success(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(ref.subprocess, "run"):
            with self.assertRaisesRegex(ValueError, "GPU capture did not run"):
                ref.capture(Path(tmp), Path(tmp))

    @unittest.skipUnless(importlib.util.find_spec("numpy"), "optional NumPy dependency for the offline benchmark")
    def test_planar_420_signed_error_and_bit_depth(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "frame"
            path.write_bytes(struct.pack("<6H", 0, 1, 4095, 3, 1024, 2048))
            y, cb, cr = ref.planes(path, 12, 2, 2)
            self.assertEqual([cb.item(), cr.item()], [1024, 2048])
            self.assertEqual(ref.score(y, [2, 0, 4095, 0]),
                             dict(samples=4, mismatches=3, over_one=2, absolute_error=6, maximum=3))
            with self.assertRaises(ValueError):
                ref.planes(path, 10, 2, 2)
            path.write_bytes(path.read_bytes()[:-1])
            with self.assertRaises(ValueError):
                ref.planes(path, 12, 2, 2)

    def test_regression_is_per_pattern_variant_and_plane(self):
        path = Path(__file__).with_name("fel-reference-7.78.0.json")
        baseline = json.loads(path.read_text())
        results = copy.deepcopy(baseline["results"])
        results["rgb"]["prod"]["median_gpu_ms"] = 80
        results["rgb"]["prod"]["Y"]["mismatches"] -= 1
        self.assertEqual(list(ref.regressions(results, baseline)), [])
        results["rgb"]["prod"]["Cr"]["maximum"] += 1
        results["gray2"]["prod"]["highlight"]["over_one"] += 1
        failures = list(ref.regressions(results, baseline))
        self.assertEqual(len(failures), 2)
        self.assertTrue(any(s.startswith("rgb prod Cr maximum increased") for s in failures))
        self.assertIn("gray2 prod highlight over_one increased from 0 to 1", failures)
        results["dark"]["base"]["Cb"]["maximum"] += 1
        with self.assertRaisesRegex(ValueError, "base-only control"):
            list(ref.regressions(results, baseline))
