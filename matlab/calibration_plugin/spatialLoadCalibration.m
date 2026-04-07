function outCal = spatialLoadCalibration(jsonPath)
%SPATIALLOADCALIBRATION Parse calibration JSON like C++ LoadDefaultCalibrationChain.
%
%   Mirrors lib/calibration_loader/calibration_loader.cc + fractional_delay chain
%   coefficients (delay samples, linear gains, SOS per channel). LFE: no EQ,
%   delay correction 0. Speaker keys Ltb/Rtb or Ltm/Rtm for channels 10–11.

    kNumCh = 12;
    kLfe = 4;
    kMaxBiq = 11;
    kPeakingQ = single(1);
    kMaxCorr = single(6);
    kBassCap = single(80);
    kBassMax = single(3);
    kBassBoostAllowed = false;

    keys = { 'L', 'R', 'C', 'LFE', 'Ls', 'Rs', 'Lrs', 'Rrs', 'Ltf', 'Rtf', 'Ltb', 'Rtb' };
    alt = { '', '', '', '', '', '', '', '', '', '', 'Ltm', 'Rtm' };

    % (Do not pass cell(12,1) into struct() — MATLAB would create 12 struct elements.)
    outCal = struct('ok', false, 'fs', 48000, 'eqMatchHz', 0, ...
        'delaySamples', zeros(kNumCh, 1, 'single'), ...
        'gainLinear', ones(kNumCh, 1, 'single'), ...
        'numBiquads', zeros(kNumCh, 1, 'uint32'), ...
        'message', '');
    outCal.sos = cell(kNumCh, 1);

    if ~isfile(jsonPath)
        outCal.message = "File not found: " + jsonPath;
        return
    end

    txt = fileread(jsonPath);
    j = jsondecode(txt);

    if ~isfield(j, 'speakers')
        outCal.message = "Missing speakers";
        return
    end

    fs = 48000;
    if isfield(j, 'sample_rate')
        fs = single(j.sample_rate);
    end
    outCal.fs = double(fs);

    eqMatch = single(0);
    if isfield(j, 'measurement_config') && isstruct(j.measurement_config)
        mc = j.measurement_config;
        if isfield(mc, 'eq_match_range_max_hz') && ~isempty(mc.eq_match_range_max_hz)
            eqMatch = single(mc.eq_match_range_max_hz);
        end
    end
    outCal.eqMatchHz = double(eqMatch);

    measDb = zeros(kNumCh, 1);
    measDly = zeros(kNumCh, 1);
    for c = 1:kNumCh
        sp = getSpeaker(j.speakers, keys{c}, alt{c});
        if isempty(sp)
            outCal.message = "Missing speaker: " + keys{c};
            return
        end
        if isfield(sp, 'gain') && isfield(sp.gain, 'db')
            measDb(c) = double(sp.gain.db);
        end
        if isfield(sp, 'delay') && isfield(sp.delay, 'samples')
            measDly(c) = double(sp.delay.samples);
        end
    end

    gainLin = computeNormalizedGains(measDb, kLfe);
    dlyCorr = computeNormalizedDelays(measDly, kLfe);

    sosCell = cell(kNumCh, 1);
    nBiq = zeros(kNumCh, 1, 'uint32');
    if fs > 0 && eqMatch > 0
        for c = 1:kNumCh
            if c == kLfe
                continue
            end
            sp = getSpeaker(j.speakers, keys{c}, alt{c});
            if isempty(sp) || ~isfield(sp, 'frequency_response')
                continue
            end
            fr = sp.frequency_response;
            if ~isfield(fr, 'frequencies_hz') || ~isfield(fr, 'magnitude_db')
                continue
            end
            fq = double(fr.frequencies_hz(:));
            mag = double(fr.magnitude_db(:));
            if numel(fq) ~= numel(mag)
                continue
            end
            mag = smoothMag13(fq, mag);
            refDb = medianMagInRange(fq, mag, double(eqMatch));
            mag = mag - refDb;
            [sos, nb] = designEqBiquads(fq, mag, fs, eqMatch, kMaxBiq, kPeakingQ, kMaxCorr, kBassCap, kBassMax, kBassBoostAllowed);
            sosCell{c} = sos;
            nBiq(c) = nb;
        end
    end

    for c = 1:kNumCh
        if isempty(sosCell{c})
            sosCell{c} = zeros(0, 6, 'single');
        end
    end

    outCal.ok = true;
    outCal.delaySamples = single(dlyCorr(:));
    outCal.gainLinear = single(gainLin(:));
    outCal.sos = sosCell;
    outCal.numBiquads = nBiq;
    outCal.message = "OK";
