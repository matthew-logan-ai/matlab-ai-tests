%RUNROOMCORREXAMPLE Example: build correction from driver-center IR WAVs.
%
%   IRs exported by tools/export_driver_center_ir_wavs.py (ESS deconvolution,
%   same hybrid metadata as Calibration Workbench).

here = fileparts(mfilename("fullpath"));           % .../matlab/examples
matlabRoot = fileparts(here);                      % .../matlab
repoRoot = fileparts(matlabRoot);                  % repo root (parent of matlab/)
irDir = fullfile(repoRoot, "data", "ir", "driver_center");

files = {
    fullfile(irDir, "L.wav")
    fullfile(irDir, "R.wav")
    fullfile(irDir, "C.wav")
    fullfile(irDir, "LFE.wav")
    fullfile(irDir, "Ls.wav")
    fullfile(irDir, "Rs.wav")
    fullfile(irDir, "Lrs.wav")
    fullfile(irDir, "Rrs.wav")
    fullfile(irDir, "Ltf.wav")
    fullfile(irDir, "Rtf.wav")
    fullfile(irDir, "Ltm.wav")
    fullfile(irDir, "Rtm.wav")
    };

names = { "L", "R", "C", "LFE", "Ls", "Rs", "Lrs", "Rrs", "Ltf", "Rtf", "Ltm", "Rtm" };

opts = struct();
opts.firLength = 1025;
opts.maxBoostDb = 6;
opts.maxCutDb = 12;
opts.pairGroups = { ...
    [1 2], [5 6], [7 8], [9 10], [11 12] ...
    }; % L/R, surround pairs, wides, tops (C and LFE unpaired)
% opts.exportJsonPath = fullfile(irDir, "correction_driver_center.json");

addpath(fullfile(matlabRoot, "src"));
% R = roomcorrFromIRs(files, names, opts);
