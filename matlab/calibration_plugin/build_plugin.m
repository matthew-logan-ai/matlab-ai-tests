cd(fileparts(mfilename('fullpath')));
addpath(pwd);
nc = double(Calibration714Plugin.NumCh);
if ~isfile('calibration_plugin.mat')
    delaySamples = zeros(nc, 1, 'single');
    gainLinear = ones(nc, 1, 'single');
    sosStack = zeros(11, 6, nc, 'single');
    nB = zeros(nc, 1, 'uint32');
    save('calibration_plugin.mat', 'delaySamples', 'gainLinear', 'sosStack', 'nB', '-v7');
    fprintf('Wrote neutral calibration_plugin.mat (export from JSON to replace)\n');
else
    fprintf('Using existing calibration_plugin.mat\n');
end
generateAudioPlugin -au Calibration714Plugin
