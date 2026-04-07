# ai-tests

Small workspace for **multichannel room / localization-aware correction**: MATLAB code to turn measured impulse responses into **gain, delay, and FIR EQ**, plus a Python helper to **export per-speaker IR WAVs** from Spatial Audio **Calibration Workbench** recordings (driver-center session).

## Layout

| Path | Purpose |
|------|--------|
| **`matlab/`** | MATLAB project (`.prj`), **`src/`** functions, **`examples/`** scripts |
| **`matlab/panner_au/`** | **Level Pan 7.1.4** MATLAB `audioPlugin` + copied `level_pan` core; build **AU** via `generateAudioPlugin` (see **`panner_au/README.txt`**) |
| **`data/calibration/`** | Copy of `calibration_test_hybrid_metadata.json` (hybrid test timing / sweep params) |
| **`data/ir/driver_center/`** | One mono IR WAV per speaker (`L.wav` … `Rtm.wav`), 48 kHz float |
| **`tools/`** | `export_driver_center_ir_wavs.py` — builds the IR WAVs from cache + metadata |
| **`docs/CONVERSATION_CONTEXT.md`** | Longer notes to recover design context from the original chat |

## Prerequisites

- **MATLAB** with Signal Processing Toolbox (for `roomcorrFromIRs`) and **Audio Toolbox** (to validate/build **`matlab/panner_au`** AU).
- **Python 3** with `numpy`, `scipy`, `soundfile` (for the exporter).
- **`spatial-audio-demo`** checkout (default: sibling directory `../spatial-audio-demo` from this repo’s parent `applied/`). Override with **`SPATIAL_AUDIO_DEMO_ROOT`** if needed.

## MATLAB project

1. Open **`matlab/ai-tests.prj`** in MATLAB.
2. See **`matlab/examples/runRoomcorrExample.m`** — lists all 12 speaker IR paths and example `pairGroups` for symmetric channels.
3. Uncomment the `roomcorrFromIRs` call to generate **`gainDb`**, **`delayApplySamples`**, and **`firB`**; optional JSON export via `opts.exportJsonPath`.

## Regenerating IR WAVs (driver center)

Calibration cache on macOS (Flutter workbench):

`~/Library/Caches/com.example.calibrationWorkbench/calibration_workbench_calibration/`

From the **repository root** (`ai-tests/`):

```bash
python3 tools/export_driver_center_ir_wavs.py
```

This reads the averaged driver-center WAV (or multi-take source + averaging), copies metadata into `data/calibration/`, and writes `data/ir/driver_center/*.wav`.

## Design intent

- Corrections are derived from **one listening position** (e.g. driver-center mic).
- **`roomcorrFromIRs`** supports **pair-averaged EQ** in a mid/high “localization” band so L/R and other symmetric pairs are not pulled apart by independent aggressive EQ.

For narrative background and file provenance, read **`docs/CONVERSATION_CONTEXT.md`**.
