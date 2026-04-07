function R = roomcorrFromIRs(filePaths, speakerNames, opts)
%ROOMCORRFROMIRS Design per-speaker gain, delay, and FIR EQ from IR WAVs.
%
%   R = roomcorrFromIRs(filePaths, speakerNames)
%   R = roomcorrFromIRs(filePaths, speakerNames, opts)
%
%   Inputs
%   ------
%   filePaths    - string vector or cellstr, one WAV per speaker (IR at listening position).
%   speakerNames - string vector or cellstr, same length as filePaths (labels for export).
%   opts         - struct with optional fields:
%       .nfft              - FFT size for analysis (default 16384)
%       .firLength          - length of exported minimum-phase FIR taps (default 1025)
%       .maxBoostDb         - max EQ boost per bin (default 6)
%       .maxCutDb           - max EQ cut per bin (default 12)
%       .bandsPerOctave     - fractional-octave smoothing, e.g. 3 = 1/3 octave (default 3)
%       .localizationBandHz - [f1 f2] Hz for gain reference & pair matching (default [300 8000])
%       .delayBandHz        - [f1 f2] Hz band for direct-arrival delay (default [300 min(3e3,fs/2*0.95)])
%       .pairGroups         - cell array of 1x2 index pairs, e.g. {[1 3],[2 4]} for L/R symmetry
%                           in localization band (EQ shape averaged between pair members)
%       .targetMagDb        - vector length nfft/2+1, target magnitude in dB vs same f axis (default zeros)
%       .exportJsonPath     - if non-empty, write jsonencode(R) to this path
%
%   Output struct R
%   ----------------
%   .fs                 sample rate (from first file)
%   .speakerNames
%   .delayDetectSamples (nSpeakers x 1) detected direct-arrival index (samples from file start)
%   .delayApplySamples  (nSpeakers x 1) nonnegative playback delay: max(detect)-detect (align to latest)
%   .gainDb             (nSpeakers x 1) broadband trim from localization band
%   .firB               (nSpeakers x firLength) minimum-phase EQ FIR (apply after gain; same Fs)
%   .fHz                (nfft/2+1 x 1) analysis frequency axis
%   .measMagDb          smoothed measured magnitude per speaker (columns)
%   .eqMagDb            total EQ magnitude applied (after gain split), per speaker
%
%   Suggested runtime order in your engine:  gain -> FIR convolution -> integer delayApplySamples.
%
%   Requires Signal Processing Toolbox (bandpass, butter is alternative).

    arguments
        filePaths
        speakerNames
        opts struct = struct()
    end

    filePaths = cellstr(filePaths);
    speakerNames = cellstr(speakerNames);
    nCh = numel(filePaths);
    assert(numel(speakerNames) == nCh, "speakerNames must match filePaths length.");

    % --- defaults
    nfft = getfielddef(opts, "nfft", 16384);
    firLength = getfielddef(opts, "firLength", 1025);
    maxBoostDb = getfielddef(opts, "maxBoostDb", 6);
    maxCutDb = getfielddef(opts, "maxCutDb", 12);
    bandsPerOctave = getfielddef(opts, "bandsPerOctave", 3);
    locBand = getfielddef(opts, "localizationBandHz", [300 8000]);
    pairGroups = getfielddef(opts, "pairGroups", {});
    exportJsonPath = getfielddef(opts, "exportJsonPath", "");

    [~, fs] = audioread(filePaths{1});

    delayBand = getfielddef(opts, "delayBandHz", [300 min(3000, fs * 0.45)]);
    targetMagDb = getfielddef(opts, "targetMagDb", []);

    fAxis = (0:nfft / 2).' * fs / nfft;

    irs = zeros(nfft, nCh);
    delays = zeros(nCh, 1);
    measMagDb = zeros(nfft / 2 + 1, nCh);

    for k = 1:nCh
        [x, fsK] = audioread(filePaths{k});
        assert(fsK == fs, "All WAV files must use the same sample rate.");
        if size(x, 2) > 1
            x = mean(x, 2);
        end
        delays(k) = estimateDirectDelaySamples(x, fs, delayBand);
        xShift = circshift(x, -round(delays(k)));
        irs(:, k) = padOrTruncate(xShift, nfft);
        H = fft(irs(:, k), nfft);
        magDb = db(abs(H(1:nfft / 2 + 1)));
        measMagDb(:, k) = smoothFractionalOctave(fAxis, magDb, bandsPerOctave);
    end

    if isempty(targetMagDb)
        targetMagDb = zeros(nfft / 2 + 1, 1);
    else
        targetMagDb = targetMagDb(:);
        assert(numel(targetMagDb) == nfft / 2 + 1, "targetMagDb must have nfft/2+1 elements.");
    end

    % --- gain: mean(target - meas) in localization band (per channel)
    locMask = fAxis >= locBand(1) & fAxis <= locBand(2);
    gainDb = zeros(nCh, 1);
    for k = 1:nCh
        gainDb(k) = mean(targetMagDb(locMask) - measMagDb(locMask, k));
    end

    % --- EQ shape: target - meas - gain (approx. zero mean in loc band)
    eqMagDb = targetMagDb - measMagDb - gainDb.';
    eqMagDb = min(max(eqMagDb, -maxCutDb), maxBoostDb);

    % --- optional pair symmetry in localization band (imaging)
    if ~isempty(pairGroups)
        for p = 1:numel(pairGroups)
            ij = pairGroups{p};
            i = ij(1);
            j = ij(2);
            avg = (eqMagDb(locMask, i) + eqMagDb(locMask, j)) / 2;
            eqMagDb(locMask, i) = avg;
            eqMagDb(locMask, j) = avg;
        end
    end

    eqLin = db2mag(eqMagDb);

    firB = zeros(nCh, firLength);
    wTap = tukeywin(firLength, 0.25);
    for k = 1:nCh
        hp = minPhaseFirFromOneSidedMag(eqLin(:, k), nfft);
        nt = min(firLength, numel(hp));
        h = zeros(firLength, 1);
        h(1:nt) = hp(1:nt);
        h = h .* wTap;
        h = normalizeFirToUnityPeak(h, fs);
        firB(k, :) = h.';
    end

    R = struct();
    R.fs = fs;
    R.speakerNames = speakerNames;
    R.delayDetectSamples = delays;
    R.delayApplySamples = max(delays) - delays;
    R.gainDb = gainDb;
    R.firB = firB;
    R.fHz = fAxis;
    R.measMagDb = measMagDb;
    R.eqMagDb = eqMagDb;
    R.opts = opts;

    if strlength(string(exportJsonPath)) > 0
        exportCorrectionJson(R, exportJsonPath);
    end
