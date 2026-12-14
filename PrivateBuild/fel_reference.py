#!/usr/bin/env python3
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
"""Compare AetherEngine's pre-dither Metal output with djnice's Set 2 reference frames."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

try:
    import numpy as np
except ImportError:  # Keep the normal fork checks independent of the offline bench.
    np = None

SET2 = "e71d249516e2e3d3c28df3cd2e24bc37c49b0edf417c9f659d802b224eff3975"
PATTERNS = ("gray2", "rgb", "dark", "steps", "steps_color")
VARIANTS = ("prod", "annexb_luma")
WIDTH, HEIGHT = 3840, 2160


def run(folder, *args):
    subprocess.run(args, cwd=folder, check=True, stdout=subprocess.DEVNULL)


def prepare(archive, root):
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SET2:
        raise ValueError("Expected P7_FEL_12bit_set2.zip from djnice/fel12bit release set2")
    entries = []
    with zipfile.ZipFile(archive) as source:
        for name in PATTERNS:
            folder = root / name
            folder.mkdir()
            prefix = f"P7_FEL_12bit_set2/P7_FEL_12bit_{name}"
            (folder / "input.mkv").write_bytes(source.read(prefix + ".mkv"))
            (folder / "reference.mkv").write_bytes(source.read(prefix + "_reference_YUV420p12_lossless.mkv"))
            # Each static pattern repeats. Keep the first IDR and its own RPU together.
            run(folder, "ffmpeg", "-v", "error", "-i", "input.mkv", "-map", "0:v:0", "-frames:v", "1",
                "-c:v", "copy", "-bsf:v", "hevc_mp4toannexb", "-f", "hevc", "frame.hevc")
            run(folder, "dovi_tool", "demux", "frame.hevc", "-b", "bl.hevc", "-e", "el.hevc")
            run(folder, "dovi_tool", "extract-rpu", "frame.hevc", "-o", "rpu.bin")
            rpu = (folder / "rpu.bin").read_bytes()
            start = b"\x00\x00\x00\x01"
            if not rpu.startswith(start + b"\x19") or rpu.count(start) != 1:
                raise ValueError(f"{name}: expected exactly one RPU")
            (folder / "rpu_0.bin").write_bytes(rpu[len(start):])
            for video, depth, scale in (("bl.hevc", 10, 1), ("el.hevc", 10, 2), ("reference.mkv", 12, 1)):
                output = Path(video).stem + ".yuv"
                run(folder, "ffmpeg", "-v", "error", "-xerror", "-i", video, "-frames:v", "1",
                    "-pix_fmt", f"+yuv420p{depth}le", "-f", "rawvideo", output)
                if (folder / output).stat().st_size != WIDTH * HEIGHT * 3 // scale**2:
                    raise ValueError(f"{name}: wrong frame size for {video}")
            entries.append(dict(name=name, width=WIDTH, height=HEIGHT,
                                elWidth=WIDTH // 2, elHeight=HEIGHT // 2, frames=1))
    (root / "manifest.json").write_text(json.dumps(entries))


def app_traits(pin):
    project = Path(__file__).resolve().parents[1] / "Rivulet.xcodeproj/project.pbxproj"
    objects = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", project]))["objects"]
    matches = [obj.get("traits", []) for obj in objects.values()
               if obj.get("repositoryURL", "").removesuffix(".git") == pin["url"].removesuffix(".git")]
    traits = sorted(pin["required_traits"])
    if len(matches) != 1 or sorted(matches[0]) != traits or "DualLayerDolbyVision" not in traits:
        raise ValueError("Engine traits must match the Xcode project and include DualLayerDolbyVision")
    return traits


def pin_truehd(engine, pin):
    # The engine's standalone lock can omit this optional package. Only edit the disposable clone.
    path = engine / "Package.resolved"
    lock = json.loads(path.read_text())
    state = dict(revision=pin["revision"], version=pin["version"])
    for package in lock["pins"]:
        if package["identity"] == "libtruehd":
            if package["state"] != state or package["location"].removesuffix(".git") != pin["url"].removesuffix(".git"):
                raise ValueError("Engine LibTrueHD lock differs from the selected pin")
            return
    lock["pins"].append(dict(identity="libtruehd", kind="remoteSourceControl",
                             location=pin["url"].removesuffix(".git"), state=state))
    path.write_text(json.dumps(lock, indent=2) + "\n")


def capture(engine, root, traits):
    env = dict(os.environ, AETHER_GPU_CAPTURE_DIR=str(root), AETHER_FEL_CHROMA="420",
               AETHER_GPU_CAPTURE_VARIANTS=",".join(VARIANTS), AETHER_GPU_CAPTURE_REPS="21")
    subprocess.run(["swift", "test", "--jobs", "4", "--force-resolved-versions", "--traits", ",".join(traits),
                    "--filter", "DoviGpuCaptureTests"], cwd=engine, env=env, check=True, stdout=sys.stderr)
    if not (root / "timings.json").exists():
        raise ValueError("GPU capture did not run. Check Metal availability and DoviGpuCaptureTests.")


def planes(path, depth, width=WIDTH, height=HEIGHT):
    words = np.fromfile(path, dtype="<u2")
    size = width * height
    if path.stat().st_size != size * 3 or words.max() >= 1 << depth:
        raise ValueError(f"Invalid {depth}-bit planar frame: {path}")
    # Widen before subtraction so that darker pixels have negative errors.
    return np.split(words.astype(np.int32), [size, size + size // 4])


def score(actual, expected):
    error = np.abs(actual - expected)
    return dict(samples=int(error.size), mismatches=int(np.count_nonzero(error)),
                over_one=int(np.count_nonzero(error > 1)), absolute_error=int(error.sum()),
                maximum=int(error.max()))


def measure(root):
    timings = json.loads((root / "timings.json").read_text())
    results = {}
    for name in PATTERNS:
        folder = root / name
        reference = planes(folder / "reference.yuv", 12)
        variants = {"base": [4 * p for p in planes(folder / "bl.yuv", 10)]}
        for variant in VARIANTS:
            variants[variant] = planes(folder / f"gpu_{variant}_0.u16", 12)
        results[name] = {}
        for variant, frame in variants.items():
            row = {label: score(actual, expected)
                   for label, actual, expected in zip(("Y", "Cb", "Cr"), frame, reference)}
            if name == "gray2":
                # Middle of band D's highlight ramp. All detail here is in the enhancement layer.
                strip = slice(1890 * WIDTH + 1920, 1891 * WIDTH)
                row["highlight"] = score(frame[0][strip], reference[0][strip])
                row["highlight"]["levels"] = int(np.unique(frame[0][strip]).size)
            if variant != "base":
                row["median_gpu_ms"] = timings[name][variant][0]
                row["sha256"] = hashlib.sha256((folder / f"gpu_{variant}_0.u16").read_bytes()).hexdigest()
            results[name][variant] = row
    return results


def regressions(results, previous):
    """Compare like for like. Never hide a chroma regression in a luma average."""
    if previous["archive"] != SET2:
        raise ValueError("Baseline uses a different reference set")
    for name in PATTERNS:
        new, old = results[name], previous["results"][name]
        if new["base"] != old["base"]:
            raise ValueError(f"{name}: base-only control changed")
        for variant in VARIANTS:
            for plane in new["base"]:
                now, then = new[variant][plane], old[variant][plane]
                if now["samples"] != then["samples"]:
                    raise ValueError(f"{name}: sample count changed")
                if plane == "highlight" and now["levels"] < then["levels"]:
                    yield f"{name} {variant} highlight levels fell from {then['levels']} to {now['levels']}"
                for key in ("mismatches", "over_one", "absolute_error", "maximum"):
                    if now[key] > then[key]:
                        yield f"{name} {variant} {plane} {key} increased from {then[key]} to {now[key]}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="P7_FEL_12bit_set2.zip")
    parser.add_argument("--pins", type=Path, default=Path(__file__).with_name("UPSTREAM.json"),
                        help="Reference Player UPSTREAM.json to benchmark")
    parser.add_argument("--patch", type=Path, help="trusted local engine patch to test in the temporary clone")
    parser.add_argument("--compare", type=Path, help="fail on any increase in error versus a previous JSON run")
    args = parser.parse_args()
    if np is None:
        parser.error("NumPy is required for frame comparison")
    previous = json.loads(args.compare.read_text()) if args.compare else None
    pins = json.loads(args.pins.read_text())
    pin = pins["engine"]
    traits = app_traits(pin)
    if previous is not None and previous.get("traits") != traits:
        parser.error("Baseline engine traits differ or are missing. Review the configuration before comparing.")
    with tempfile.TemporaryDirectory(prefix="fel-reference-") as tmp:
        root = Path(tmp)
        prepare(args.archive, root)
        engine = root / "engine"
        run(root, "git", "clone", "-q", "--depth", "1", "--branch", pin["version"], pin["url"], engine)
        revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=engine, text=True).strip()
        if revision != pin["revision"]:
            raise ValueError(f"Engine tag resolved to {revision}, expected {pin['revision']}")
        patch = None
        if args.patch:
            patch = args.patch.read_bytes()
            if not patch:
                parser.error("The patch is empty")
            subprocess.run(["git", "apply", "-"], input=patch, cwd=engine, check=True)
        if "TrueHDObjectAudio" in traits:
            pin_truehd(engine, pins["truehd"])
        capture(engine, root, traits)
        results = measure(root)
        print(json.dumps(dict(engine=revision, archive=SET2, traits=traits,
                              patch=hashlib.sha256(patch).hexdigest() if patch else None,
                              results=results), indent=2))
        if previous is not None:
            failures = list(regressions(results, previous))
            if failures:
                sys.exit("\n".join(failures))


if __name__ == "__main__":
    main()
