# Conversation context (recovery notes)

This document captures the main decisions, file locations, and workflow from the chat that set up this repository. Use it to restore context without rereading the full thread.

## Environment

- **Workspace:** `ai-tests` under `applied/matlab/` (path may vary on your machine).
- **MATLAB:** R2025b available; **user-matlab** MCP can run `evaluate_matlab_code`, `detect_matlab_toolboxes`, etc.
- **Related repo:** `spatial-audio-demo` (sibling under `applied/`) — calibration workbench scripts live in `tools/calibration_workbench/calibration_script/`.

## What was built (MATLAB)

- **`matlab/ai-tests.prj`** — MATLAB project file (open this from the MATLAB desktop).
- **`matlab/src/roomcorrFromIRs.m`** — From per-speaker IR WAVs, estimates:
  - **`delayDetectSamples`** / **`delayApplySamples`** (align to latest arrival),
  - **`gainDb`** (mean level vs target in a localization band, default 300–8000 Hz),
  - **`firB`** — minimum-phase FIR EQ taps (smoothed magnitude correction, boost/cut limits),
  - optional **`pairGroups`** to average EQ in the localization band between L/R-style pairs for imaging.
- Suggested runtime order in the playback engine: **gain → FIR → integer delay**.
- **Requires:** Signal Processing Toolbox (`bandpass`, `tukeywin`, etc.).

## Playback / correction goals (from discussion)

- **Room:** 7.1.4-style layout; **priority is localization** at the primary listening seat, not independent “make every channel flat.”
- **Signal path (user):** Mac or Fuchsia (VIM3) → USB → **MOTU 16A** → 7 bed ADAMs + sub + 4 height ADAMs.
- **App:** In-house; user can insert DSP before the interface. MATLAB is for **offline** measurement analysis and coefficient generation, not real-time playback.

## Spatial-audio-demo calibration → IR WAVs

- **Cache (macOS):**  
  `~/Library/Caches/com.example.calibrationWorkbench/calibration_workbench_calibration/`
- Recordings are **mono** (one mic); the hybrid test is **time-multiplexed** per speaker. Indices and sweep parameters come from **`calibration_test_hybrid_metadata.json`** (also copied into this repo under `data/calibration/`).
- **Driver-center** session used: `calibration_driver_center_2026-03-27_07-50-59.wav` (4 takes) and **`calibration_driver_center_averaged_2026-03-27_07-50-59.wav`** (mean of takes, same idea as `average_calibration_takes.py` in the spatial-audio-demo repo).
- **`tools/export_driver_center_ir_wavs.py`** deconvolves each speaker’s **ESS sweep segment** with the same inverse sweep as `analyze_recordings.py` / `extract_impulse_response_ess`, and writes **12 mono float WAVs** (48k samples @ 48 kHz) under **`data/ir/driver_center/`** (`L`, `R`, `C`, `LFE`, `Ls`, `Rs`, `Lrs`, `Rrs`, `Ltf`, `Rtf`, `Ltm`, `Rtm`).
- If `spatial-audio-demo` is not at `../../spatial-audio-demo` relative to this repo, set **`SPATIAL_AUDIO_DEMO_ROOT`** before running the exporter.

## Folder layout (after reorganization)

```
ai-tests/
  README.md
  docs/
    CONVERSATION_CONTEXT.md    ← this file
  matlab/
    ai-tests.prj
    resources/project/         ← MATLAB project metadata
    src/roomcorrFromIRs.m
    examples/runRoomcorrExample.m
  data/
    calibration/calibration_test_hybrid_metadata.json
    ir/driver_center/*.wav      ← per-speaker IRs (regenerate via tools/)
  tools/
    export_driver_center_ir_wavs.py
```

## Prior chat reference (Cursor)

Spatial-audio-demo calibration details and cache paths were summarized in a prior thread cited as: [Driver-center calibration cache](8e74de16-92bd-417b-8415-77136ccea651) (Cursor agent transcript UUID).

---

## Recovered context: [Driver-center calibration cache](8e74de16-92bd-417b-8415-77136ccea651)

The following restores the substance of the **spatial-audio-demo / calibration workbench** thread (same UUID as above). Full verbatim history lives in the Cursor agent transcript JSONL for that id.

### Thread topics (chronological sketch)

