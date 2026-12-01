classdef App < handle
    %APP Guided top-level shell for the FLIM Analysis Workbench.
    %   The shell owns stable, named workspace panels and instantiates a
    %   controller only when its panel is first selected. Scientific state
    %   remains in RunSession/PipelineGateway; this class owns navigation and
    %   presentation lifecycle only.

    properties (SetAccess = private)
        Figure
        Gateway
        Session
    end

    properties (Access = private)
        WorkspacePanels struct = struct()       % Title key -> uipanel
        WorkspaceBuildAttempted struct = struct()
        TabControllers struct = struct()        % Title key -> controller (once built)
        HeaderChip
        PhaseButtons struct = struct()
        PhaseSelectors struct = struct()
        ActivePhaseName (1,1) string = "Prepare"
        ActiveWorkspaceName (1,1) string = "Overview"
        ConfigContext (1,1) string = "Essential settings"
        ActiveWorkspaceByPhase struct = struct( ...
            'Prepare', "Overview", 'Run', "Batch Run", 'Explore', "Results")
        SessionListeners = {}
        LastIssueLevel (1,1) string = ""
        LastIssueMessage (1,1) string = ""
        ObservedRecoveryRevision (1,1) double = 0
    end

    properties (Access = private, Constant)
        TabTitles = {'Overview', 'Review', 'Dataset', 'Config', 'Preview', 'Manual Segmentation', 'Batch Run', ...
            'Results', 'Statistics', 'Compare', 'Clustering', 'Spatial Metabolism', 'Phasor', ...
            'Publication Figure', 'Dependencies'}
        Version = '1.1.0-rc1'
    end

    methods
        function obj = App(gateway, session)
            arguments
                gateway (1,1) flimgui.controller.PipelineGateway
                session (1,1) flimgui.model.RunSession
            end
            obj.Gateway = gateway;
            obj.Session = session;
            obj.initializeSessionConfig();
            obj.Session.PresentationNotificationsActive = true;
            obj.ObservedRecoveryRevision = obj.Session.PresentationRecoveryRevision;
            obj.buildUI();
            obj.SessionListeners{end + 1} = obj.Session.addPresentationListener('LogAppended', ...
                @(~, evt) obj.onLogAppended(evt));
            obj.SessionListeners{end + 1} = obj.Session.addPresentationListener('StateChanged', ...
                @(~, ~) obj.refreshShellState());
        end

        function panel = getTab(obj, title)
            %GETTAB Legacy workspace-name alias returning its stable panel.
            %   The historical method selected a uitab as a side effect; keep
            %   that navigation behavior while intentionally returning a panel.
            obj.navigateTo(title);
            panel = obj.rawPanel(title);
        end

        function navigateTo(obj, title)
            %NAVIGATETO Make TITLE's named workspace panel visible.
            title = char(string(title));
            requestedTitle = title;
            title = obj.canonicalTitle(title);
            obj.rawPanel(title); % validate before changing visible state
            if strcmp(title, 'Config')
                obj.ensureWorkspaceBuilt(title);
                configController = obj.controllerFor(title);
                if ~isempty(configController)
                    configController.activatePresentation();
                    context = obj.ConfigContext;
                    if strcmp(requestedTitle, 'Advanced settings')
                        context = "Advanced settings";
                    elseif strcmp(requestedTitle, 'Essential settings')
                        context = "Essential settings";
                    end
                    if context == "Advanced settings", profile = 'advanced'; else, profile = 'essential'; end
                    if configController.setProfile(profile)
                        obj.ConfigContext = context;
                    end
                end
            end
            phase = obj.phaseForTitle(title);
            obj.showWorkspace(title, phase);
        end

        function name = activePhase(obj)
            %ACTIVEPHASE Public inspection hook used by UI interaction tests.
            name = char(obj.ActivePhaseName);
        end

        function name = activeWorkspace(obj)
            %ACTIVEWORKSPACE Return the currently visible named workspace.
            name = char(obj.ActiveWorkspaceName);
        end

        function value = isWorkspaceBuilt(obj, title)
            %ISWORKSPACEBUILT Whether TITLE's controller has been created.
            key = matlab.lang.makeValidName(char(string(title)));
            value = isfield(obj.TabControllers, key) && ...
                ~isempty(obj.TabControllers.(key));
        end

        function controller = workspaceController(obj, title)
            %WORKSPACECONTROLLER Return an existing controller without building it.
            %   This supports lifecycle inspection while keeping unvisited
            %   panels lazy; callers receive [] until that workspace is selected.
            controller = obj.controllerFor(title);
        end

        function registerController(obj, title, controller)
            %REGISTERCONTROLLER Backward-compatible controller ownership hook.
            key = matlab.lang.makeValidName(char(string(title)));
            obj.TabControllers.(key) = controller;
            obj.WorkspaceBuildAttempted.(key) = true;
        end
    end

    methods (Access = private)
        function initializeSessionConfig(obj)
            %INITIALIZESESSIONCONFIG Preserve the historical launch draft without
            % constructing the lazy Config workspace. A loaded run must never
            % supply this editable draft through its serialized manifest.
            if isempty(obj.Session.Config)
                obj.Session.Config = obj.Gateway.getDefaultConfig();
            end
        end

        function buildUI(obj)
            appTheme = flimgui.view.AppTheme;
            obj.Figure = uifigure('Name', 'FLIM Analysis Workbench', ...
                'Position', [60 50 1440 920]);
            theme(obj.Figure, 'dark');
            obj.Figure.CloseRequestFcn = @(~, ~) obj.onClose();
            setappdata(obj.Figure, 'FlimguiApp', obj);

            obj.buildMenuBar();

            mainLayout = uigridlayout(obj.Figure, [2, 1]);
            mainLayout.RowHeight = {appTheme.Spacing.ShellHeaderHeight, '1x'};
            mainLayout.RowSpacing = 0;
            mainLayout.Padding = appTheme.Spacing.NonePadding;
            obj.buildHeader(mainLayout);
            obj.buildWorkspaceHost(mainLayout);

            obj.navigateTo('Overview');
        end

        function buildWorkspaceHost(obj, parent)
            theme = flimgui.view.AppTheme;
            workspaceHost = uipanel(parent, 'BorderType', 'none', ...
                'BackgroundColor', theme.Color.AppBackground, 'Tag', 'WorkspaceHost');
            workspaceHost.Layout.Row = 2;
            workspaceLayout = uigridlayout(workspaceHost, [1, 1]);
            workspaceLayout.Padding = theme.Spacing.NonePadding;
            workspaceLayout.RowSpacing = 0;
            workspaceLayout.ColumnSpacing = 0;

            for idx = 1:numel(obj.TabTitles)
                title = obj.TabTitles{idx};
                key = matlab.lang.makeValidName(title);
                panel = uipanel(workspaceLayout, 'BorderType', 'none', ...
                    'BackgroundColor', theme.Color.AppBackground, ...
                    'Visible', 'off', 'Tag', ['Workspace', key]);
                panel.Layout.Row = 1;
                panel.Layout.Column = 1;
                obj.WorkspacePanels.(key) = panel;
                obj.WorkspaceBuildAttempted.(key) = false;
            end
        end

        function buildHeader(obj, parent)
            theme = flimgui.view.AppTheme;
            headerPanel = uipanel(parent, 'BorderType', 'none', ...
                'BackgroundColor', theme.Color.PanelBackground, 'Tag', 'GuidedWorkspaceHeader');
            headerPanel.Layout.Row = 1;

            headerLayout = uigridlayout(headerPanel, [1, 6]);
            headerLayout.ColumnWidth = {'1x', 86, 86, 86, 190, 218};
            headerLayout.Padding = [12 6 12 6];
            headerLayout.ColumnSpacing = theme.Spacing.ColTight;

            titleLabel = uilabel(headerLayout, ...
                'Text', 'FLIM Analysis Workbench', ...
                'FontWeight', 'bold', 'FontSize', theme.Font.SizeHeading, ...
                'FontColor', theme.Color.TextPrimary, ...
                'Tooltip', 'Guided workspace: Prepare, Run, then Explore.');
            titleLabel.Layout.Column = 1;

            phaseNames = {'Prepare', 'Run', 'Explore'};
            phaseTags = {'PhasePrepare', 'PhaseRun', 'PhaseExplore'};
            phaseTips = { ...
                'Locate data, validate dependencies, and configure the authoritative CLI.', ...
                'Execute and monitor the authoritative CLI workflow.', ...
                'Inspect immutable canonical outputs and saved artifacts.'};
            for idx = 1:numel(phaseNames)
                phase = phaseNames{idx};
                button = uibutton(headerLayout, 'Text', phase, ...
                    'Tag', phaseTags{idx}, 'Tooltip', phaseTips{idx}, ...
                    'ButtonPushedFcn', @(~, ~) obj.activatePhase(phase));
                button.Layout.Column = idx + 1;
                obj.PhaseButtons.(phase) = button;

                selector = uidropdown(headerLayout, ...
                    'Items', obj.titlesForPhase(phase), ...
                    'Tag', ['Phase', phase, 'WorkspaceSelector'], ...
                    'Tooltip', sprintf('Choose a %s workspace.', lower(phase)), ...
                    'Visible', 'off');
                selector.Layout.Column = 5;
                phaseName = phase;
                selector.ValueChangedFcn = @(src, ~) ...
                    obj.onWorkspaceSelectorChanged(phaseName, src.Value);
                obj.PhaseSelectors.(phase) = selector;
                if strcmp(phase, 'Prepare'), selector.Tag = 'PrepareContextDropdown'; end
            end

            obj.HeaderChip = flimgui.view.widgets.StatusChip(headerLayout);
            headerLabel = obj.HeaderChip.handle();
            headerLabel.Tag = 'GuidedWorkspaceStatus';
            headerLabel.Layout.Column = 6;
            headerLabel.HorizontalAlignment = 'right';
            headerLabel.FontSize = theme.Font.SizeCaption;
            obj.refreshHeaderChip();
        end

        function onWorkspaceSelectorChanged(obj, phase, title)
            if strcmp(char(obj.ActivePhaseName), phase)
                obj.navigateTo(title);
            end
        end

        function activatePhase(obj, phase)
            phase = char(string(phase));
            validPhases = {'Prepare', 'Run', 'Explore'};
            if ~ismember(phase, validPhases)
                error('flimgui:App:UnknownPhase', ...
                    'Unknown FLIM workflow phase "%s".', phase);
            end
            obj.navigateTo(obj.ActiveWorkspaceByPhase.(phase));
        end

        function showWorkspace(obj, title, phase)
            title = char(string(title));
            phase = char(string(phase));
            previousTitle = char(obj.ActiveWorkspaceName);
            isChangingWorkspace = ~strcmp(previousTitle, title);
            if isChangingWorkspace && ~isempty(previousTitle)
                obj.deactivateController(previousTitle);
            end
            for idx = 1:numel(obj.TabTitles)
                candidate = obj.TabTitles{idx};
                panel = obj.rawPanel(candidate);
                panel.Visible = obj.onOff(strcmp(candidate, title));
            end
            obj.ensureWorkspaceBuilt(title);
            obj.ActivePhaseName = string(phase);
            obj.ActiveWorkspaceName = string(title);
            obj.ActiveWorkspaceByPhase.(phase) = string(title);
            obj.refreshPhaseButtons();
            obj.refreshPhaseSelectors();
            obj.activateController(title);
        end

        function refreshPhaseSelectors(obj)
            phaseNames = {'Prepare', 'Run', 'Explore'};
            for idx = 1:numel(phaseNames)
                phase = phaseNames{idx};
                selector = obj.PhaseSelectors.(phase);
                selector.Visible = obj.onOff(strcmp(phase, obj.ActivePhaseName));
                title = char(obj.ActiveWorkspaceByPhase.(phase));
                if strcmp(phase, 'Prepare')
                    if strcmp(title, 'Config'), title = char(obj.ConfigContext); end
                    if strcmp(title, 'Dependencies') || strcmp(title, 'Manual Segmentation'), title = 'Capabilities'; end
                    if strcmp(title, 'Preview'), title = 'Dataset'; end
                end
                if ismember(title, selector.Items)
                    selector.Value = title;
                end
            end
        end

        function refreshPhaseButtons(obj)
            theme = flimgui.view.AppTheme;
            phaseNames = {'Prepare', 'Run', 'Explore'};
            for idx = 1:numel(phaseNames)
                name = phaseNames{idx};
                button = obj.PhaseButtons.(name);
                if strcmp(name, obj.ActivePhaseName)
                    button.BackgroundColor = theme.Color.AccentDark;
                    button.FontColor = theme.Color.TextPrimary;
                    button.FontWeight = 'bold';
                else
                    button.BackgroundColor = theme.Color.InsetBackground;
                    button.FontColor = theme.Color.TextSecondary;
                    button.FontWeight = 'normal';
                end
            end
        end

        function ensureWorkspaceBuilt(obj, title)
            key = matlab.lang.makeValidName(char(string(title)));
            if obj.WorkspaceBuildAttempted.(key)
                return;
            end
            obj.WorkspaceBuildAttempted.(key) = true;
            panel = obj.rawPanel(title);
            try
                controller = obj.buildController(title);
                obj.TabControllers.(key) = controller;
            catch ME
                if ~isempty(panel.Children)
                    delete(panel.Children);
                end
                obj.addPlaceholder(panel, sprintf('%s — failed to load', title), ...
                    'Open the status tooltip for the full presentation error.');
                obj.TabControllers.(key) = [];
                obj.recordPresentationIssue('error', sprintf('%s could not open: %s', title, ME.message));
            end
        end

        function controller = buildController(obj, title)
            switch title
                case {'Overview', 'Review'}
                    controller = flimgui.view.tabs.PrepareTab(obj.rawPanel(title), ...
                        obj.Gateway, obj.Session, @(target) obj.navigateTo(target), strcmp(title, 'Review'));
                case 'Dataset'
                    controller = obj.buildDatasetTab();
                case 'Config'
                    controller = obj.buildConfigTab();
                case 'Preview'
                    controller = obj.buildPreviewTab();
                case 'Manual Segmentation'
                    controller = obj.buildManualSegmentationTab();
                case 'Batch Run'
                    controller = obj.buildBatchRunTab();
                case 'Results'
                    controller = obj.buildResultsTab();
                case 'Statistics'
                    controller = obj.buildStatsTab();
                case 'Compare'
                    controller = obj.buildCompareTab();
                case 'Clustering'
                    controller = obj.buildClusteringTab();
                case 'Spatial Metabolism'
                    controller = obj.buildSpatialMetabolismTab();
                case 'Phasor'
                    controller = obj.buildPhasorTab();
                case 'Publication Figure'
                    controller = obj.buildPublicationFigureTab();
                case 'Dependencies'
                    controller = obj.buildDependenciesTab();
                otherwise
                    error('flimgui:App:UnknownWorkspace', ...
                        'Unknown FLIM workspace "%s".', title);
            end
        end

        function activateController(obj, title)
            controller = obj.controllerFor(title);
            if ~isempty(controller) && ismethod(controller, 'activatePresentation')
                controller.activatePresentation();
            end
        end

        function deactivateController(obj, title)
            controller = obj.controllerFor(title);
            if ~isempty(controller) && ismethod(controller, 'deactivatePresentation')
                controller.deactivatePresentation();
            end
        end

        function controller = controllerFor(obj, title)
            key = matlab.lang.makeValidName(char(string(title)));
            controller = [];
            if isfield(obj.TabControllers, key)
                controller = obj.TabControllers.(key);
            end
        end

        function buildMenuBar(obj)
            fileMenu = uimenu(obj.Figure, 'Text', 'File');
            uimenu(fileMenu, 'Text', 'Open Dataset Folder...', ...
                'MenuSelectedFcn', @(~, ~) obj.onOpenDatasetFolder());
            uimenu(fileMenu, 'Text', 'Exit', 'Separator', 'on', ...
                'MenuSelectedFcn', @(~, ~) obj.onClose());

            helpMenu = uimenu(obj.Figure, 'Text', 'Help');
            uimenu(helpMenu, 'Text', 'About FLIM Analysis Workbench...', ...
                'MenuSelectedFcn', @(~, ~) obj.onAbout());
            uimenu(helpMenu, 'Text', 'Open README', ...
                'MenuSelectedFcn', @(~, ~) obj.onOpenReadme());
        end

        function onOpenDatasetFolder(obj)
            obj.navigateTo('Dataset');
            datasetPanel = obj.rawPanel('Dataset');
            browseButton = findobj(datasetPanel, 'Type', 'uibutton', 'Text', 'Browse...');
            if ~isempty(browseButton)
                browseButton(1).ButtonPushedFcn(browseButton(1), []);
            end
        end

        function onAbout(obj)
            guiInfo = flimgui.getVersion();
            lines = { ...
                'FLIM Analysis Workbench', ...
                '', ...
                'An interactive workbench for the Metabolic FLIM Pipeline - dataset', ...
                'validation, authoritative batch execution, canonical result browsing,', ...
                'statistics review, and publication figure generation.', ...
                '', ...
                sprintf('Version: %s', obj.Version), ...
                sprintf('Required backend API major: %d', ...
                    guiInfo.requiredBackendApiMajor), ...
                sprintf('Connected backend API: %s', obj.Gateway.Capabilities.apiVersion), ...
                sprintf('FLIM_Pipeline location: %s', obj.Gateway.PipelineRoot), ...
                'License: MIT - see FLIM_GUI/LICENSE', ...
                'Copyright (c) 2026 Cyrus Kazemiraad'};
            uialert(obj.Figure, lines, 'About', 'Icon', 'info');
        end

        function onOpenReadme(obj)
            guiRoot = fileparts(fileparts(mfilename('fullpath')));
            readmePath = fullfile(guiRoot, 'README.md');
            if isfile(readmePath)
                edit(readmePath);
            else
                uialert(obj.Figure, sprintf('README.md not found at:\n%s', readmePath), 'Not Found');
            end
        end

        function addPlaceholder(~, parent, title, detail)
            layout = uigridlayout(parent, [2, 1]);
            layout.RowHeight = {'1x', 30};
            layout.Padding = flimgui.view.AppTheme.Spacing.PagePadding;
            uilabel(layout, 'Text', title, ...
                'FontWeight', 'bold', 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'bottom');
            uilabel(layout, 'Text', detail, ...
                'FontAngle', 'italic', 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'top', ...
                'FontColor', flimgui.view.AppTheme.Color.TextSecondary);
        end

        function controller = buildConfigTab(obj)
            configService = flimgui.controller.ConfigService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.ConfigTab(obj.rawPanel('Config'), configService, obj.Session);
        end

        function controller = buildDatasetTab(obj)
            configService = flimgui.controller.ConfigService(obj.Gateway, obj.Session);
            datasetService = flimgui.controller.DatasetService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.DatasetTab(obj.rawPanel('Dataset'), datasetService, configService, obj.Session);
        end

        function controller = buildPreviewTab(obj)
            previewService = flimgui.controller.SegmentationPreviewService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.PreviewTab(obj.rawPanel('Preview'), previewService, obj.Session);
        end

        function controller = buildManualSegmentationTab(obj)
            manualService = flimgui.controller.ManualSegmentationService(obj.Gateway, obj.Session);
            previewService = flimgui.controller.SegmentationPreviewService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.ManualSegmentationTab( ...
                obj.rawPanel('Manual Segmentation'), manualService, previewService, obj.Session);
        end

        function controller = buildBatchRunTab(obj)
            batchRunService = flimgui.controller.BatchRunService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.BatchRunTab(obj.rawPanel('Batch Run'), ...
                batchRunService, obj.Session, @(target) obj.navigateTo(target));
        end

        function controller = buildResultsTab(obj)
            exportService = flimgui.controller.CanonicalExportService(obj.Session);
            controller = flimgui.view.tabs.ResultsTab( ...
                obj.rawPanel('Results'), obj.Session, exportService);
        end

        function controller = buildStatsTab(obj)
            statsService = flimgui.controller.StatsService(obj.Gateway, obj.Session);
            comparisonService = flimgui.controller.ComparisonService(obj.Gateway, obj.Session);
            robustStatsService = flimgui.controller.RobustStatsService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.StatsTab(obj.rawPanel('Statistics'), ...
                statsService, comparisonService, robustStatsService, obj.Session);
        end

        function controller = buildCompareTab(obj)
            comparisonService = flimgui.controller.ComparisonService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.CompareTab(obj.rawPanel('Compare'), comparisonService, obj.Session);
        end

        function controller = buildClusteringTab(obj)
            clusteringService = flimgui.controller.ClusteringService(obj.Gateway, obj.Session);
            comparisonService = flimgui.controller.ComparisonService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.ClusteringTab( ...
                obj.rawPanel('Clustering'), clusteringService, comparisonService, obj.Session);
        end

        function controller = buildSpatialMetabolismTab(obj)
            controller = flimgui.view.tabs.SpatialMetabolismTab( ...
                obj.rawPanel('Spatial Metabolism'), obj.Session);
        end

        function controller = buildPhasorTab(obj)
            configService = flimgui.controller.ConfigService(obj.Gateway, obj.Session);
            comparisonService = flimgui.controller.ComparisonService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.PhasorTab( ...
                obj.rawPanel('Phasor'), configService, comparisonService, obj.Session);
        end

        function controller = buildPublicationFigureTab(obj)
            statsService = flimgui.controller.StatsService(obj.Gateway, obj.Session);
            figureExportService = flimgui.controller.FigureExportService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.PublicationFigureTab( ...
                obj.rawPanel('Publication Figure'), statsService, figureExportService, obj.Session);
        end

        function controller = buildDependenciesTab(obj)
            dependencyCheckService = flimgui.controller.DependencyCheckService(obj.Gateway, obj.Session);
            controller = flimgui.view.tabs.DependenciesTab( ...
                obj.rawPanel('Dependencies'), dependencyCheckService, obj.Session);
        end

        function panel = rawPanel(obj, title)
            key = matlab.lang.makeValidName(obj.canonicalTitle(title));
            if ~isfield(obj.WorkspacePanels, key)
                error('flimgui:App:UnknownWorkspace', ...
                    'Unknown FLIM workspace "%s".', char(string(title)));
            end
            panel = obj.WorkspacePanels.(key);
        end

        function phase = phaseForTitle(~, title)
            title = char(string(title));
            if ismember(title, {'Overview', 'Review', 'Dataset', 'Config', 'Preview', ...
                    'Manual Segmentation', 'Dependencies'})
                phase = 'Prepare';
            elseif strcmp(title, 'Batch Run')
                phase = 'Run';
            else
                phase = 'Explore';
            end
        end

        function titles = titlesForPhase(obj, phase)
            if strcmp(phase, 'Prepare')
                titles = {'Overview', 'Dataset', 'Essential settings', 'Review', 'Advanced settings', 'Capabilities'};
                return;
            end
            matching = cellfun(@(title) strcmp(obj.phaseForTitle(title), phase), obj.TabTitles);
            titles = obj.TabTitles(matching);
        end

        function refreshShellState(obj)
            obj.clearResolvedPresentationIssue();
            obj.refreshHeaderChip();
        end

        function clearResolvedPresentationIssue(obj)
            % Only a semantic recovery boundary may clear compact shell
            % state. Informational log lines must not erase an unresolved
            % error from the current run/open attempt.
            revision = obj.Session.PresentationRecoveryRevision;
            if revision == obj.ObservedRecoveryRevision
                return;
            end
            obj.ObservedRecoveryRevision = revision;
            obj.LastIssueLevel = "";
            obj.LastIssueMessage = "";
        end

        function recordPresentationIssue(obj, level, message)
            obj.LastIssueLevel = lower(string(level));
            obj.LastIssueMessage = string(message);
            obj.refreshHeaderChip();
        end

        function refreshHeaderChip(obj)
            missing = obj.Gateway.missingFunctions();
            backendDetail = sprintf('Authoritative backend:\n%s', char(obj.Gateway.PipelineRoot));
            if ~isempty(missing)
                obj.HeaderChip.setError('Backend missing');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nMissing function(s):\n%s', ...
                    backendDetail, strjoin(cellstr(string(missing)), newline));
            elseif obj.LastIssueLevel == "error"
                obj.HeaderChip.setError('Latest presentation error');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nLatest GUI error:\n%s', ...
                    backendDetail, char(obj.LastIssueMessage));
            elseif obj.Session.RunStatus == "running"
                obj.HeaderChip.setBusy('CLI running');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nThe authoritative CLI is running.', backendDetail);
            elseif obj.Session.RunStatus == "failed"
                obj.HeaderChip.setError('Run failed');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nThe authoritative CLI reported a failed run.', backendDetail);
            elseif obj.Session.RunStatus == "cancelled"
                obj.HeaderChip.setWarning('Run cancelled');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nThe authoritative CLI run was cancelled.', backendDetail);
            elseif obj.Session.ResultsStale
                obj.HeaderChip.setWarning('Results stale');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nDisplayed canonical results are from the last completed run. The draft changed; rerun before interpretation or export.', backendDetail);
            elseif obj.LastIssueLevel == "warning"
                obj.HeaderChip.setWarning('Attention required');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nLatest GUI warning:\n%s', ...
                    backendDetail, char(obj.LastIssueMessage));
            elseif obj.Session.RunStatus == "completed"
                obj.HeaderChip.setSuccess('CLI result loaded');
                obj.HeaderChip.handle().Tooltip = sprintf('%s\n\nA completed canonical CLI result is loaded.', backendDetail);
            else
                obj.HeaderChip.setSuccess('CLI ready');
                obj.HeaderChip.handle().Tooltip = backendDetail;
            end
        end

        function onLogAppended(obj, evt)
            entry = evt.Entry;
            fprintf('[FLIM_GUI %s] %s: %s\n', string(entry.time, 'HH:mm:ss'), ...
                upper(entry.level), entry.message);
            level = lower(string(entry.level));
            if level == "error" || level == "warning"
                obj.recordPresentationIssue(level, entry.message);
            end
        end

        function onClose(obj)
            obj.deactivateController(char(obj.ActiveWorkspaceName));
            obj.Session.deactivatePresentation();
            obj.SessionListeners = {};
            if obj.Session.RunStatus == "running"
                obj.Session.requestCancel();
                obj.Session.log('warning', ...
                    ['Window closed during an active run. Cooperative cancellation was requested; ' ...
                     'the backend will mark any output as cancelled at its next safe checkpoint.']);
            end
            if ~isempty(obj.Figure) && isvalid(obj.Figure)
                rmappdata(obj.Figure, 'FlimguiApp');
                delete(obj.Figure);
            end
        end
    end

    methods (Static, Access = private)
        function title = canonicalTitle(title)
            title = char(string(title));
            if ismember(title, {'Essential settings', 'Advanced settings'}), title = 'Config'; end
            if strcmp(title, 'Capabilities'), title = 'Dependencies'; end
        end
        function value = onOff(condition)
            if condition
                value = 'on';
            else
                value = 'off';
            end
        end
    end
end
