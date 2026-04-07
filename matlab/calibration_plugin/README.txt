Calibration 7.1.4 (Calibration714Plugin)
========================================

Narrative context (spatial-audio-demo parity, codegen, tuning): see ../README.md

Where to put calibration data
------------------------------
1. JSON: any path. Convert in MATLAB:
     cd to this folder, addpath(pwd), then:
     exportCalibrationMatFromJson('/path/to/your/calibration.json')

   That writes calibration_plugin.mat next to Calibration714Plugin.m (needed for
   validateAudioPlugin / generateAudioPlugin because codegen uses coder.load with
   the constant filename 'calibration_plugin.mat').

2. Optional copy for interactive use without placing .mat in this folder:
     exportCalibrationMatFromJson('cal.json', defaultCalibrationMatPath())
   Create the parent folder if needed (see defaultCalibrationMatPath.m).

Workflow
--------
  addpath('/Users/.../matlab/calibration_plugin');
  exportCalibrationMatFromJson('your.json');   % writes ./calibration_plugin.mat
  validateAudioPlugin('Calibration714Plugin');
  generateAudioPlugin -au Calibration714Plugin   % or -vst; see Audio Toolbox docs

Note: validateAudioPlugin warns that more than 2 I/O channels are not supported
with -auv3; 12-channel AU/VST behavior depends on host support.

Controls
--------
  Bypass all, Bypass delay, Bypass gain, Bypass EQ (checkbox parameters).
