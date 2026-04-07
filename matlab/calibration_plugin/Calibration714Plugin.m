classdef Calibration714Plugin < audioPlugin
    %CALIBRATION714PLUGIN 12ch -> 12ch delay + gain + peaking EQ (codegen-safe MAT).
    %
    %   Same DSP as spatial-audio-demo LoadDefaultCalibrationChain + DelayGainBiquadChain.
    %   Offline: exportCalibrationMatFromJson('your.json') writes calibration_plugin.mat here (codegen).
    %   In MATLAB: loads defaultCalibrationMatPath() first, else calibration_plugin.mat in pwd.
    %
    %   See README.txt in this folder.

    properties
        BypassAll = false
        BypassDelay = false
        BypassGain = false
        BypassEQ = false
    end

    properties (Access = private)
        PrivateDidInit = false
        CalOk = false
        GainLinear single = ones(12, 1)
        DelayVec single = zeros(12, 1)
        SosStack single = zeros(11, 6, 12, 'single')
        NStages uint32 = zeros(12, 1, 'uint32')
        EqFadePos single = single(1)
        FdBuf single = zeros(2048, 12, 'single')
        FdWp uint32 = zeros(12, 1, 'uint32')
        FdDelayInt uint32 = zeros(12, 1, 'uint32')
        FdWeights single = zeros(32, 12, 'single')
        SosZiMat single = zeros(22, 12, 'single')
    end

    properties (Constant)
        FdMask = uint32(2047)
        PluginInterface = audioPluginInterface( ...
            audioPluginParameter('BypassAll', 'DisplayName', 'Bypass all', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassDelay', 'DisplayName', 'Bypass delay', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassGain', 'DisplayName', 'Bypass gain', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            audioPluginParameter('BypassEQ', 'DisplayName', 'Bypass EQ', 'Mapping', {'enum', 'Off', 'On'}, 'Style', 'checkbox'), ...
            'InputChannels', 12, ...
            'OutputChannels', 12, ...
            'PluginName', 'Calibration 7.1.4', ...
            'VendorName', 'Applied', ...
            'VendorVersion', '1.0.0', ...
            'UniqueId', 'CA71', ...
            'BundleIdentifier', 'com.applied.calibration714');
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
            if nCh ~= 12
                out = in;
                return
            end
            out = zeros(nSmp, 12);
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

            for n = 1:nSmp
                if plugin.EqFadePos < tgt
                    plugin.EqFadePos = min(tgt, plugin.EqFadePos + stepFade);
                elseif plugin.EqFadePos > tgt
                    plugin.EqFadePos = max(tgt, plugin.EqFadePos - stepFade);
                end
                mix = smoothstepScalar(plugin.EqFadePos);
                eqInScale = single(wantEq) * mix + single(~wantEq) * single(1);

                for c = 1:12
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
            if coder.target('MATLAB')
                p = defaultCalibrationMatPath();
                localMat = 'calibration_plugin.mat';
                if isfile(p)
                    S = load(p, 'delaySamples', 'gainLinear', 'sosStack', 'nB');
                elseif isfile(localMat)
                    S = load(localMat, 'delaySamples', 'gainLinear', 'sosStack', 'nB');
                else
                    plugin.CalOk = false;
                    plugin.GainLinear = ones(12, 1, 'single');
                    plugin.DelayVec = zeros(12, 1, 'single');
                    plugin.SosStack = zeros(11, 6, 12, 'single');
                    plugin.NStages(:) = uint32(0);
                    plugin.initFd(zeros(12, 1, 'single'));
                    plugin.SosZiMat(:, :) = single(0);
                    return
                end
            else
                S = coder.load('calibration_plugin.mat', 'delaySamples', 'gainLinear', 'sosStack', 'nB');
            end
            plugin.CalOk = true;
            plugin.GainLinear = single(S.gainLinear(:));
            plugin.DelayVec = single(S.delaySamples(:));
            plugin.SosStack = single(S.sosStack);
            plugin.NStages = uint32(S.nB(:));
            plugin.initFd(plugin.DelayVec);
            plugin.SosZiMat(:,:) = single(0);
            plugin.EqFadePos = single(1);
        end

        function initFd(plugin, delays)
            for c = 1:12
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
