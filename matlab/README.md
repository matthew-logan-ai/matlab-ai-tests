# MATLAB audio plugins (Applied)

This folder holds **MATLAB Audio Toolbox** `audioPlugin` projects used alongside the **spatial-audio-demo** C++ stack. The intent is to mirror the same DSP or routing behavior in MATLAB for validation, prototyping, and AU/VST builds.

## What lives here

| Folder | Plugin | Role |
|--------|--------|------|
| [`calibration_plugin/`](calibration_plugin/) | `Calibration714Plugin` | **16 in → 16 out:** channels 1–12 get **delay → gain → peaking EQ** from JSON/.mat; channels 13–16 are **hard passthrough** (DSP skipped, not just “unity” in the MAT). See [`calibration_plugin/README.txt`](calibration_plugin/README.txt) for adding channels. |
| [`panner_au/`](panner_au/) | `LevelPan714Plugin` | Mono → 7.1.4-style 12-channel panning (SMPTE layout). |

Supporting MATLAB code (e.g. room correction helpers) may live under [`src/`](src/) and [`examples/`](examples/).

---

## Building plugins (overview)

Requirements (typical): **MATLAB** with **Audio Toolbox**, **MATLAB Coder** (for generated plugin binaries), macOS **Xcode Command Line Tools** for AU builds.

1. `cd` into the plugin folder (or `addpath` to it).
2. Run **`validateAudioPlugin('YourPluginClass')`** to run the test bench and codegen checks.
3. Run **`generateAudioPlugin`** with the target you want (see each plugin’s notes).

Install on macOS (Audio Unit):

```bash
cp -R YourPlugin.component ~/Library/Audio/Plug-Ins/Components/
```

**Multi-channel plugins:** `validateAudioPlugin` may warn that **AUv3** (`-auv3`) is aimed at stereo I/O. These projects usually build with **`-au`** (Audio Unit v2 style bundle). Whether a host exposes the full bus width (12 for the panner, 16 for calibration) depends on the host.

---

## Calibration plugin: context, tuning, and codegen

Full quick reference: [`calibration_plugin/README.txt`](calibration_plugin/README.txt).

### Why a `.mat` file (not JSON inside the plugin)

The calibration is produced from a **JSON** file in the same way the C++ **`calibration_loader`** parses and normalizes data (delays, gains, 1/3-octave smoothing, RBJ peaking SOS, stability checks). MATLAB implements that in **`spatialLoadCalibration.m`** and related helpers.

For **`generateAudioPlugin` / MEX codegen**, MATLAB Coder requires that **`load`** use a **compile-time constant** filename. A path from `fullfile(home, ...)` is **not** constant, so the plugin uses:

- **In MATLAB (interactive / test bench):** `load` from `defaultCalibrationMatPath()` if that file exists, else `calibration_plugin.mat` in the **current working directory**.
- **In generated code:** **`coder.load('calibration_plugin.mat', ...)`** — the file must be named exactly that and be present **next to the plugin sources when you build** (MathWorks bundles it for the target as appropriate).

So the workflow is: **JSON → offline export → `calibration_plugin.mat` → build.**

### Where to put calibration data

1. **JSON:** keep anywhere; it is only an input to export.
2. **For building the AU/VST:** after export, ensure **`calibration_plugin.mat`** sits in **`calibration_plugin/`** next to **`Calibration714Plugin.m`** (default output of `exportCalibrationMatFromJson` with one argument).
3. **Optional (MATLAB-only convenience):** copy or export to the path returned by **`defaultCalibrationMatPath()`** (see `defaultCalibrationMatPath.m`) so Test Bench can load without relying on `pwd`.

### Tuning and A/B

In the host or Audio Test Bench, use the plugin parameters:

- **Bypass all** — unity path (no calibration).
- **Bypass delay** / **Bypass gain** / **Bypass EQ** — isolate each stage (EQ bypass uses a short smooth crossfade similar in spirit to the demo’s biquad enable ramp).

To change the underlying calibration, edit the source JSON and re-run **`exportCalibrationMatFromJson`**, then **rebuild** the plugin so codegen picks up the new **`calibration_plugin.mat`**.

### Build script

**[`calibration_plugin/build_plugin.m`](calibration_plugin/build_plugin.m)** — if **`calibration_plugin.mat`** is missing, writes a **neutral 16-channel** calibration so codegen can run; then **`generateAudioPlugin -au Calibration714Plugin`**. Output bundle: **`calibration_plugin/Calibration714Plugin.component`**. Plugin id **`CF16`** / bundle **`com.applied.calibration714x16`** avoids colliding with an older 12-channel build.

From a shell:

```bash
matlab -batch "run('/path/to/matlab/calibration_plugin/build_plugin.m')"
```

Replace `/path/to/matlab` with the actual path to this `matlab` directory on your machine.

### VST

You can add **`-vst`** (or a second `generateAudioPlugin` invocation) per [Audio Toolbox documentation](https://www.mathworks.com/help/audio/ug/generateaudioplugin.html); the same **`calibration_plugin.mat`** rule applies.

---

## Panner plugin

See [`panner_au/README.txt`](panner_au/README.txt). That project uses **`-outdir ./build_au`** so the `.component` lands under **`panner_au/build_au/`**; the calibration plugin currently emits the bundle **in the same folder as the `.m` file**.

---

## MATLAB project file

**`ai-tests.prj`** is the MATLAB project for this tree; open it in MATLAB if you prefer project-relative paths and shortcuts.
