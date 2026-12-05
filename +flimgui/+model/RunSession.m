classdef RunSession < handle
    %RUNSESSION Shared mutable state for one FLIM_GUI session.
    %
    %   A single RunSession instance is created at launch and passed to
    %   every service/tab. It holds the current config/dataset/results and
    %   fires a LogAppended event that any UI widget (see LogPanel) can
    %   subscribe to, so services never need a direct reference to a log
    %   widget - they just call session.log(...).

    properties
        Config = []
        Dataset = []
        ScaleInfo = []
        ModeInfo = []
        DatasetRoot (1,1) string = ""
        OutputRoot (1,1) string = ""

        MainTable = table()
        CellNetworkTable = table()
        ImageToCellMap = table()
        GroupedTable = table()
        MeanGroupedTable = table()
        StatsResults = struct()
        GroupAssignments = table()
        LoadedRun = struct()
        Manifest = struct()
        RunConfig = []
        ArtifactIndex = struct([])
        Provenance = struct()
        RunStatus (1,1) string = "idle"
        ResultsStale (1,1) logical = false
        PresentationNotificationsActive (1,1) logical = true

        LogEntries = struct('time', {}, 'level', {}, 'message', {})

        CancelRequested (1,1) logical = false
        ConfigDraftDirty (1,1) logical = false
        DatasetSelectionDirty (1,1) logical = false
    end

    properties (SetAccess = private)
        ReviewSnapshot = struct()
        % GUI-only monotonic markers. Views use these to discard stale
        % presentation selections without changing scientific state.
        RunAttemptRevision (1,1) double = 0
        BoundRunRevision (1,1) double = 0
        PresentationRecoveryRevision (1,1) double = 0
    end

    properties (Access = private)
        % Listener handles owned by the current presentation (App/tabs).
        % Keeping these here lets close teardown detach every controller
        % callback before the figure and its views are deleted.
        PresentationListeners = {}
    end

    events
        LogAppended
        StateChanged
    end

    methods
        function bindAppliedConfig(obj, config)
            % ConfigService has validated this complete draft. Bind GUI state
            % together so a different applied root cannot retain an old report.
            oldRoot = obj.valueOr(obj.Config, 'datasetRoot', '');
            if ~isequaln(obj.Config, config) && ~isempty(fieldnames(obj.LoadedRun))
                obj.ResultsStale = true;
            end
            obj.Config = config;
            obj.ConfigDraftDirty = false;
            if ~isequaln(oldRoot, config.datasetRoot)
                obj.DatasetRoot = string(config.datasetRoot);
                obj.Dataset = []; obj.ScaleInfo = []; obj.ModeInfo = [];
                obj.DatasetSelectionDirty = false;
            end
            obj.clearPreflight();
            obj.notifyStateChanged();
        end

        function beginNewAnalysis(obj)
            % Clear presentation atomically. Config and the GUI draft survive.
            if obj.RunStatus == "running", return; end
            fresh = flimgui.model.RunSession();
            fields = {'Dataset','ScaleInfo','ModeInfo','DatasetRoot','OutputRoot', ...
                'MainTable','CellNetworkTable','ImageToCellMap','GroupedTable','MeanGroupedTable', ...
                'StatsResults','GroupAssignments','LoadedRun','Manifest','RunConfig','ArtifactIndex', ...
                'Provenance','RunStatus','ResultsStale','CancelRequested','DatasetSelectionDirty'};
            for i = 1:numel(fields), obj.(fields{i}) = fresh.(fields{i}); end
            obj.clearPreflight();
            obj.BoundRunRevision = obj.BoundRunRevision + 1;
            obj.PresentationRecoveryRevision = obj.PresentationRecoveryRevision + 1;
            obj.notifyStateChanged();
        end

        function bindPreflight(obj, result, datasetRoot, config)
            obj.ReviewSnapshot = struct('result', result, 'datasetRoot', char(datasetRoot), 'config', config);
            obj.notifyStateChanged();
        end

        function clearPreflight(obj)
            obj.ReviewSnapshot = struct();
        end

        function tf = isPreflightCurrent(obj)
            r = obj.ReviewSnapshot;
            tf = ~obj.ConfigDraftDirty && ~obj.DatasetSelectionDirty && obj.RunStatus ~= "running" && ...
                isfield(r, 'result') && r.result.ok && ~isempty(obj.Config) && ...
                isfield(obj.Config, 'datasetRoot') && ...
                strcmp(r.datasetRoot, obj.Config.datasetRoot) && isequaln(r.config, obj.Config);
        end

        function log(obj, level, varargin)
            %LOG Append a log entry and notify listeners.
            %   session.log('info', 'Found %d samples.', n)
            level = lower(string(level));
            if numel(varargin) >= 1
                message = string(sprintf(varargin{1}, varargin{2:end}));
            else
                message = "";
            end
            entry = struct('time', datetime('now'), 'level', char(level), 'message', char(message));
            obj.LogEntries(end + 1) = entry;
            if numel(obj.LogEntries) > 500
                obj.LogEntries = obj.LogEntries((end - 499):end);
            end
            if obj.PresentationNotificationsActive
                notify(obj, 'LogAppended', flimgui.model.LogEventData(entry));
            end
        end

        function notifyStateChanged(obj)
            if isfield(obj.ReviewSnapshot, 'config') && ...
                    (obj.ConfigDraftDirty || obj.DatasetSelectionDirty || ~isequaln(obj.ReviewSnapshot.config, obj.Config))
                obj.clearPreflight();
            end
            if obj.PresentationNotificationsActive
                notify(obj, 'StateChanged');
            end
        end

        function listener = addPresentationListener(obj, eventName, callback)
            % Register a view/controller callback under the session owner.
            % A closed session remains usable for bounded logging and state
            % inspection, but must not accept callbacks for deleted views.
            if ~obj.PresentationNotificationsActive
                listener = [];
                return
            end

            listener = addlistener(obj, eventName, callback);
            obj.PresentationListeners{end + 1} = listener;
        end

        function deactivatePresentation(obj)
            % Stop presentation notifications and detach every registered
            % App/tab listener before the owning figure is deleted.
            obj.PresentationNotificationsActive = false;
            for i = 1:numel(obj.PresentationListeners)
                listener = obj.PresentationListeners{i};
                if ~isempty(listener) && isvalid(listener)
                    delete(listener);
                end
            end
            obj.PresentationListeners = {};
        end

        function requestCancel(obj)
            obj.CancelRequested = true;
        end

        function resetCancel(obj)
            obj.CancelRequested = false;
        end

        function beginRunAttempt(obj)
            %BEGINRUNATTEMPT Begin a guarded GUI presentation attempt.
            %   This does not relax Review requirements or perform science;
            %   BatchRunTab calls it only after confirming a current Review.
            %   Preserve any old canonical result while the new CLI attempt
            %   is in flight, and mark it stale until a completed result binds.
            if obj.RunStatus == "running"
                return;
            end
            if obj.hasCanonicalResult()
                obj.ResultsStale = true;
            end
            obj.resetCancel();
            obj.RunStatus = "running";
            obj.RunAttemptRevision = obj.RunAttemptRevision + 1;
            obj.PresentationRecoveryRevision = obj.PresentationRecoveryRevision + 1;
            obj.notifyStateChanged();
        end

        function bindLoadedRun(obj, runResult)
            %BINDLOADEDRUN Atomically replace every backend-derived field.
            %   Both a newly completed run and a previous-run load pass
            %   through this method so stale tables from an earlier run
            %   cannot survive when an optional artifact is absent.
            obj.clearPreflight();
            obj.LoadedRun = runResult;
            obj.DatasetSelectionDirty = false;
            if isfield(runResult, 'manifest')
                obj.Manifest = runResult.manifest;
            elseif isfield(runResult, 'manifestPath') && isfile(runResult.manifestPath)
                obj.Manifest = jsondecode(fileread(runResult.manifestPath));
            else
                obj.Manifest = struct();
            end
            if isfield(runResult, 'status')
                obj.RunStatus = string(runResult.status);
            else
                obj.RunStatus = "unknown";
            end
            obj.ResultsStale = false;

            obj.RunConfig = obj.valueOr(runResult, 'config', []);
            if isfield(obj.Manifest, 'artifacts')
                obj.ArtifactIndex = obj.Manifest.artifacts;
            else
                obj.ArtifactIndex = struct([]);
            end
            if isfield(obj.Manifest, 'sourceProvenance')
                obj.Provenance = obj.Manifest.sourceProvenance;
            else
                obj.Provenance = struct();
            end

            obj.OutputRoot = string(obj.valueOr(runResult, 'outputRoot', ""));
            % Config remains the editable draft. Preserve it when a previous
            % run is loaded; RunConfig is the immutable effective config
            % associated with the displayed canonical artifacts.
            if isempty(obj.Config)
                obj.Config = obj.RunConfig;
            end
            obj.Dataset = obj.valueOr(runResult, 'dataset', []);
            obj.ScaleInfo = obj.valueOr(runResult, 'scaleInfo', []);
            if isfield(runResult, 'preflight') && isfield(runResult.preflight, 'modeInfo')
                obj.ModeInfo = runResult.preflight.modeInfo;
            elseif isfield(runResult, 'mode')
                obj.ModeInfo = struct('mode', runResult.mode, 'source', 'loaded-run');
            elseif isfield(obj.Manifest, 'resolutionMode')
                obj.ModeInfo = struct('mode', obj.Manifest.resolutionMode, 'source', 'manifest');
            else
                obj.ModeInfo = [];
            end
            if ~isempty(obj.RunConfig) && isfield(obj.RunConfig, 'datasetRoot') && ...
                    ~isempty(obj.RunConfig.datasetRoot)
                obj.DatasetRoot = string(obj.RunConfig.datasetRoot);
            elseif isstruct(obj.Dataset) && isfield(obj.Dataset, 'root') && ...
                    ~isempty(obj.Dataset.root)
                obj.DatasetRoot = string(obj.Dataset.root);
            end

            obj.MainTable = obj.valueOr(runResult, 'mainTable', table());
            obj.CellNetworkTable = obj.valueOr(runResult, 'cellNetworkTable', table());
            obj.ImageToCellMap = obj.valueOr(runResult, 'imageToCellMap', table());
            obj.GroupedTable = obj.valueOr(runResult, 'groupedTable', table());
            obj.MeanGroupedTable = obj.valueOr(runResult, 'meanGroupedTable', table());
            obj.StatsResults = obj.valueOr(runResult, 'statsResults', struct());
            obj.GroupAssignments = obj.valueOr(runResult, 'groupAssignments', table());
            obj.BoundRunRevision = obj.BoundRunRevision + 1;
            if obj.RunStatus == "completed"
                obj.PresentationRecoveryRevision = obj.PresentationRecoveryRevision + 1;
            end
            obj.notifyStateChanged();
        end

        function names = hiddenChannelIntensityColumns(obj)
            %HIDDENCHANNELINTENSITYCOLUMNS Per-cell columns the loaded run keeps out of comparisons.
            %   Read from the run manifest's reporting record (backend December
            %   2026 and later): the per-channel intensity and photon-count
            %   columns, unless that run set
            %   stats.includeChannelIntensityEndpoints. Runs without the record
            %   hide nothing, so older runs display as before.
            names = {};
            if ~isstruct(obj.Manifest) || ~isfield(obj.Manifest, 'reporting')
                return;
            end
            reporting = obj.Manifest.reporting;
            if isfield(reporting, 'includeChannelIntensityEndpoints') && ...
                    logical(reporting.includeChannelIntensityEndpoints)
                return;
            end
            if isfield(reporting, 'channelIntensityColumns')
                names = cellstr(string(reporting.channelIntensityColumns));
                names = reshape(names, 1, []);
            end
        end

        function artifacts = completedArtifacts(obj, kind, sampleLabel)
            %COMPLETEDARTIFACTS Manifest entries eligible for presentation.
            arguments
                obj
                kind (1,1) string = ""
                sampleLabel (1,1) string = ""
            end

            artifacts = struct([]);
            index = obj.ArtifactIndex;
            if isempty(index)
                return;
            end
            keep = false(size(index));
            for idx = 1:numel(index)
                entry = index(idx);
                if ~isfield(entry, 'state') || ~strcmp(char(entry.state), 'completed')
                    continue;
                end
                if strlength(kind) > 0 && (~isfield(entry, 'kind') || ...
                        ~strcmp(char(entry.kind), char(kind)))
                    continue;
                end
                if strlength(sampleLabel) > 0 && (~isfield(entry, 'sampleLabel') || ...
                        ~strcmp(char(entry.sampleLabel), char(sampleLabel)))
                    continue;
                end
                keep(idx) = true;
            end
            artifacts = index(keep);
        end

        function artifacts = orderedOverlayArtifacts(obj, label)
            %ORDEREDOVERLAYARTIFACTS Completed overlays of LABEL, intended figure first.
            %   The backend (December 2026) writes <sanitizedLabel>_Overlay_display.json
            %   beside each sample's overlays. Its "overlays" array lists the
            %   rendered figures in their intended order (the NAD(P)H lifetime
            %   figure first, then ORR and OMI). Those artifacts come first, in
            %   that order, followed by the remaining overlays (label masks and
            %   so on) in manifest order. Without a readable record (older runs)
            %   the manifest order is returned unchanged. Presentation order only.
            arguments
                obj
                label (1,1) string
            end
            artifacts = obj.completedArtifacts("overlay", label);
            if isempty(artifacts)
                return;
            end
            firstPath = obj.artifactPath(artifacts(1));
            if isempty(firstPath)
                return;
            end
            folder = fileparts(firstPath);
            ordered = flimgui.model.RunSession.overlayDisplayOrder(folder, label);
            if isempty(ordered)
                return;
            end
            names = cell(1, numel(artifacts));
            for idx = 1:numel(artifacts)
                [~, name, extension] = fileparts(char(artifacts(idx).file));
                names{idx} = [name, extension];
            end
            order = zeros(1, 0);
            for k = 1:numel(ordered)
                hit = find(strcmp(names, ordered{k}), 1, 'first');
                if ~isempty(hit) && ~ismember(hit, order)
                    order(end + 1) = hit; %#ok<AGROW>
                end
            end
            rest = setdiff(1:numel(artifacts), order, 'stable');
            artifacts = artifacts([order, rest]);
        end

        function pathValue = artifactPath(obj, artifact)
            %ARTIFACTPATH Resolve one completed manifest-relative path.
            pathValue = '';
            if ~isstruct(artifact) || ~isscalar(artifact) || ...
                    ~isfield(artifact, 'state') || ...
                    ~strcmp(char(artifact.state), 'completed') || ...
                    ~isfield(artifact, 'file') || isempty(artifact.file) || ...
                    strlength(obj.OutputRoot) == 0
                return;
            end
            relativePath = char(artifact.file);
            if startsWith(relativePath, filesep) || contains(relativePath, '..')
                return;
            end
            pathValue = fullfile(char(obj.OutputRoot), relativePath);
        end

        function bindValidatedDataset(obj, validation, datasetRoot)
            %BINDVALIDATEDDATASET Bind authoritative preflight context.
            %   Changing or revalidating the dataset makes any previously
            %   displayed completed run stale until a new completed run is
            %   atomically bound through BINDLOADEDRUN.
            obj.clearPreflight();
            hadCanonicalRun = obj.RunStatus == "completed" || ...
                strlength(obj.OutputRoot) > 0 || ...
                (isstruct(obj.Manifest) && isfield(obj.Manifest, 'status') && ...
                 strcmp(char(string(obj.Manifest.status)), 'completed'));

            obj.Dataset = obj.valueOr(validation, 'dataset', []);
            obj.ScaleInfo = obj.valueOr(validation, 'scaleInfo', []);
            obj.ModeInfo = obj.valueOr(validation, 'modeInfo', []);
            obj.DatasetRoot = string(datasetRoot);
            obj.DatasetSelectionDirty = false;
            if ~isempty(obj.Config)
                obj.Config.datasetRoot = char(obj.DatasetRoot);
            end
            obj.ResultsStale = hadCanonicalRun;
            obj.notifyStateChanged();
        end
    end

    methods (Static, Access = private)
        function value = valueOr(source, fieldName, fallback)
            if isfield(source, fieldName)
                value = source.(fieldName);
            else
                value = fallback;
            end
        end

        function files = overlayDisplayOrder(folder, label)
            %OVERLAYDISPLAYORDER Overlay file names listed by the sample's display record.
            %   Reads <makeValidName(label)>_Overlay_display.json in FOLDER, or
            %   failing that the folder's *_Overlay_display.json whose
            %   sampleLabel is LABEL. Returns {} when no readable record exists.
            files = {};
            candidates = {fullfile(folder, [matlab.lang.makeValidName(char(label)), ...
                '_Overlay_display.json'])};
            listing = dir(fullfile(folder, '*_Overlay_display.json'));
            for idx = 1:numel(listing)
                candidates{end + 1} = fullfile(listing(idx).folder, listing(idx).name); %#ok<AGROW>
            end
            for idx = 1:numel(candidates)
                if ~isfile(candidates{idx})
                    continue;
                end
                try
                    record = jsondecode(fileread(candidates{idx}));
                    if idx > 1 && ~(isfield(record, 'sampleLabel') && ...
                            strcmp(char(string(record.sampleLabel)), char(label)))
                        continue;
                    end
                    entries = record.overlays;
                    if isstruct(entries)
                        entries = num2cell(entries);
                    end
                    files = cellfun(@(entry) char(string(entry.file)), entries, ...
                        'UniformOutput', false);
                    files = reshape(files, 1, []);
                    return;
                catch
                    files = {};
                end
            end
        end
    end

    methods (Access = private)
        function tf = hasCanonicalResult(obj)
            tf = obj.RunStatus == "completed" || strlength(obj.OutputRoot) > 0 || ...
                (isstruct(obj.Manifest) && isfield(obj.Manifest, 'status') && ...
                 strcmp(char(string(obj.Manifest.status)), 'completed'));
        end
    end
end
