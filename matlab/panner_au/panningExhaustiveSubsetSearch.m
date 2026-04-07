function [n, idx, gains] = panningExhaustiveSubsetSearch(direction, speakersMeters)
%PANNINGEXHAUSTIVESUBSETSEARCH Tiered exhaustive subset panning (PanningContext policy).
%
%   [n, idx, gains] = panningExhaustiveSubsetSearch(direction, speakersMeters)
%
%   Selects **2, 3, or 4** non-LFE speakers by **nested-loop exhaustive search**
%   (pairs first, then triples, then quads), with linear solves and the same
%   acceptance rules as C++ `spatial_audio::PanningContextPan` /
%   `DoPanningContextPan` in lib/level_pan/src/level_pan.cc.
%
%   direction       — 3×1 or 1×3 (normalized internally)
%   speakersMeters — 12×3 SMPTE 7.1.4 layout, meters (LFE = row 4)
%
%   n     — 2, 3, or 4 active speakers (0 if none)
%   idx   — 1×4 MATLAB 1-based indices; NaN in unused slots
%   gains — 1×4 nonnegative, L2-normalized on active entries
%
%   See also: refPanningContextBruteForce (implementation), panningVbapMesh.

    arguments
        direction {mustBeNumeric}
        speakersMeters (12, 3) double
    end

    direction = direction(:);
    validateattributes(direction, {'double'}, {'vector', 'numel', 3});

    [n, idx, gains] = refPanningContextBruteForce(direction, speakersMeters);
end
