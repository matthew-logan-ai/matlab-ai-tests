classdef LevelPan714Plugin < audioPlugin
    %LEVELPAN714PLUGIN Mono in -> 12ch out (SMPTE 7.1.4), PanningContext exhaustive subset.
    %
    %   Build AU (macOS, Xcode required):
    %     addpath('/path/to/matlab/panner_au');
    %     validateAudioPlugin LevelPan714Plugin
    %     generateAudioPlugin -au -mac64universal -outdir ./build_au LevelPan714Plugin
    %
    %   Core algorithm: panningExhaustiveSubsetSearch (same policy as lib/level_pan C++).

    properties
        AzimuthDeg = 0.0
        ElevationDeg = 0.0
        OutGain = 1.0
    end

    properties (Constant)
        % SMPTE order L,R,C,LFE,Ls,Rs,Lrs,Rrs,Ltf,Rtf,Ltm,Rtm — same inch layout as panningModelsTest.
        SpeakersM = [
            28   0  48
            -28   0  48
            0   0  56
            0  -8  42
            45   0  22
            -45   0  22
            50   0  -8
            -50   0  -8
            26  20  46
            -26  20  46
            44  20  12
            -44  20  12
            ] * 0.0254
        PluginInterface = audioPluginInterface( ...
            audioPluginParameter('AzimuthDeg', 'DisplayName', 'Azimuth', 'Label', 'deg', 'Mapping', {'lin', -180, 180}), ...
            audioPluginParameter('ElevationDeg', 'DisplayName', 'Elevation', 'Label', 'deg', 'Mapping', {'lin', -45, 90}), ...
            audioPluginParameter('OutGain', 'DisplayName', 'Gain', 'Label', 'x', 'Mapping', {'lin', 0, 2}), ...
            'InputChannels', 1, ...
            'OutputChannels', 12, ...
            'PluginName', 'Level Pan 7.1.4', ...
            'VendorName', 'Applied', ...
            'VendorVersion', '1.0.0', ...
            'UniqueId', 'LP14', ...
            'BundleIdentifier', 'com.applied.levelpan714');
    end

    methods
        function out = process(plugin, in)
            azr = deg2rad(plugin.AzimuthDeg);
            elr = deg2rad(plugin.ElevationDeg);
            c = cos(elr);
            dir = [sin(azr) * c; sin(elr); cos(azr) * c];
            [nActive, idx, gains] = panningExhaustiveSubsetSearch(dir.', plugin.SpeakersM);
            [nSmp, ~] = size(in);
            out = zeros(nSmp, 12);
            g0 = plugin.OutGain .* in(:, 1);
            for k = 1:4
                if k > nActive
                    break
                end
                if isnan(idx(k))
                    continue
                end
                ch = round(idx(k));
                if ch >= 1 && ch <= 12
                    out(:, ch) = out(:, ch) + g0 .* gains(k);
                end
            end
        end
    end
end
