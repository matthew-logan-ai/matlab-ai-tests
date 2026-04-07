function [n, idx, gains] = refPanningContextBruteForce(direction, speakersMeters)
%REFPANNINGCONTEXTBRUTEFORCE Reference subset panner (matches C PanningContext).
%
%   [n, idx, gains] = refPanningContextBruteForce(direction, speakersMeters)
%
%   direction       — 3×1 or 1×3, arbitrary length (normalized internally)
%   speakersMeters — 12×3 positions in meters (SMPTE 7.1.4 order); LFE row
%                     is row 4 in MATLAB (channel 4); same layout as C tests.
%
%   n      — number of active speakers: 2, 3, or 4 (or 0 if none)
%   idx    — 1×4, MATLAB 1-based channel indices; NaN for unused slots
%   gains  — 1×4 nonnegative gains, L2-normalized over the active entries only
%
%   This mirrors spatial_audio::PanningContextInit + PanningContextPan in
%   lib/level_pan/src/level_pan.cc (DoPanningContextPan, TrySet2/3/4). Use only
%   as a regression reference; panningSubsetSelect should match this output.

    kEps = 1e-10;
    kSmall = 1e-8;
    kLfeMatlab = 4; % 1-based LFE row

    P = panningContextInitLikeC(speakersMeters, kLfeMatlab, kEps);
    d = direction(:);
    dn = norm(d);
    if dn > 1e-10
        d = d / dn;
    end

    [n, idx0, gains] = doPanningContextPan(P, d, kEps, kSmall);

    idx = nan(1, 4);
    if n < 1
        gains = zeros(1, 4);
        return;
    end
    idx(1:n) = idx0(1:n) + 1; % C 0-based -> MATLAB 1-based
    if n < 4
        gains(n+1:4) = 0;
    end
end

function P = panningContextInitLikeC(speakersMeters, kLfeMatlab, kEps)
    P = zeros(12, 3);
    for i = 1:12
        if i == kLfeMatlab
            continue;
        end
        v = speakersMeters(i, :).';
        nn = norm(v);
        if nn > 1e-10
            P(i, :) = (v / nn).';
        end
    end
end

function [n, idx, gains] = doPanningContextPan(P, dir, kEps, kSmall)
    % C kNonLfeCh 0-based -> MATLAB 1-based
    nonLfe = [1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12];
    m = numel(nonLfe);

    % --- pairs ---
    for ii = 1:m
        for jj = ii+1:m
            a = nonLfe(ii);
            b = nonLfe(jj);
            L = [P(a, :).', P(b, :).'];
            [ok, g2] = trySet2(L, dir, kEps, kSmall);
            if ok
                n = 2;
                idx = [a-1, b-1, 0, 0];
                gains = [g2.', 0, 0];
                return;
            end
        end
    end

    % --- triples ---
    for ii = 1:m
        for jj = ii+1:m
            for kk = jj+1:m
                a = nonLfe(ii);
                b = nonLfe(jj);
                c = nonLfe(kk);
                L = [P(a, :).', P(b, :).', P(c, :).'];
                [ok, g3] = trySet3(L, dir, kEps, kSmall);
                if ok
                    n = 3;
                    idx = [a-1, b-1, c-1, 0];
                    gains = [g3.', 0];
                    return;
                end
            end
        end
    end

    % --- quads ---
    for ii = 1:m
        for jj = ii+1:m
            for kk = jj+1:m
                for ll = kk+1:m
                    a = nonLfe(ii);
                    b = nonLfe(jj);
                    c = nonLfe(kk);
                    dch = nonLfe(ll);
                    L = [P(a, :).', P(b, :).', P(c, :).', P(dch, :).'];
                    [ok, g4] = trySet4(L, dir, kEps, kSmall);
                    if ok
                        n = 4;
                        idx = [a-1, b-1, c-1, dch-1];
                        gains = g4.';
                        return;
                    end
                end
            end
        end
    end

    n = 0;
    idx = [0, 0, 0, 0];
    gains = [0, 0, 0, 0];
end

function [ok, g] = trySet2(L, dir, kEps, kSmall)
    g = solve3x2(L, dir);
    ok = false;
    g = g(:);
    if g(1) >= -kSmall && g(2) >= -kSmall
        g(1) = max(0, g(1));
        g(2) = max(0, g(2));
        gn = norm(g);
        if gn > kEps
            g = g / gn;
            actual = L * g;
            na = norm(actual);
            if na > kEps
                dotv = (actual.' * dir) / na;
                if dotv >= 0.99985
                    ok = true;
                end
            end
        end
    end
end

function [ok, g] = trySet3(L, dir, kEps, kSmall)
    % Match C Solve3x3: reject singular 3x3 (MATLAB L\\d can return NaN with a warning).
    ok = false;
    g = zeros(3, 1);
    if rank(L, max(kEps, 1e-12)) < 3
        return;
    end
    g = L \ dir(:);
    if any(~isfinite(g))
        return;
    end
    if all(g >= -kSmall)
        g = max(0, g);
        gn = norm(g);
        if gn > kEps
            g = g / gn;
            ok = true;
        end
    end
end

function [ok, g] = trySet4(L, dir, kEps, kSmall)
    ok = false;
    g = solve3x4MinNorm(L, dir);
    g = g(:);
    if all(g >= -kSmall)
        g = max(0, g);
        gn = norm(g);
        if gn > kEps
            g = g / gn;
            ok = true;
            return;
        end
    end
    nv = null3x4(L);
    if isempty(nv)
        return;
    end
    [g, movedOk] = moveToNonNegativeApply(g, nv);
    if ~movedOk
        return;
    end
    g = max(0, g);
    gn = norm(g);
    if gn < kEps
        return;
    end
    g = g / gn;
    ok = true;
end

function g = solve3x2(L, d)
    % Min-norm least squares: same as C Solve3x2
    LtL = L.' * L;
    if abs(det(LtL)) < 1e-20
        g = [0; 0];
        return;
    end
    g = LtL \ (L.' * d(:));
end

function g = solve3x4MinNorm(L, d)
    % g = L.' * inv(L*L.') * d
    LLt = L * L.';
    if abs(det(LLt)) < 1e-24
        g = zeros(4, 1);
        return;
    end
    x = LLt \ d(:);
    g = L.' * x;
end

function nv = null3x4(L)
    A = L(:, 1:3);
    b = -L(:, 4);
    if abs(det(A)) < 1e-20
        nv = [];
        return;
    end
    v123 = A \ b;
    nv = [v123; 1];
end

function [g, ok] = moveToNonNegativeApply(g, nv)
    t_lo = -1e30;
    t_hi = 1e30;
    for i = 1:numel(g)
        if nv(i) > 1e-10
            t_lo = max(t_lo, -g(i) / nv(i));
        elseif nv(i) < -1e-10
            t_hi = min(t_hi, -g(i) / nv(i));
        elseif g(i) < 0
            ok = false;
            g = g(:);
            return;
        end
    end
    if t_lo > t_hi
        ok = false;
        return;
    end
    t = max(t_lo, min(t_hi, 0));
    g = g(:) + t * nv(:);
    ok = true;
end