end

function sp = getSpeaker(speakers, key, altKey)
    sp = [];
    if isfield(speakers, key)
        sp = speakers.(key);
    elseif altKey ~= "" && isfield(speakers, altKey)
        sp = speakers.(altKey);
    end
end

function g = computeNormalizedGains(gainDb, kLfe)
    k = numel(gainDb);
    g = ones(k, 1, 'single');
    non = setdiff(1:k, kLfe);
    if isempty(non)
        return
    end
    minNon = min(gainDb(non));
    for c = non
        g(c) = single(10.^((minNon - gainDb(c)) / 20));
    end
    sumSq = 0.0;
    for c = non
        sumSq = sumSq + double(g(c))^2;
    end
    rms = sqrt(sumSq / numel(non));
    g(kLfe) = single(rms);
end

function d = computeNormalizedDelays(meas, kLfe)
    k = numel(meas);
    d = zeros(k, 1, 'single');
    non = setdiff(1:k, kLfe);
    mx = 0;
    for c = non
        mx = max(mx, meas(c));
    end
    for c = 1:k
        if c == kLfe
            d(c) = 0;
        else
            d(c) = single(mx - meas(c));
        end
    end
    d = min(max(d, 0), 1023);
end

function mag = smoothMag13(freqs_hz, magnitude_db)
    halfBand = 2^(1 / 6);
    n = numel(magnitude_db);
    out = zeros(n, 1);
    for i = 1:n
        fLo = freqs_hz(i) / halfBand;
        fHi = freqs_hz(i) * halfBand;
        mask = freqs_hz >= fLo & freqs_hz <= fHi;
        if ~any(mask)
            out(i) = magnitude_db(i);
        else
            out(i) = mean(magnitude_db(mask));
        end
    end
    mag = out;
end

function m = medianMagInRange(freqs_hz, magnitude_db, maxFreqHz)
    if maxFreqHz <= 0
        vals = magnitude_db(:);
    else
        vals = magnitude_db(freqs_hz <= maxFreqHz);
    end
    if isempty(vals)
        m = 0;
    else
        m = median(vals);
    end
end

function [sos, nStages] = designEqBiquads(freqs_hz, magnitude_db, fs, maxFreqHz, maxStages, Q, maxDb, bassHz, bassMaxDb, bassBoostOk)
    nStages = uint32(0);
    sos = zeros(0, 6, 'single');
    rows = zeros(maxStages, 6, 'single');
    ni = uint32(0);
    for i = 1:numel(freqs_hz)
        if ni >= maxStages
            break
        end
        fc = single(freqs_hz(i));
        if maxFreqHz > 0 && fc > maxFreqHz
            continue
        end
        gainDb = single(-magnitude_db(i));
        cap = single(maxDb);
        if fc < bassHz
            cap = bassMaxDb;
        end
        gainDb = max(-cap, min(cap, gainDb));
        if fc < bassHz && ~bassBoostOk && gainDb > 0
            continue
        end
        if abs(gainDb) < single(0.5)
            continue
        end
        bq = designPeakingRbj(fc, gainDb, Q, fs);
        if ~biquadStable(bq)
            continue
        end
        ni = ni + 1;
        rows(ni, :) = bqToSosRow(bq);
    end
    if ni > 0
        sos = rows(1:ni, :);
    end
    nStages = ni;
end

function bq = designPeakingRbj(fc_hz, gain_db, Q, sample_rate)
    w0 = 2 * single(pi) * fc_hz / sample_rate;
    A = 10.^(gain_db / 40);
    alpha = sin(w0) / (2 * Q);
    b0 = 1 + alpha * A;
    b1 = -2 * cos(w0);
    b2 = 1 - alpha * A;
    a0 = 1 + alpha / A;
    a1 = -2 * cos(w0);
    a2 = 1 - alpha / A;
    a0 = max(a0, single(1e-10));
    bq = struct('b0', b0 / a0, 'b1', b1 / a0, 'b2', b2 / a0, 'a1', a1 / a0, 'a2', a2 / a0);
end

function ok = biquadStable(b)
    a1 = b.a1;
    a2 = b.a2;
    if abs(a2) >= 1
        ok = false;
        return
    end
    if abs(a1) >= 1 + a2
        ok = false;
        return
    end
    ok = true;
end

function row = bqToSosRow(b)
    row = single([b.b0, b.b1, b.b2, 1, b.a1, b.a2]);
end
