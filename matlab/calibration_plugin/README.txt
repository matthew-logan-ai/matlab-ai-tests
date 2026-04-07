Calibration 7.1.4+4 (Calibration714Plugin)
===========================================

16 in / 16 out. Channels 1–12 are **calibrated** (delay + gain + EQ from JSON/.mat).
Channels 13–16 are **hard passthrough**: each output sample equals the input sample;
fractional delay, gain, and biquads are **not** applied. Bypass delay/gain/EQ only
affect channels 1–12.

Narrative context (spatial-audio-demo parity, codegen, tuning): see ../README.md

Extension lanes (why not just “unity” in the MAT?)
--------------------------------------------------
Older designs relied on unity gain / zero delay / no biquads in the .mat for extra
lanes. The plugin now **skips DSP entirely** for channels (NumCalibratedCh+1)..NumCh,
so those lanes cannot drift or pick up state from a bad or legacy .mat.

Where to put calibration data
------------------------------
1. JSON: any path (still 12 speakers). Convert in MATLAB:
     cd to this folder, addpath(pwd), then:
     exportCalibrationMatFromJson('/path/to/your/calibration.json')

   That writes calibration_plugin.mat next to Calibration714Plugin.m (needed for
   validateAudioPlugin / generateAudioPlugin because codegen uses coder.load with
   the constant filename 'calibration_plugin.mat'). The file is padded to NumCh;
   only lanes 1..NumCalibratedCh are read for DSP.

   Older 12-channel .mat files still load; the plugin pads them to NumCh at reset.

2. Optional copy for interactive use without placing .mat in this folder:
     exportCalibrationMatFromJson('cal.json', defaultCalibrationMatPath())
   Create the parent folder if needed (see defaultCalibrationMatPath.m).

Adding or extending channels
----------------------------
Use this checklist so codegen, the .mat layout, and the loader stay consistent.

**A. More total I/O, still only 12 calibrated (more passthrough lanes)**  
1. Increase `NumCh` in `Calibration714Plugin.m` (and `InputChannels` / `OutputChannels`
   in `PluginInterface`).  
2. Resize private buffers that use the second dimension `NumCh` (GainLinear,
   DelayVec, SosStack, NStages, Fd*, SosZiMat).  
3. `exportCalibrationMatFromJson` already uses `NumCh` / `NumCalibratedCh` from the
   class — no literal change if you only bump `NumCh`.  
4. `build_plugin.m` uses `NumCh` for neutral .mat.  
5. `padCalibrationToNumCh` (bottom of `Calibration714Plugin.m`) pads to `nc` = `NumCh`.  
6. Bump `VendorVersion`; consider a new `UniqueId` / `BundleIdentifier` if the host
   should treat the binary as a different plug-in.  
7. Rebuild: `run('build_plugin.m')` or export JSON then `generateAudioPlugin`.

**B. More calibrated lanes (e.g. 14 measured speakers + 2 passthrough)**  
1. Do everything in (A) if `NumCh` changes.  
2. Increase `NumCalibratedCh` in `Calibration714Plugin.m`.  
3. Extend `spatialLoadCalibration.m`: speaker `keys` / `alt`, `kNumCh`, and any
   loops that assume 12. Align with your JSON schema and the C++ loader if you share
   files with spatial-audio-demo.  
4. Re-run `exportCalibrationMatFromJson` with the new JSON layout.  
5. Rebuild the plugin so `coder.load` embeds the new `calibration_plugin.mat`.

Constants live on the class: `Calibration714Plugin.NumCh`, `NumCalibratedCh`. Keep
`spatialLoadCalibration`’s channel count in sync with `NumCalibratedCh` when you add
named speakers.

Workflow
--------
  addpath('.../matlab/calibration_plugin');
  exportCalibrationMatFromJson('your.json');   % writes ./calibration_plugin.mat
  validateAudioPlugin('Calibration714Plugin');
  generateAudioPlugin -au Calibration714Plugin   % or -vst; see Audio Toolbox docs

Note: validateAudioPlugin warns that more than 2 I/O channels are not supported
with -auv3; wide-bus AU/VST behavior depends on host support.

Controls
--------
  Bypass all, Bypass delay, Bypass gain, Bypass EQ — calibrated lanes only (1–12).
