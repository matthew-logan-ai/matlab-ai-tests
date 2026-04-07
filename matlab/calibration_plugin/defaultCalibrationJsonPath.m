function p = defaultCalibrationJsonPath()
%DEFAULTCALIBRATIONJSONPATH Fixed path the Calibration714 plugin loads on reset.
%
%   Put your exported calibration JSON here (same schema as Calibration Workbench v2).

    p = fullfile(getenv('HOME'), 'Library', 'Application Support', 'AppliedSpatialAudio', 'calibration.json');
end
