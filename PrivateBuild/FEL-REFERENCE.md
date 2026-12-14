# Profile 7 FEL reference frames

**Keep the default bilinear luma filter.** On these five patterns it matched more luma samples
exactly and had a smaller worst error. Annex B lowered mean absolute error on the RGB and
near-black patterns, and reduced the total number of errors greater than one code. Neither
filter wins every measure. Both use the same Annex B chroma path.

## AetherEngine 7.78.0 on Apple M6

The table covers 41,472,000 luma samples across five 4K pictures. Errors are in 12-bit codes.
The base-only control shows how much of the signal depends on the enhancement layer.

| Luma path | Exact | Errors > 1 | Mean absolute error | Worst error |
| --- | ---: | ---: | ---: | ---: |
| Base only | 32.594% | 24,368,313 | 28.56689 | 511 |
| Bilinear (default) | 98.748% | 324,846 | 0.06958 | 90 |
| Annex B | 97.331% | 248,589 | 0.06367 | 163 |

| Pattern | Bilinear mismatches | Annex B mismatches | Bilinear mean error (absolute) | Annex B mean error (absolute) |
| --- | ---: | ---: | ---: | ---: |
| Gray | 127,293 | 264,413 | 0.10601 | 0.13882 |
| RGB | 164,930 | 431,210 | 0.15120 | 0.10571 |
| Near black | 152,707 | 335,996 | 0.08103 | 0.06360 |
| Gray steps | 29,924 | 30,762 | 0.00386 | 0.00419 |
| Color steps | 44,194 | 44,620 | 0.00580 | 0.00603 |

**Highlight detail.** On the center row of the gray pattern's highlight ramp
(`gray2`, zero-based y = 1890, x = 1920–3839), the base layer is flat. Bilinear recovered all
264 levels from 3156 to 3419 and matched every sample. Annex B recovered all 264 levels but
differed at 170 of 1,920 positions. The benchmark scores this strip separately.

**Chroma.** Each chroma plane has 10,368,000 samples. With either luma filter, Cb matched
97.687% exactly (mean absolute error 0.09144, maximum 56) and Cr matched 97.790%
(mean absolute error 0.11277, maximum 57).

**GPU time.** The table shows the per-pattern medians in milliseconds for two runs with
all five app traits. The first overlapped app checks. The repeat ran after those checks
finished. The engine always measures bilinear first. Timing varies enough that the faster
filter can change for an individual pattern. For example, Annex B was faster on RGB in the
first run. These Debug measurements cannot predict an Apple TV frame budget.

| Pattern | Bilinear, first | Bilinear, repeat | Annex B, first | Annex B, repeat |
| --- | ---: | ---: | ---: | ---: |
| Gray | 1.62 | 0.86 | 2.35 | 1.65 |
| RGB | 2.37 | 1.31 | 2.09 | 1.78 |
| Near black | 2.27 | 1.10 | 2.59 | 1.72 |
| Gray steps | 1.81 | 0.90 | 2.25 | 1.84 |
| Color steps | 1.55 | 1.05 | 2.34 | 1.73 |
| Median | 1.81 | 1.05 | 2.34 | 1.73 |
| Range | 1.55–2.37 | 0.86–1.31 | 2.09–2.59 | 1.65–1.84 |

The original runs below enabled only `DualLayerDolbyVision`. Each cell gives the median
and range across the five patterns in milliseconds. Other builds were running, and these
times cannot isolate the precision patch's cost.

| Engine | Bilinear | Annex B |
| --- | ---: | ---: |
| 7.78.0, first run | 1.34 (0.79–1.76) | 2.63 (1.72–7.07) |
| 7.78.0, repeat | 1.76 (1.74–1.77) | 4.04 (2.68–4.40) |
| 7.61.0 | 1.77 (1.75–1.77) | 4.35 (3.31–4.38) |
| 7.61.0 with PR #1 | 2.42 (1.14–2.73) | 3.01 (2.20–3.72) |

All ten frame hashes from the original 7.78.0 baseline matched in both five-trait runs.
Every recorded sample error and highlight level count also matched.

**Precision patch.** Both filters produced byte-identical raw YUV frames on stock 7.61.0,
7.61.0 with PR #1, and stock 7.78.0. All ten corresponding SHA-256 hashes matched.
That is useful regression coverage for these inputs. The simple mapping leaves the more
difficult MMR rounding cases untested.

