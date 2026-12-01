classdef PhasorDataAdapter
    %PHASORDATAADAPTER Presentation adapter for canonical CLI phasor data.
    %   This class never derives G/S coordinates. It only stacks the stored
    %   `phasorNADH` and `phasorFAD` tables from PhasorCoordinates.mat.

    methods (Static)
        function tf = isCanonicalArtifact(value)
            tf = isstruct(value) && ...
                (isfield(value, 'phasorNADH') || isfield(value, 'phasorFAD'));
        end

        function [GS, channelIdx, hoverLabels, channelNames] = ...
                stackCanonicalArtifact(artifact, channelSelection)
            if ~flimgui.model.PhasorDataAdapter.isCanonicalArtifact(artifact)
                error('flimgui:invalidPhasorArtifact', ...
                    'PhasorCoordinates.mat does not contain canonical phasorNADH/phasorFAD tables.');
            end
            switch channelSelection
                case 'NADH Only'
                    candidates = {'NADH'};
                case 'FAD Only'
                    candidates = {'FAD'};
                otherwise
                    candidates = {'NADH', 'FAD'};
            end

            GS = zeros(0, 2);
            channelIdx = zeros(0, 1);
            hoverLabels = {};
            channelNames = {};
            for idx = 1:numel(candidates)
                channel = candidates{idx};
                field = ['phasor', channel];
                if ~isfield(artifact, field)
                    continue;
                end
                tbl = artifact.(field);
                if ~istable(tbl) || ~all(ismember({'G', 'S'}, tbl.Properties.VariableNames))
                    error('flimgui:invalidPhasorArtifact', ...
                        'Canonical %s table must contain G and S columns.', field);
                end
                g = double(tbl.G);
                s = double(tbl.S);
                keep = isfinite(g) & isfinite(s);
                if ~any(keep)
                    continue;
                end
                channelNames{end + 1} = channel; %#ok<AGROW>
                seriesID = numel(channelNames);
                GS = [GS; g(keep), s(keep)]; %#ok<AGROW>
                channelIdx = [channelIdx; repmat(seriesID, nnz(keep), 1)]; %#ok<AGROW>
                labels = flimgui.model.PhasorDataAdapter.labelsForRows(tbl, keep, channel);
                hoverLabels = [hoverLabels; labels]; %#ok<AGROW>
            end
        end

    end

    methods (Static, Access = private)
        function labels = labelsForRows(tbl, keep, channel)
            if ismember('CellID', tbl.Properties.VariableNames)
                base = cellstr(string(tbl.CellID(keep)));
            elseif ismember('ImageLabel', tbl.Properties.VariableNames)
                base = cellstr(string(tbl.ImageLabel(keep)));
            else
                base = arrayfun(@(idx) sprintf('Point %d', idx), ...
                    find(keep), 'UniformOutput', false)';
            end
            labels = cellfun(@(value) sprintf('%s (%s)', value, channel), ...
                base, 'UniformOutput', false);
        end
    end
end
