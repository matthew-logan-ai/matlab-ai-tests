function exportCalibrationMatFromJson(jsonPath, matPath)
%EXPORTCALIBRATIONMATFROMJSON Convert calibration JSON to .mat for Calibration714Plugin (run in MATLAB).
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
    delaySamples = cal.delaySamples;
    gainLinear = cal.gainLinear;
    sosStack = zeros(11, 6, 12, 'single');
    nB = zeros(12, 1, 'uint32');
    for c = 1:12
        s = cal.sos{c};
        nc = uint32(size(s, 1));
        nB(c) = nc;
        if nc > 0
            sosStack(1:nc, :, c) = s;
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
