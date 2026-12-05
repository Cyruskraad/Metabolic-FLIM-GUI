classdef ExploreDataAdapter < handle
    %EXPLOREDATAADAPTER Presentation-only adapter for canonical run data.
    %   This class reshapes persisted CLI rows for navigation and display.
    %   It never calculates a scientific metric, QC decision, grouping, or
    %   provenance value.

    properties (Access = private)
        Session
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
                rows = [{'Cell ID', char(string(objectRow.CellID(1)))}; rows];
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
            globalIndex = obj.globalObjectIndex(sampleLabel, objectIndex);
            if isfield(qc, 'flagVector') && globalIndex <= numel(qc.flagVector)
                if logical(qc.flagVector(globalIndex))
                    flagText = 'Flagged';
                else
                    flagText = 'Pass';
                end
                rows = {'Canonical QC flag', flagText};
            end
            rows(end + 1, :) = {'Fit-quality data', ...
                obj.availabilityText(obj.fieldOr(qc, 'xi2DataAvailable', false))};
            rows(end + 1, :) = {'Photon-count data', ...
                obj.availabilityText(obj.fieldOr(qc, 'photonDataAvailable', false))};
            rows(end + 1, :) = {'Cells flagged warning', ...
                flimgui.model.TableAdapter.formatValue(obj.fieldOr(qc, 'nCellsFlaggedWarn', NaN))};
            rows(end + 1, :) = {'Cells flagged failure', ...
                flimgui.model.TableAdapter.formatValue(obj.fieldOr(qc, 'nCellsFlaggedFail', NaN))};
        end

        function rows = provenanceRows(obj)
            provenance = obj.Session.Provenance;
            manifest = obj.Session.Manifest;
            rows = {
                'Run status', char(obj.Session.RunStatus);
                'Backend API', char(string(obj.fieldOr(provenance, 'apiVersion', 'Not recorded')));
                'Source fingerprint', char(string(obj.fieldOr(provenance, 'sourceTreeSHA256', 'Not recorded')));
                'Source files', flimgui.model.TableAdapter.formatValue( ...
                    obj.fieldOr(provenance, 'sourceFileCount', NaN));
                'Manifest schema', flimgui.model.TableAdapter.formatValue( ...
                    obj.fieldOr(manifest, 'schemaVersion', NaN))};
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

        function idx = globalObjectIndex(obj, sampleLabel, objectIndex)
            sampleTable = obj.samples();
            match = find(sampleTable.SampleLabel == string(sampleLabel), 1, 'first');
            if isempty(match)
                idx = objectIndex;
            else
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
