function st = spatialFdCreate(delaySamples)
%SPATIALFDCREATE Fractional delay state matching C++ FractionalDelay (32-tap Hann-sinc).

    kBuf = 2048;
    kMask = kBuf - 1;
    kTaps = 32;
    d = max(0, min(single(delaySamples), single(1023)));
    di = uint32(floor(d));
    df = d - single(di);
    w = zeros(kTaps, 1, 'single');
    s = 0;
    for k = 0:(kTaps - 1)
        x = double(k) - double(df);
        sv = sinc_pi_fd(x);
        hv = hann_win_fd(x / (0.5 * kTaps));
        w(k + 1) = single(sv * hv);
        s = s + double(w(k + 1));
    end
    if abs(s) > 1e-10
        w = w ./ single(s);
    end
    st = struct('buffer', zeros(kBuf, 1, 'single'), 'wp', uint32(0), ...
        'delayInt', di, 'delayFrac', df, 'weights', w, 'mask', uint32(kMask));
end

function y = sinc_pi_fd(x)
    if abs(x) < 1e-10
        y = 1.0;
    else
        y = sin(pi * x) / (pi * x);
    end
end

function y = hann_win_fd(x)
    if x <= -1 || x >= 1
        y = 0;
    else
        y = 0.5 * (1 + cos(pi * x));
    end
end
