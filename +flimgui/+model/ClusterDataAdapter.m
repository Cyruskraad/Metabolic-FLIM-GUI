classdef ClusterDataAdapter
    %CLUSTERDATAADAPTER Presentation-only labels for saved table rows.
    %   Clustering matrix construction, pooling, variable selection,
    %   projection, and fitting belong exclusively to the CLI backend.

    methods (Static)
        function labels = resolveHoverLabels(tbl)
            n = height(tbl);
            if ~isempty(tbl.Properties.RowNames)
                labels = tbl.Properties.RowNames;
                return;
            end
            candidateNames = {'CellID', 'CellIDs', 'ImageLabel'};
            for idx = 1:numel(candidateNames)
                name = candidateNames{idx};
                if ~ismember(name, tbl.Properties.VariableNames)
                    continue;
                end
                column = tbl.(name);
                if iscell(column)
                    labels = cellfun(@(value) char(string(value)), column, ...
                        'UniformOutput', false);
                else
                    labels = cellstr(string(column));
                end
                return;
            end
            labels = arrayfun(@(idx) sprintf('Row %d', idx), (1:n)', ...
                'UniformOutput', false);
        end
    end
end