end

function v = getfielddef(s, name, defaultVal)
    if isfield(s, name) && ~isempty(s.(name))
        v = s.(name);
    else
        v = defaultVal;
    end
end

function d = estimateDirectDelaySamples(ir, fs, bandHz)
    ir = ir(:);
    lo = max(bandHz(1), fs / 8192);
    hi = min(bandHz(2), fs / 2 * 0.99);
    bp = bandpass(ir, [lo hi], fs, ImpulseResponse="iir", Steepness=0.85);
    env = abs(hilbert(bp));
    [~, idx] = max(env);
    d = idx - 1;
end

function y = padOrTruncate(x, n)
    x = x(:);
    if numel(x) >= n
        y = x(1:n);
    else
        y = [x; zeros(n - numel(x), 1)];
    end
end

function mS = smoothFractionalOctave(fHz, magDb, bandsPerOctave)
    magLin = db2mag(magDb(:));
    f = fHz(:);
    n = numel(f);
    mS = zeros(n, 1);
    for i = 1:n
        if f(i) <= 0
            mS(i) = magDb(i);
            continue
        end
        fLo = f(i) / 2^(0.5 / bandsPerOctave);
        fHi = f(i) * 2^(0.5 / bandsPerOctave);
        mask = f >= fLo & f <= fHi;
        if ~any(mask)
            mS(i) = magDb(i);
        else
            e = magLin(mask).^2;
            mS(i) = db(sqrt(mean(e)));
        end
    end
end

function h = minPhaseFirFromOneSidedMag(magOneSided, nfft)
    magOneSided = max(magOneSided(:).', realmin);
    if mod(nfft, 2) ~= 0
        error("nfft must be even.");
    end
    magFull = [magOneSided, magOneSided(end - 1:-1:2)];
    lm = log(magFull);
    c = ifft(lm);
    n = numel(c);
    y = zeros(size(c));
    y(1) = c(1);
    y(2:n / 2) = 2 * c(2:n / 2);
    y(n / 2 + 1) = c(n / 2 + 1);
    lm2 = fft(y);
    h = real(ifft(exp(lm2)));
    h = h(:);
end

function h = normalizeFirToUnityPeak(h, fs)
    [H, ~] = freqz(h, 1, 8192, fs);
    pk = max(abs(H));
    if pk > 0
        h = h / pk;
    end
end

function exportCorrectionJson(R, outPath)
    J = struct();
    J.fs = R.fs;
    J.speakerNames = R.speakerNames;
    J.delayDetectSamples = R.delayDetectSamples;
    J.delayApplySamples = R.delayApplySamples;
    J.gainDb = R.gainDb;
    J.firB = R.firB;
    txt = jsonencode(J);
    fid = fopen(outPath, "w");
    if fid < 0
        error("Could not open %s for write.", outPath);
    end
    cleanup = onCleanup(@() fclose(fid));
    fwrite(fid, txt, "char");
end