1. **`trim_engine.cc` loopback delay** — Where buffer/latency is set, what MOTU 16A might show, what the returned delay means, start/stop timing variability.
2. **Sweep vs impulse for loopback** — Accuracy discussion; other residual error sources; fixed hardware buffer assumption; realistic accuracy vs “¼ inch at 5 mic positions.”
3. **`speaker_measurement_error_analysis.md`** — Requested write-up of error analysis (created under `tools/calibration_workbench/calibration_script/docs/` in the spatial-audio-demo repo).
4. **Loopback code changes** — Add **1024-sample silence** before the test signal and fold it into delay math; ideas to reduce run-to-run loopback spread.
5. **Session persistence** — Where Flutter/workbench state is saved; `calibration_workbench_session.json` under Application Support; cache directory for WAV/JSON pairs.
6. **Paths** — Correct bundle id folder: **`~/Library/Application Support/com.example.calibrationWorkbench`** (name is easy to truncate). Session JSON had **syntax issues** (trailing comma, missing comma) that would break strict `jsonDecode` until fixed.
7. **Cache inventory** — **`~/Library/Caches/com.example.calibrationWorkbench/calibration_workbench_calibration/`** holds paired `calibration_<position>_<timestamp>.json` + `.wav`; positions included `listener_center`, `driver_center`, `passenger_center`, `forward_*`, `left_*`; large multi-take WAVs ~58 MB; `calibration_test_hybrid_metadata.json` for hybrid timing.
8. **Driver-center averaging** — Average **4 passes** with `average_calibration_takes.py` (same as workbench: `total_duration_s` → samples per take, mean across takes); output **`calibration_driver_center_averaged_2026-03-27_07-50-59.wav`** next to the source. **S/N** discussion: coherent averaging improves uncorrelated noise ~6 dB for 4 passes; figures on the order of **~14–21 dB** (depending on definition) were computed on that material.
9. **MLS vs sweep for 5 ms / LF EQ** — Tradeoffs discussed on the averaged file (sweep often preferred for pre-echo / LF when comparing to MLS in that pipeline).
10. **Speaker position solve** — Mirroring the app: `solve_speaker_positions.py` uses **five** mic layouts (`listener_center`, `left_24_inches`, `left_64_inches`, `forward_24_inches`, `forward_41_5_inches` **or** `forward_45_inches`); **not** `driver_center` / `passenger_center` for the solver. Outputs written under user `Documents/` with dated JSON.
11. **Center (`C`) delay tables** — Delays in JSON are **relative to a reference speaker** (`delay_reference`, e.g. `Ltm`); **absolute** center delay samples = `speakers.C.delay.samples + normalization.delay_reference_samples`. Converting to distance with \(c \approx 343\) m/s shows **very large equivalent paths** (~9–10 m) — interpreted as mostly **electronic + buffer delay**, not geometric speaker-to-mic distance.
12. **Geometry** — `calibration_positions.json` includes mic positions and `center_speaker`; can define nominal geometric delay targets vs measured.

### Technical anchors from the loopback discussion (`trim_engine`)

- **Buffer size:** `ConfigureDevice` sets **48 kHz sample rate** only; does **not** set CoreAudio buffer size. **`kBufferFrames = 8192` in `trim_engine.h` is unused** in the traced code.
- **Reported delay:** `FirstPeakSampleIndex` — first sample with **|x| ≥ 0.1** in the recorded buffer (integer sample index, no subsample fit).
- **Contributors:** Full input path + **50 ms speaker crossfade** when coming from mute (`kFadeSamples = 2400` at 48 kHz) can delay onset well above raw converter latency; **200 ms wall-clock sleep** is not locked to audio time.
- **Mitigations discussed:** Correlation / sweep-based delay, align capture to stimulus in the audio domain, read actual buffer size from CoreAudio/MOTU, robust peak detection vs fixed threshold.

### Artifacts in spatial-audio-demo repo

- **Error analysis doc:** `tools/calibration_workbench/calibration_script/docs/speaker_measurement_error_analysis.md`
- **Averaging:** `tools/calibration_workbench/calibration_script/average_calibration_takes.py`
- **Analyze recordings:** `analyze_recordings.py` (mono mic, time windows per speaker from metadata)
- **Session default path (code):** `tools/calibration_workbench/app/lib/workbench_session.dart` → `defaultSessionAbsolutePath()` → Application Support JSON name

---

## Quick commands (ai-tests)

```bash
# Regenerate driver-center IR WAVs into data/ir/driver_center/
python3 tools/export_driver_center_ir_wavs.py
```

In MATLAB: open **`matlab/ai-tests.prj`**, then run or adapt **`matlab/examples/runRoomcorrExample.m`** (uncomment the `roomcorrFromIRs` line after adding paths).
