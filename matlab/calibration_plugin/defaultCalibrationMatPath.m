function p = defaultCalibrationMatPath()
%DEFAULTCALIBRATIONMATPATH Plugin loads this MAT (codegen-safe). Build with exportCalibrationMatFromJson.

    p = fullfile(getenv('HOME'), 'Library', 'Application Support', 'AppliedSpatialAudio', 'calibration_plugin.mat');
end
