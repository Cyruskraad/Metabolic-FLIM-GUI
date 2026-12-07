classdef ExploreDataAdapter < handle
    %EXPLOREDATAADAPTER Presentation-only adapter for canonical run data.
    %   This class reshapes persisted CLI rows for navigation and display.
    %   It never calculates a scientific metric, QC decision, grouping, or
    %   provenance value.

    properties (Access = private)
        Session
        MaskTraceRevision = -1
        MaskTraceTable = table()
    end

    methods
        function obj = ExploreDataAdapter(session)
            arguments
                session (1,1) flimgui.model.RunSession
            end
            obj.Session = session;
        end

        function sampleTable = samples(obj)
            labels = strings(0, 1);
            counts = zeros(0, 1);
            if ~isempty(obj.Session.MainTable) && height(obj.Session.MainTable) > 0
                labels = string(obj.Session.MainTable.Properties.RowNames);
                counts = zeros(height(obj.Session.MainTable), 1);
                for idx = 1:height(obj.Session.MainTable)
                    if ismember('CellIDs', obj.Session.MainTable.Properties.VariableNames)
                        counts(idx) = numel(obj.Session.MainTable.CellIDs{idx});
                    elseif ismember('CellNumber', obj.Session.MainTable.Properties.VariableNames)
                        counts(idx) = double(obj.unwrap(obj.Session.MainTable.CellNumber(idx)));
                    end
                end
            elseif ~isempty(obj.Session.CellNetworkTable) && ...
                    height(obj.Session.CellNetworkTable) > 0 && ...
                    ismember('ImageLabel', obj.Session.CellNetworkTable.Properties.VariableNames)
                imageLabels = string(obj.Session.CellNetworkTable.ImageLabel);
                labels = unique(imageLabels, 'stable');
                counts = zeros(numel(labels), 1);
                for idx = 1:numel(labels)
                    counts(idx) = sum(imageLabels == labels(idx));
                end
            end

            groups = repmat("Unassigned", numel(labels), 1);
            assignments = obj.Session.GroupAssignments;
            if ~isempty(assignments) && height(assignments) > 0 && ...
                    all(ismember({'SampleLabel', 'GroupID'}, assignments.Properties.VariableNames))
                assignmentLabels = string(assignments.SampleLabel);
                for idx = 1:numel(labels)
                    match = find(assignmentLabels == labels(idx), 1, 'first');
                    if ~isempty(match)
                        groups(idx) = string(assignments.GroupID(match));
                    end
                end
            end
            sampleTable = table(labels, groups, counts, ...
                'VariableNames', {'SampleLabel', 'GroupID', 'CellCount'});
        end

        function objectTable = objectsForSample(obj, sampleLabel)
            sampleLabel = string(sampleLabel);
            if ~isempty(obj.Session.CellNetworkTable) && ...
                    height(obj.Session.CellNetworkTable) > 0 && ...
                    ismember('ImageLabel', obj.Session.CellNetworkTable.Properties.VariableNames)
                mask = string(obj.Session.CellNetworkTable.ImageLabel) == sampleLabel;
                objectTable = obj.Session.CellNetworkTable(mask, :);
                return;
            end
            objectTable = obj.flattenLowResolutionSample(sampleLabel);
        end

        function rows = identityRows(obj, sampleLabel, objectRow, objectIndex, objectCount)
            group = obj.groupForSample(sampleLabel);
            rows = {
                'Sample', char(sampleLabel);
                'Group', char(group);
                'Mode', obj.modeName();
                'Selection', sprintf('%d of %d', objectIndex, objectCount)};
            if ~isempty(objectRow) && ismember('CellID', objectRow.Properties.VariableNames)
                cellId = string(objectRow.CellID(1));
                rows = [{'Cell ID', char(cellId)}; ...
                    obj.maskTraceRows(sampleLabel, cellId); rows];
            else
                rows = [{'Object', 'Sample-level canonical row'}; rows];
            end
        end

        function rows = metricRows(obj, objectRow)
            rows = cell(0, 3);
            if isempty(objectRow) || height(objectRow) == 0
                return;
            end
            identifiers = {'ImageLabel', 'CellID', 'CellIDs', 'LegacyCellIDs', ...
                'SegmentationMethodUsed', 'SegmentationFallbackReason', ...
                'SegmentationAdapterName', 'SegmentationAdapterVersion', ...
                'SegmentationModelId', 'SegmentationModelSHA256', ...
                'LifetimeInputUnitResolved'};
            names = objectRow.Properties.VariableNames;
            hidden = obj.Session.hiddenChannelIntensityColumns();
            for idx = 1:numel(names)
                name = names{idx};
                if ismember(name, identifiers) || ismember(name, hidden)
                    continue;
                end
                value = objectRow.(name);
                if iscell(value) && isscalar(value)
                    value = value{1};
                end
                if ~isscalar(value) && ~(ischar(value) || (isstring(value) && isscalar(value)))
                    continue;
                end
                rows(end + 1, :) = {name, ... %#ok<AGROW>
                    flimgui.model.TableAdapter.formatValue(value), ...
                    flimgui.model.ExploreDataAdapter.unitFor(name, value)};
            end
            if any(ismember(hidden, names))
                rows(end + 1, :) = {'Per-channel intensity and photon counts', ...
                    'In the canonical table; not shown or compared', ''};
            end
        end

        function rows = qcRows(obj, sampleLabel, objectIndex)
            rows = {'Canonical QC flag', 'Not recorded'};
            loaded = obj.Session.LoadedRun;
            if ~isfield(loaded, 'qcSummary') || ~isstruct(loaded.qcSummary)
                return;
            end
            qc = loaded.qcSummary;
            [globalIndex, expectedCount] = obj.globalObjectIndex(sampleLabel, objectIndex);
            if isfield(qc, 'flagVector') && (islogical(qc.flagVector) || isnumeric(qc.flagVector)) && ...
                    isvector(qc.flagVector) && numel(qc.flagVector) == expectedCount && ...
                    ~isempty(globalIndex) && ismember(qc.flagVector(globalIndex), [0, 1])
                if logical(qc.flagVector(globalIndex))
                    flagText = 'Flagged';
                else
                    % A false backend flag does not prove the cell was assessed:
                    % either or both QC inputs can be absent or non-finite.
                    flagText = 'Not flagged';
                end
                rows = {'Canonical QC flag', flagText};
            end
            if strcmp(rows{1, 2}, 'Not flagged')
                rows(end + 1, :) = {'All inputs assessed?', 'Not established'};
            end
            rows(end + 1, :) = {'Fit columns (run)', ...
                obj.availabilityText(obj.fieldOr(qc, 'xi2DataAvailable', false))};
            rows(end + 1, :) = {'Signal columns (run)', ...
                obj.availabilityText(obj.fieldOr(qc, 'photonDataAvailable', false))};
            rows(end + 1, :) = {'Fit warnings (run)', ...
                flimgui.model.TableAdapter.formatValue(obj.fieldOr(qc, 'nCellsFlaggedWarn', NaN))};
            rows(end + 1, :) = {'Fit failures (run)', ...
                flimgui.model.TableAdapter.formatValue(obj.fieldOr(qc, 'nCellsFlaggedFail', NaN))};
        end

        function rows = provenanceRows(obj, sampleLabel, objectRow)
            if nargin < 2, sampleLabel = ""; end
            if nargin < 3, objectRow = table(); end
            provenance = obj.Session.Provenance;
            manifest = obj.Session.Manifest;
            rows = [obj.segmentationProvenanceRows(sampleLabel, objectRow); {
                'Run status', char(obj.Session.RunStatus);
                'Backend API', char(string(obj.fieldOr(provenance, 'apiVersion', 'Not recorded')));
                'Source fingerprint', char(string(obj.fieldOr(provenance, 'sourceTreeSHA256', 'Not recorded')));
                'Source files', flimgui.model.TableAdapter.formatValue( ...
                    obj.fieldOr(provenance, 'sourceFileCount', NaN));
                'Manifest schema', flimgui.model.TableAdapter.formatValue( ...
                    obj.fieldOr(manifest, 'schemaVersion', NaN))}];
            if isfield(manifest, 'environment') && isstruct(manifest.environment)
                rows(end + 1, :) = {'MATLAB release', char(string( ...
                    obj.fieldOr(manifest.environment, 'matlabRelease', 'Not recorded')))};
            end
        end

        function rows = artifactRows(obj)
            artifacts = obj.Session.ArtifactIndex;
            rows = cell(numel(artifacts), 4);
            for idx = 1:numel(artifacts)
                rows(idx, :) = {
                    char(string(obj.fieldOr(artifacts(idx), 'id', ''))), ...
                    char(string(obj.fieldOr(artifacts(idx), 'state', 'unknown'))), ...
                    char(string(obj.fieldOr(artifacts(idx), 'reason', ''))), ...
                    char(string(obj.fieldOr(artifacts(idx), 'file', '')))};
            end
        end

        function rows = summaryRows(obj)
            sampleTable = obj.samples();
            totalCells = sum(sampleTable.CellCount);
            rows = {
                'Samples', flimgui.model.TableAdapter.formatValue(height(sampleTable));
                'Cells', flimgui.model.TableAdapter.formatValue(totalCells);
                'Mode', obj.modeName();
                'Status', char(obj.Session.RunStatus)};
            if isfield(obj.Session.LoadedRun, 'qcSummary')
                qc = obj.Session.LoadedRun.qcSummary;
                rows(end + 1, :) = {'QC flags', ...
                    flimgui.model.TableAdapter.formatValue(sum(logical( ...
                    obj.fieldOr(qc, 'flagVector', false(0, 1)))))};
            end
        end
    end

    methods (Access = private)
        function rows = segmentationProvenanceRows(obj, sampleLabel, objectRow)
            % Read the selected canonical row, not the current draft config
            % or the run-level summary, which can mix multiple samples.
            names = {'SegmentationMethodUsed', 'SegmentationAdapterName', ...
                'SegmentationAdapterVersion', 'SegmentationFallbackReason', ...
                'SegmentationModelId', 'SegmentationModelSHA256'};
            labels = {'Seg. method', 'Seg. adapter', 'Adapter version', ...
                'Fallback reason', 'Model ID', 'Model SHA-256'};
            rows = [labels(:), repmat({'Not recorded'}, numel(labels), 1)];
            if ~(ischar(sampleLabel) || (isstring(sampleLabel) && isscalar(sampleLabel))) || ...
                    ismissing(string(sampleLabel)) || strlength(string(sampleLabel)) == 0
                return;
            end
            selected = table();
            if strcmpi(obj.modeName(), 'lowres')
                main = obj.Session.MainTable;
                if istable(main) && ~isempty(main) && ~isempty(main.Properties.RowNames)
                    match = find(string(main.Properties.RowNames) == string(sampleLabel));
                    if numel(match) == 1
                        selected = main(match, :);
                    end
                end
            elseif strcmpi(obj.modeName(), 'highres') && istable(objectRow) && ...
                    height(objectRow) == 1 && ismember('ImageLabel', objectRow.Properties.VariableNames)
                imageLabel = string(obj.unwrap(objectRow.ImageLabel(1)));
                if isscalar(imageLabel) && ~ismissing(imageLabel) && imageLabel == string(sampleLabel)
                    selected = objectRow;
                end
            end
            if height(selected) ~= 1
                return;
            end
            for idx = 1:numel(names)
                if ~ismember(names{idx}, selected.Properties.VariableNames)
                    continue;
                end
                value = obj.unwrap(selected.(names{idx})(1, :));
                if ischar(value) && isrow(value)
                    value = string(value);
                end
                if isstring(value) && isscalar(value) && ~ismissing(value) && ...
                        strlength(strtrim(value)) > 0
                    rows{idx, 2} = char(value);
                end
            end
        end

        function rows = maskTraceRows(obj, sampleLabel, cellId)
            % Only display the backend's recorded association, never derive
            % a label from the cell ID or guess the mask file name.
            rows = {'Mask label', 'Not recorded'; ...
                'Mask path (run-relative)', 'Not recorded'};
            traces = obj.maskTraceTable();
            if isempty(traces)
                return;
            end
            matches = find(traces.image_name == string(sampleLabel) & traces.cell_id == cellId);
            if numel(matches) ~= 1
                return;
            end
            label = traces.mask_label(matches);
            if isfinite(label) && label > 0 && fix(label) == label
                rows{1, 2} = label;
            end
            maskPath = traces.mask_path(matches);
            if ~ismissing(maskPath) && strlength(maskPath) > 0
                rows{2, 2} = char(maskPath);
            end
        end

        function traces = maskTraceTable(obj)
            % Read the completed, manifest-indexed CSV once per bound run.
            % Older runs or rows with missing/ambiguous references stay unknown.
            if obj.MaskTraceRevision == obj.Session.BoundRunRevision
                traces = obj.MaskTraceTable;
                return;
            end
            obj.MaskTraceRevision = obj.Session.BoundRunRevision;
            obj.MaskTraceTable = table();
            traces = obj.MaskTraceTable;
            artifacts = obj.Session.completedArtifacts();
            if isempty(artifacts) || ~isfield(artifacts, 'file')
                return;
            end
            matches = find(strcmp({artifacts.file}, 'SingleCellTable.csv'));
            if numel(matches) ~= 1
                return;
            end
            source = obj.Session.artifactPath(artifacts(matches));
            if isempty(source) || ~isfile(source)
                return;
            end
            try
                root = char(java.io.File(char(obj.Session.OutputRoot)).getCanonicalPath());
                source = char(java.io.File(source).getCanonicalPath());
                if ~startsWith(source, [root, filesep])
                    return;
                end
                columns = {'cell_id', 'image_name', 'mask_label', 'mask_path'};
                % This artifact is CSV. Auto-detection can mistake underscores
                % for delimiters when a run contains only one cell.
                options = detectImportOptions(source, 'Delimiter', ',', 'TextType', 'string', ...
                    'VariableNamingRule', 'preserve');
                if ~all(ismember(columns, options.VariableNames))
                    return;
                end
                options.SelectedVariableNames = columns;
                options = setvartype(options, {'cell_id', 'image_name', 'mask_path'}, 'string');
                options = setvartype(options, 'mask_label', 'double');
                obj.MaskTraceTable = readtable(source, options);
                traces = obj.MaskTraceTable;
            catch
                % An unreadable optional trace must not stop result browsing.
            end
        end

        function objectTable = flattenLowResolutionSample(obj, sampleLabel)
            mainTable = obj.Session.MainTable;
            objectTable = table();
            if isempty(mainTable) || height(mainTable) == 0
                return;
            end
            match = find(string(mainTable.Properties.RowNames) == sampleLabel, 1, 'first');
            if isempty(match) || ~ismember('CellIDs', mainTable.Properties.VariableNames)
                return;
            end
            cellIDs = mainTable.CellIDs{match};
            cellIDs = string(cellIDs(:));
            nCells = numel(cellIDs);
            objectTable = table(repmat(sampleLabel, nCells, 1), cellIDs, ...
                'VariableNames', {'ImageLabel', 'CellID'});
            excluded = {'CellIDs', 'CellNumber', 'SegmentationMethodUsed', ...
                'SegmentationFallbackReason', 'SegmentationAdapterName', ...
                'SegmentationAdapterVersion', 'SegmentationModelId', ...
                'SegmentationModelSHA256', 'LifetimeInputUnitResolved', ...
                'LifetimeScaleToNanoseconds'};
            names = mainTable.Properties.VariableNames;
            for idx = 1:numel(names)
                name = names{idx};
                if ismember(name, excluded)
                    continue;
                end
                value = obj.unwrap(mainTable.(name)(match));
                if numel(value) ~= nCells
                    continue;
                end
                if isnumeric(value) || islogical(value) || iscategorical(value)
                    objectTable.(name) = value(:);
                elseif isstring(value) || iscellstr(value)
                    objectTable.(name) = string(value(:));
                end
            end
        end

        function group = groupForSample(obj, sampleLabel)
            group = "Unassigned";
            assignments = obj.Session.GroupAssignments;
            if isempty(assignments) || ~all(ismember( ...
                    {'SampleLabel', 'GroupID'}, assignments.Properties.VariableNames))
                return;
            end
            match = find(string(assignments.SampleLabel) == string(sampleLabel), 1, 'first');
            if ~isempty(match)
                group = string(assignments.GroupID(match));
            end
        end

        function [idx, expectedCount] = globalObjectIndex(obj, sampleLabel, objectIndex)
            % QC follows the backend table's canonical row order, which need
            % not have all cells from the same high-resolution field adjacent.
            idx = [];
            expectedCount = 0;
            if ~isnumeric(objectIndex) || ~isscalar(objectIndex) || ...
                    ~isfinite(objectIndex) || objectIndex < 1 || fix(objectIndex) ~= objectIndex
                return;
            end
            cells = obj.Session.CellNetworkTable;
            if ~isempty(cells) && height(cells) > 0 && ...
                    ismember('ImageLabel', cells.Properties.VariableNames)
                expectedCount = height(cells);
                indices = find(string(cells.ImageLabel) == string(sampleLabel));
                if objectIndex <= numel(indices)
                    idx = indices(objectIndex);
                end
                return;
            end
            sampleTable = obj.samples();
            expectedCount = sum(sampleTable.CellCount);
            match = find(sampleTable.SampleLabel == string(sampleLabel), 1, 'first');
            if ~isempty(match) && objectIndex <= sampleTable.CellCount(match)
                idx = sum(sampleTable.CellCount(1:(match - 1))) + objectIndex;
            end
        end

        function mode = modeName(obj)
            mode = 'Unknown';
            if isstruct(obj.Session.ModeInfo) && isfield(obj.Session.ModeInfo, 'mode')
                mode = char(string(obj.Session.ModeInfo.mode));
            elseif isfield(obj.Session.Manifest, 'resolutionMode')
                mode = char(string(obj.Session.Manifest.resolutionMode));
            end
        end
    end

    methods (Static, Access = private)
        function value = unwrap(value)
            if iscell(value) && isscalar(value)
                value = value{1};
            end
        end

        function value = fieldOr(source, fieldName, fallback)
            if isstruct(source) && isfield(source, fieldName)
                value = source.(fieldName);
            else
                value = fallback;
            end
        end

        function text = availabilityText(value)
            if ~isempty(value) && any(logical(value), 'all')
                text = 'Available';
            else
                text = 'Unavailable';
            end
        end

        function unit = unitFor(name, value)
            if endsWith(name, '_au')
                unit = 'a.u.';
            elseif endsWith(name, '_um2') || contains(name, 'Area_um2')
                unit = [char(956), 'm^2'];
            elseif endsWith(name, '_um')
                unit = [char(956), 'm'];
            elseif endsWith(name, 'Area_px')
                unit = 'px^2';
            elseif endsWith(name, '_px')
                unit = 'px';
            elseif endsWith(name, '_ns')
                unit = 'ns';
            elseif contains(name, 'Tau') || contains(name, '_t_free') || ...
                    contains(name, '_t_bound')
                unit = 'ns';
            elseif contains(name, 'Intensity')
                unit = 'a.u.';
            elseif islogical(value)
                unit = 'logical';
            elseif startsWith(name, 'OMI_') || ismember(name, { ...
                    'OMI_Index', 'ORR', 'ORR_0', 'ORR_RatioOfSums', 'NADH_MetInd', ...
                    'FLIRR1', 'FLIRR2', 'NADH_a_free', 'NADH_a_bound', ...
                    'FAD_a_free', 'FAD_a_bound', 'NADH_X2', 'FAD_X2', ...
                    'Eccentricity', 'Circularity'})
                unit = 'dimensionless';
            else
                unit = char(8212);
            end
        end
    end
end
