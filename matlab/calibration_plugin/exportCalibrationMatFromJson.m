function exportCalibrationMatFromJson(jsonPath, matPath)
%EXPORTCALIBRATIONMATFROMJSON Convert calibration JSON to .mat for Calibration714Plugin (run in MATLAB).
%
%   Fills lanes 1..NumCalibratedCh from JSON (12 speakers today). Remaining lanes
%   are unity/zero/no SOS for .mat shape; the plugin ignores them (hard passthrough).
%
%   Default output: calibration_plugin.mat in this folder (required for generateAudioPlugin / coder.load).
%   Optional second argument copies or writes elsewhere, e.g. defaultCalibrationMatPath() for Test Bench.
%
%   Examples:
%     exportCalibrationMatFromJson('my.json')
%     exportCalibrationMatFromJson('my.json', defaultCalibrationMatPath())

    cal = spatialLoadCalibration(jsonPath);
    if ~cal.ok
        error("%s", cal.message);
    end
    kCal = double(Calibration714Plugin.NumCalibratedCh);
    kOut = double(Calibration714Plugin.NumCh);
    delaySamples = [cal.delaySamples; zeros(kOut - kCal, 1, 'single')];
    gainLinear = [cal.gainLinear; ones(kOut - kCal, 1, 'single')];
    sosStack = zeros(11, 6, kOut, 'single');
    nB = zeros(kOut, 1, 'uint32');
    for c = 1:kCal
        s = cal.sos{c};
        nb = uint32(size(s, 1));
        nB(c) = nb;
        if nb > 0
            sosStack(1:nb, :, c) = s;
        end
    end
    if nargin < 2 || strlength(string(matPath)) == 0
        matPath = fullfile(fileparts(mfilename('fullpath')), 'calibration_plugin.mat');
    end
    d = fileparts(matPath);
    if ~isfolder(d)
        mkdir(d);
    end
    save(matPath, 'delaySamples', 'gainLinear', 'sosStack', 'nB', '-v7');
    fprintf('Wrote %s\n', matPath);
end