Measured on macOS 27.2 with Xcode 27.1, FFmpeg 9.1, dovi_tool 2.3.4 and NumPy 2.5.5.
The pinned engine revision was `be269bb8ce92bd983bb9210636accbbc88060b70`.

## Reproduce the comparison

Use a Mac with Metal, Xcode, Python 3 with NumPy, Git, FFmpeg and dovi_tool. The download
command uses GitHub CLI. Run from the Reference Player checkout.

```sh
bench=$(mktemp -d)
gh release download set2 -R djnice/fel12bit -p P7_FEL_12bit_set2.zip -D "$bench"
patterns="$bench/P7_FEL_12bit_set2.zip"
python3 PrivateBuild/fel_reference.py "$patterns" \
  --compare PrivateBuild/tests/fel-reference-7.78.0.json > "$bench/current.json"
```

The script verifies the archive SHA-256 before decoding. It checks the engine traits in
`PrivateBuild/UPSTREAM.json` against the Xcode project and records them in the output.
It clones the engine tag into a temporary directory, checks the revision, and runs
`DoviGpuCaptureTests` with all five traits. If the engine's standalone lock omits the
optional LibTrueHD dependency, the script adds the selected manifest's pin to the temporary
lock before running SwiftPM with locked versions. It forces `AETHER_FEL_CHROMA=420` for
the test process so shell experiments with other chroma formats cannot affect the capture.
The app and its dependency lock stay unchanged.
Use only trusted pin files and patches, since the benchmark builds and runs the code they select.

Use the same command after a pin update. The checked-in baseline holds the 7.78.0 error
counts, hashes and traits. You can also pass a previous JSON run to `--compare`. A missing
or different trait list requires a fresh baseline after review. Always redirect the
new output to a different file. The script writes JSON even when a metric regresses.

The comparison fails if the base-only control changes. For each pattern and filter it checks
each plane and the gray highlight strip separately. An increase in mismatches, errors over one
code, sum of absolute errors or worst error fails the comparison. Losing a distinct highlight
level also fails, even with unchanged error counts. Review each tradeoff before
accepting a new baseline. Times and frame hashes are diagnostic only.

### Reproduce the precision experiment

[PR #1](https://github.com/rohanpandula/reference-player/pull/1) targets 7.61.0. Use its own
pin for both runs. The shader patch doesn't apply cleanly to 7.78.0.

```sh
git fetch origin refs/pull/1/head
pr=1ad372cd52d2b15b0617712ef9e13dbd39c790b4
git show "${pr}:PrivateBuild/UPSTREAM.json" > "$bench/old.json"
git show "${pr}:PrivateBuild/engine-patches/0001-fel-accuracy.patch" > "$bench/accuracy.patch"
python3 PrivateBuild/fel_reference.py "$patterns" --pins "$bench/old.json" > "$bench/before.json"
python3 PrivateBuild/fel_reference.py "$patterns" --pins "$bench/old.json" \
  --patch "$bench/accuracy.patch" --compare "$bench/before.json" > "$bench/after.json"
```

## What the numbers cover

- Decode only the first frame of each static pattern. Demux the base and enhancement layers
  and extract the same frame's RPU. Feed the 3840×2160 and 1920×1080 10-bit planes and RPU to
  the engine's Metal composer. The control is the base layer multiplied by four.
- Compare raw 12-bit Y, Cb and Cr **before dithering** with the lossless YUV 4:2:0 references.
  The published frames include filtered edges. The ideal bar values in the CSV files alone
  would miss those edges. The separate IPT 4:2:2 files describe a later stage.
- The RPU uses identity mapping and a linear residual. These patterns exercise resampling
  and enhancement detail. They cannot distinguish complex polynomial or MMR predictions,
  mapping reuse, moving-frame synchronization, decoder throughput, or HDMI output.
- The benchmark uses the synchronous Debug capture path. Each time is the median of 21 GPU
  command buffers after one warm-up per pattern and variant. Treat the times as local
  diagnostics. Use [device logs](../.github/README.md#fel-on-real-hardware) for playback budgets.

The [Suisui research](https://github.com/JinbeiStudio/jinbeistudio-suisui/tree/ef2c793c2b211874dc69da8573d510ac9ec63512/research/cb1)
suggested comparing reconstructed frames against published patterns. Test videos and reference
frames © 2026 [djnice](https://github.com/djnice/fel12bit), [Set 2](https://github.com/djnice/fel12bit/releases/tag/set2),
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The tables summarize decoded samples.
No third-party media or player code is bundled.
