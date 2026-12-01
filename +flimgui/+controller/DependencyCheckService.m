classdef DependencyCheckService < flimgui.controller.PipelineService
    %DEPENDENCYCHECKSERVICE Toolbox/Cellpose/Python/U-Net-folder checks.
    %
    %   Cheap checks (checkAll) run automatically at Dependencies-tab
    %   load; the heavier real-construction check (testCellpose) is
    %   opt-in only, since it may load the out-of-process Python
    %   environment and is noticeably slower. This exists so a missing or
    %   broken optional dependency is surfaced clearly up front, rather
    %   than as a mid-run UndefinedFunction error.

    methods
        function obj = DependencyCheckService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function report = checkAll(obj)
            report = struct();
            report.toolboxes = obj.checkToolboxes();
            report.cellpose = obj.checkCellpose();
            report.segmentationDependency = obj.checkSegmentationDependencyFolder();
        end

        function items = checkToolboxes(obj)
            capabilities = obj.Gateway.getCapabilities();
            checks = capabilities.dependencies.toolboxes;
            items = struct('name', {}, 'ok', {}, 'detail', {});
            for i = 1:numel(checks)
                if checks(i).available
                    detail = sprintf('%s required dependency is available for %s.', ...
                        checks(i).role, checks(i).purpose);
                else
                    detail = sprintf(['MISSING required %s dependency for %s. ' ...
                        'Enable or install %s before using the affected workflow.'], ...
                        checks(i).role, checks(i).purpose, checks(i).name);
                end
                items(end + 1) = struct('name', checks(i).name, ...
                    'ok', checks(i).available, 'detail', detail); %#ok<AGROW>
            end
        end

        function info = checkCellpose(obj)
            capabilities = obj.Gateway.getCapabilities();
            info = struct('classPresent', ...
                capabilities.dependencies.integrations.cellposeClassAvailable, ...
                'pythonVersion', '', 'pythonStatus', '');
            try
                pe = pyenv();
                info.pythonVersion = char(pe.Version);
                info.pythonStatus = char(string(pe.Status));
            catch
                % pyenv itself unavailable in this environment - leave blank.
            end
        end

        function info = testCellpose(~)
            %TESTCELLPOSE Opt-in, heavier check: attempt a real construction.
            info = struct('ok', false, 'detail', '');
            try
                cp = cellpose('Model', 'cyto'); %#ok<NASGU>
                info.ok = true;
                info.detail = 'cellpose(''Model'',''cyto'') constructed successfully.';
            catch ME
                info.ok = false;
                info.detail = ME.message;
            end
        end

        function changed = setSegmentationDependencyDir(obj, selectedFolder)
            %SETSEGMENTATIONDEPENDENCYDIR Update the editable dependency path.
            %   A changed dependency can alter segmentation, so invalidate a
            %   completed canonical result without mutating its run config.
            config = obj.requireConfig();
            selectedFolder = char(string(selectedFolder));
            currentFolder = '';
            if isfield(config, 'segmentationDependencyDir')
                currentFolder = char(string(config.segmentationDependencyDir));
            end
            changed = ~strcmp(currentFolder, selectedFolder);
            if ~changed
                return;
            end

            config.segmentationDependencyDir = selectedFolder;
            obj.Session.Config = config;
            hasCompletedCanonicalResult = obj.Session.RunStatus == "completed" || ...
                strlength(obj.Session.OutputRoot) > 0 || ...
                (isstruct(obj.Session.Manifest) && isscalar(obj.Session.Manifest) && ...
                 isfield(obj.Session.Manifest, 'status') && ...
                 strcmp(char(string(obj.Session.Manifest.status)), 'completed'));
            if hasCompletedCanonicalResult
                obj.Session.ResultsStale = true;
                obj.log('info', ['Set segmentationDependencyDir and marked the displayed ' ...
                    'canonical result stale: %s'], selectedFolder);
            else
                obj.log('info', 'Set segmentationDependencyDir: %s', selectedFolder);
            end
            obj.Session.notifyStateChanged();
        end

        function info = checkSegmentationDependencyFolder(obj)
            config = obj.Session.Config;
            info = struct('folder', '', 'source', 'unresolved until authoritative preflight', ...
                'found', false, 'fileCount', 0, 'errorIdentifier', '', 'detail', '');
            if obj.Session.isPreflightCurrent()
                preflight = obj.Session.ReviewSnapshot.result.preflight;
                folder = preflight.segmentationDependencyDir;
                source = 'authoritative CLI review';
                if strcmp(preflight.mode, 'lowres') && isempty(folder)
                    info.detail = 'No high-resolution dependency is required by the reviewed Large_FOV branch.';
                end
            elseif ~isempty(config) && isfield(config, 'segmentationDependencyDir') && ~isempty(config.segmentationDependencyDir)
                folder = char(config.segmentationDependencyDir);
                source = 'config.segmentationDependencyDir';
            elseif ~isempty(config) && strlength(obj.Session.DatasetRoot) > 0 && ...
                    isfolder(obj.Session.DatasetRoot)
                try
                    preflight = obj.Gateway.preflightFlimAnalysis( ...
                        char(obj.Session.DatasetRoot), config);
                    folder = preflight.segmentationDependencyDir;
                    source = 'authoritative CLI preflight';
                catch ME
                    info.errorIdentifier = ME.identifier;
                    info.detail = ME.message;
                    return;
                end
            else
                return;
            end
            info.folder = folder;
            info.source = source;
            info.found = isfolder(folder);
            if info.found
                info.fileCount = numel(dir(fullfile(folder, '*.m')));
            end
        end
    end
end
