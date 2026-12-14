"""The FEL benchmark's controls and comparison logic need no engine or test media."""

import copy
import importlib.util
import json
import os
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
                ref.capture(Path(tmp), Path(tmp), ["DualLayerDolbyVision"])

    def test_capture_uses_project_traits_and_forces_420(self):
        pin = json.loads(Path(SPEC.origin).with_name("UPSTREAM.json").read_text())["engine"]
        project = {"objects": {"engine": {"repositoryURL": pin["url"].removesuffix(".git"),
                                          "traits": list(reversed(pin["required_traits"]))}}}
        with patch.object(ref.subprocess, "check_output", return_value=json.dumps(project)):
            traits = ref.app_traits(pin)
            with self.assertRaisesRegex(ValueError, "traits"):
                ref.app_traits(dict(pin, required_traits=["DualLayerDolbyVision"]))
        with tempfile.TemporaryDirectory() as tmp, patch.object(ref.subprocess, "run") as run:
            (Path(tmp) / "timings.json").write_text("{}")
            with patch.dict(os.environ, AETHER_FEL_CHROMA="444"):
                ref.capture(Path(tmp), Path(tmp), traits)
            args = run.call_args.args[0]
            self.assertEqual(args[args.index("--traits") + 1].split(","), sorted(pin["required_traits"]))
            self.assertIn("--force-resolved-versions", args)
            self.assertEqual(run.call_args.kwargs["env"]["AETHER_FEL_CHROMA"], "420")

    def test_optional_truehd_lock_is_pinned_once_and_drift_fails(self):
        pin = dict(url="https://example.org/LibTrueHD.git", revision="original", version="3.2.0")
        with tempfile.TemporaryDirectory() as tmp:
            engine = Path(tmp)
            lock = engine / "Package.resolved"
            lock.write_text('{"pins":[{"identity":"libdovi"}]}')
            ref.pin_truehd(engine, pin)
            ref.pin_truehd(engine, pin)
            pins = json.loads(lock.read_text())["pins"]
            self.assertEqual([p["identity"] for p in pins], ["libdovi", "libtruehd"])
            self.assertEqual(pins[1]["state"], {"revision": "original", "version": "3.2.0"})
            with self.assertRaisesRegex(ValueError, "LibTrueHD"):
                ref.pin_truehd(engine, dict(pin, revision="other"))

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

    def test_losing_a_highlight_level_fails_even_with_identical_error_counts(self):
        baseline = json.loads(Path(__file__).with_name("fel-reference-7.78.0.json").read_text())
        results = copy.deepcopy(baseline["results"])
        results["gray2"]["annexb_luma"]["highlight"]["levels"] -= 1
        self.assertEqual(list(ref.regressions(results, baseline)),
                         ["gray2 annexb_luma highlight levels fell from 264 to 263"])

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
