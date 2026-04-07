classdef Calibration714Plugin < audioPlugin
    %CALIBRATION714PLUGIN 16ch -> 16ch delay + gain + peaking EQ (codegen-safe MAT).
    %
    %   Channels 1..NumCalibratedCh (12): delay + gain + EQ from calibration .mat / JSON.
    %   Channels NumCalibratedCh+1 .. NumCh: **hard passthrough** (input copied to output);
    %   delay/gain/EQ are not run; bypass toggles affect calibrated lanes only.
    %
    %   Offline: exportCalibrationMatFromJson('your.json') writes calibration_plugin.mat here (codegen).
    %   In MATLAB: loads defaultCalibrationMatPath() first, else calibration_plugin.mat in pwd.
    %   Older 12-channel .mat files still load; padded to NumCh at reset.
    %
    %   Adding channels: README.txt section "Adding or extending channels".

    properties
        BypassAll = false
        BypassDelay = false
        BypassGain = false
        BypassEQ = false
    end

    properties (Access = private)
        PrivateDidInit = false
        CalOk = false
        GainLinear single = ones(16, 1)
        DelayVec single = zeros(16, 1)
        SosStack single = zeros(11, 6, 16, 'single')
        NStages uint32 = zeros(16, 1, 'uint32')
        EqFadePos single = single(1)
        FdBuf single = zeros(2048, 16, 'single')
        FdWp uint32 = zeros(16, 1, 'uint32')
        FdDelayInt uint32 = zeros(16, 1, 'uint32')
        FdWeights single = zeros(32, 16, 'single')
        SosZiMat single = zeros(22, 16, 'single')
    end

    properties (Constant)
        FdMask = uint32(2047)
        % Total I/O width (plugin + .mat + coder.load). Extension lanes are passthrough-only.
        NumCh = uint32(16)
        % First NumCalibratedCh lanes use MAT delays/gains/SOS; rest are hard passthrough.
        NumCalibratedCh = uint32(12)
        PluginInterface = audioPluginInterface( ...
            audioPluginParameter('BypassAll', 'DisplayName', 'Bypass all', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassDelay', 'DisplayName', 'Bypass delay', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassGain', 'DisplayName', 'Bypass gain', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassEQ', 'DisplayName', 'Bypass EQ', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            'InputChannels', 16, ...
            'OutputChannels', 16, ...
            'PluginName', 'Calibration 7.1.4+4', ...
            'VendorName', 'Applied', ...
            'VendorVersion', '1.1.1', ...
            'UniqueId', 'CF16', ...
            'BundleIdentifier', 'com.applied.calibration714x16');
    end

    methods
        function reset(plugin)
            plugin.reloadCalibrationPrivate();
        end

        function out = process(plugin, in)
            if ~plugin.PrivateDidInit
                plugin.reloadCalibrationPrivate();
            end
            [nSmp, nCh] = size(in);
            nc = double(Calibration714Plugin.NumCh);
            if nCh ~= nc
                out = in;
                return
            end
            out = zeros(nSmp, nc);
            if ~plugin.CalOk || logical(plugin.BypassAll)
                out = in;
                return
            end

            stepFade = single(1 / 2400);
            useDly = ~logical(plugin.BypassDelay);
            useGain = ~logical(plugin.BypassGain);
            wantEq = ~logical(plugin.BypassEQ);
            tgt = single(wantEq);
            msk = plugin.FdMask;
            nCal = double(Calibration714Plugin.NumCalibratedCh);

            for n = 1:nSmp
                if plugin.EqFadePos < tgt
                    plugin.EqFadePos = min(tgt, plugin.EqFadePos + stepFade);
                elseif plugin.EqFadePos > tgt
                    plugin.EqFadePos = max(tgt, plugin.EqFadePos - stepFade);
                end
                mix = smoothstepScalar(plugin.EqFadePos);
                eqInScale = single(wantEq) * mix + single(~wantEq) * single(1);

                for c = 1:nc
                    if c > nCal
                        out(n, c) = in(n, c);
                        continue
                    end
                    x = single(in(n, c));
                    buf = plugin.FdBuf(:, c);
                    wp = plugin.FdWp(c);
                    di = plugin.FdDelayInt(c);
                    wfd = plugin.FdWeights(:, c);
                    buf(wp + 1) = x;
                    if useDly
                        base = wp + uint32(2048) - di;
                        acc = single(0);
                        for k = 0:31
                            idx = bitand(base - uint32(k), msk);
                            acc = acc + buf(double(idx) + 1) * wfd(k + 1);
                        end
                        dlyOut = acc;
                    else
                        dlyOut = x;
                    end
                    wp = bitand(wp + uint32(1), msk);
                    plugin.FdBuf(:, c) = buf;
                    plugin.FdWp(c) = wp;

                    g = plugin.GainLinear(c);
                    dry = dlyOut * (useGain * g + single(~useGain) * single(1));

                    nb = double(plugin.NStages(c));
                    eqIn = eqInScale * dry;
                    if nb < 1
                        wet = eqIn;
                    else
                        sos = plugin.SosStack(1:nb, :, c);
                        zi = plugin.SosZiMat(1:2 * nb, c);
                        [wet, zf] = sosCascadeScalar(sos, eqIn, zi);
                        plugin.SosZiMat(1:2 * nb, c) = zf;
                    end
                    out(n, c) = double((single(1) - mix) * dry + mix * wet);
                end
            end
        end
    end

    methods (Access = private)
        function reloadCalibrationPrivate(plugin)
            plugin.PrivateDidInit = true;
            nc = double(Calibration714Plugin.NumCh);
            if coder.target('MATLAB')
                p = defaultCalibrationMatPath();
                localMat = 'calibration_plugin.mat';
                if isfile(p)
                    S = load(p, 'delaySamples', 'gainLinear', 'sosStack', 'nB');
                elseif isfile(localMat)
                    S = load(localMat, 'delaySamples', 'gainLinear', 'sosStack', 'nB');
                else
                    plugin.CalOk = false;
                    plugin.GainLinear = ones(nc, 1, 'single');
                    plugin.DelayVec = zeros(nc, 1, 'single');
                    plugin.SosStack = zeros(11, 6, nc, 'single');
                    plugin.NStages(:) = uint32(0);
                    plugin.initFd(zeros(nc, 1, 'single'), double(Calibration714Plugin.NumCalibratedCh));
                    plugin.SosZiMat(:, :) = single(0);
                    return
                end
            else
                S = coder.load('calibration_plugin.mat', 'delaySamples', 'gainLinear', 'sosStack', 'nB');
            end
            plugin.CalOk = true;
            [g, d, ss, nb] = padCalibrationToNumCh(S.gainLinear, S.delaySamples, S.sosStack, S.nB, nc);
            nCal = double(Calibration714Plugin.NumCalibratedCh);
            g(nCal + 1:nc) = single(1);
            d(nCal + 1:nc) = single(0);
            ss(:, :, nCal + 1:nc) = single(0);
            nb(nCal + 1:nc) = uint32(0);
            plugin.GainLinear = g;
            plugin.DelayVec = d;
            plugin.SosStack = ss;
            plugin.NStages = nb;
            plugin.initFd(plugin.DelayVec, nCal);
            plugin.SosZiMat(:, :) = single(0);
            plugin.EqFadePos = single(1);
        end

        function initFd(plugin, delays, nFdLanes)
            % Only lanes 1..nFdLanes use fractional delay in process (calibrated channels).
            if nargin < 3
                nFdLanes = double(Calibration714Plugin.NumCh);
            end
            for c = 1:nFdLanes
                if c <= numel(delays)
                    d = delays(c);
                else
                    d = single(0);
                end
                st = spatialFdCreate(d);
                plugin.FdBuf(:, c) = st.buffer;
                plugin.FdWp(c) = st.wp;
                plugin.FdDelayInt(c) = st.delayInt;
                plugin.FdWeights(:, c) = st.weights;
            end
        end
    end
end

function m = smoothstepScalar(t)
    t = max(single(0), min(single(1), single(t)));
    m = t .* t .* (single(3) - single(2) * t);
end

function [gainLinear, delaySamples, sosStack, nB] = padCalibrationToNumCh(gainRaw, delayRaw, sosRaw, nBraw, nc)
    gainLinear = single(gainRaw(:));
    delaySamples = single(delayRaw(:));
    sosStack = single(sosRaw);
    nB = uint32(nBraw(:));
    ng = numel(gainLinear);
    if ng < nc
        gainLinear = [gainLinear; ones(nc - ng, 1, 'single')];
    elseif ng > nc
        gainLinear = gainLinear(1:nc);
    end
    nd = numel(delaySamples);
    if nd < nc
        delaySamples = [delaySamples; zeros(nc - nd, 1, 'single')];
    elseif nd > nc
        delaySamples = delaySamples(1:nc);
    end
    ns3 = size(sosStack, 3);
    if ns3 < nc
        ss = zeros(11, 6, nc, 'single');
        if ~isempty(sosStack)
            ss(:, :, 1:ns3) = sosStack;
        end
        sosStack = ss;
    elseif ns3 > nc
        sosStack = sosStack(:, :, 1:nc);
    end
    nn = numel(nB);
    if nn < nc
        nB = [nB; zeros(nc - nn, 1, 'uint32')];
    elseif nn > nc
        nB = nB(1:nc);
    end
end
