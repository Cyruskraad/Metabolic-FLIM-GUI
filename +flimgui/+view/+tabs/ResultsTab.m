classdef ResultsTab < handle
    %RESULTSTAB Focused, artifact-backed Explore workspace.
    %   Scientific values and rasters originate in a completed CLI run. This
    %   controller owns presentation selection, drawers, and refresh timing;
    %   it never recalculates or rewrites canonical data.

    properties (Access = private)
        Session
        ExportService
        Adapter
        Presentation
        Listeners = {}
        StudioRefreshPending (1,1) logical = false
        LogRefreshPending (1,1) logical = false

        ContentHost
        ContentLayout
        ToolbarLayout
        SamplesDrawer
        DetailsDrawer
        ImageHost
        MainImageContainer
        ComparisonContainer
        MainImage
        ComparisonGrid = []

        ProjectLabel
        SampleList
        AvailabilityLabel
        ArtifactSelector
        CompareButton
        CopyButton
        SingleCellButton
        ActionsMenu
        Status

        DetailsSectionSelector
        DetailSections struct = struct()
        PreviousButton
        NextButton
        ObjectLabel
        IdentityTable
        MetricTable
        QcTable
        ProvenanceTable
        ArtifactTable
        LogTable

        SampleLabels = strings(0, 1)
        SelectedSample (1,1) string = ""
        SelectedObjects = table()
        ObjectIndex (1,1) double = 0
        AvailableArtifacts = struct([])
        SelectedArtifactId (1,1) string = ""
        SamplesDrawerOpen (1,1) logical = true
        DetailsDrawerOpen (1,1) logical = false
        IsCompactLayout (1,1) logical = false
        ApplyingLayout (1,1) logical = false
        ComparisonVisible (1,1) logical = false
        LastArtifactIssueKey (1,1) string = ""
    end

    methods
        function obj = ResultsTab(parentPanel, session, exportService)
            obj.Session = session;
            obj.ExportService = exportService;
            obj.Adapter = flimgui.model.ExploreDataAdapter(session);
            obj.Presentation = flimgui.view.PresentationActivation();
            obj.buildUI(parentPanel);
            obj.Listeners{end + 1} = obj.Session.addPresentationListener('StateChanged', ...
                @(~, ~) obj.requestStudioRefresh());
            obj.Listeners{end + 1} = obj.Session.addPresentationListener('LogAppended', ...
                @(~, ~) obj.requestLogRefresh());
            obj.refreshStudio();
        end

        function activatePresentation(obj)
            %ACTIVATEPRESENTATION Refresh only after this workspace is visible.
            obj.setActionsMenuVisible(true);
            obj.applyResponsiveLayout();
            pendingStudio = obj.Presentation.activate();
            if pendingStudio || obj.StudioRefreshPending
                obj.StudioRefreshPending = false;
                obj.LogRefreshPending = false;
                obj.refreshStudio();
            elseif obj.LogRefreshPending
                obj.LogRefreshPending = false;
                obj.refreshLogRows();
            end
        end

        function deactivatePresentation(obj)
            %DEACTIVATEPRESENTATION Defer session-driven view work while hidden.
            obj.Presentation.deactivate();
            obj.setActionsMenuVisible(false);
        end

        function value = isPresentationActive(obj)
            %ISPRESENTATIONACTIVE Inspection hook for lifecycle integration tests.
            value = obj.Presentation.isActive();
        end

        function delete(obj)
            %DELETE Release session and figure listeners if this controller is
            % explicitly destroyed before its owning figure closes.
            for idx = 1:numel(obj.Listeners)
                listener = obj.Listeners{idx};
                if ~isempty(listener) && isvalid(listener)
                    delete(listener);
                end
            end
            obj.Listeners = {};
        end
    end

    methods (Access = private)
        function buildUI(obj, parentPanel)
            theme = flimgui.view.AppTheme;
            root = uigridlayout(parentPanel, [2, 1]);
            root.RowHeight = {theme.Spacing.ToolbarRowHeight + 4, '1x'};
            root.Padding = theme.Spacing.WorkspacePadding;
            root.RowSpacing = theme.Spacing.RowTight;
            root.ColumnSpacing = 0;
            root.Tag = 'ExploreWorkspace';

            obj.buildToolbar(root);

            obj.ContentHost = uipanel(root, 'BorderType', 'none', ...
                'BackgroundColor', theme.Color.AppBackground, 'Tag', 'ExploreContentHost');
            obj.ContentHost.Layout.Row = 2;
            obj.ContentLayout = uigridlayout(obj.ContentHost, [1, 3]);
            obj.ContentLayout.Padding = theme.Spacing.NonePadding;
            obj.ContentLayout.RowSpacing = 0;
            obj.ContentLayout.ColumnSpacing = theme.Spacing.ColTight;
            obj.ContentLayout.ColumnWidth = {theme.Spacing.SampleRailWidth, '1x', 1};

            obj.buildSamplesDrawer(obj.ContentLayout);
            obj.buildImageSurface(obj.ContentLayout);
            obj.buildDetailsDrawer(obj.ContentLayout);
            obj.applyResponsiveLayout();
            obj.installResizeListener(parentPanel);
        end

        function installResizeListener(obj, parentPanel)
            %INSTALLRESIZELISTENER Use an additive figure event listener so
            % Explore never replaces another presentation callback. MATLAB
            % suppresses SizeChanged notifications while automatic child
            % resizing is enabled, but the root grid remains layout-managed.
            figureHandle = ancestor(parentPanel, 'figure');
            if isempty(figureHandle) || ~isvalid(figureHandle)
                return;
            end
            figureHandle.AutoResizeChildren = 'off';
            resizeListener = addlistener(figureHandle, 'SizeChanged', ...
                @(~, ~) obj.applyResponsiveLayout());
            ownerListener = addlistener(parentPanel, 'ObjectBeingDestroyed', ...
                @(~, ~) delete(resizeListener));
            obj.Listeners{end + 1} = resizeListener;
            obj.Listeners{end + 1} = ownerListener;
        end

        function buildToolbar(obj, parent)
            theme = flimgui.view.AppTheme;
            obj.ToolbarLayout = uigridlayout(parent, [1, 6]);
            obj.ToolbarLayout.Layout.Row = 1;
            obj.ToolbarLayout.ColumnWidth = obj.normalToolbarWidths();
            obj.ToolbarLayout.Padding = theme.Spacing.NonePadding;
            obj.ToolbarLayout.ColumnSpacing = theme.Spacing.ColTight;
            toolbar = obj.ToolbarLayout;

            uibutton(toolbar, 'Text', 'Samples', 'Tag', 'ExploreSamplesToggle', ...
                'Tooltip', 'Show or hide the canonical sample list.', ...
                'ButtonPushedFcn', @(~, ~) obj.toggleSamplesDrawer());
            uibutton(toolbar, 'Text', 'Details', 'Tag', 'ExploreDetailsToggle', ...
                'Tooltip', 'Show canonical Cell, QC, provenance, artifact, and log details.', ...
                'ButtonPushedFcn', @(~, ~) obj.toggleDetailsDrawer());
            obj.AvailabilityLabel = uilabel(toolbar, ...
                'Text', 'Explore canonical results', 'FontWeight', 'bold', ...
                'FontSize', theme.Font.SizeHeading, 'Tag', 'ExploreAvailabilityState');
            obj.AvailabilityLabel.Layout.Column = 3;
            obj.ArtifactSelector = uidropdown(toolbar, 'Items', {'(no saved images)'}, ...
                'Enable', 'off', 'Tag', 'ExploreArtifactSelector', ...
                'Tooltip', 'Choose one saved canonical image for the main view.', ...
                'ValueChangedFcn', @(~, ~) obj.onArtifactSelected());
            obj.ArtifactSelector.Layout.Column = 4;
            obj.CompareButton = uibutton(toolbar, 'Text', 'Compare', ...
                'Enable', 'off', 'Tag', 'ExploreCompareArtifacts', ...
                'Tooltip', 'Show every available saved image for this sample side by side.', ...
                'ButtonPushedFcn', @(~, ~) obj.toggleComparison());
            obj.CompareButton.Layout.Column = 5;
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);
            obj.Status.handle().Layout.Column = 6;
            obj.Status.handle().HorizontalAlignment = 'right';
            obj.Status.handle().FontSize = theme.Font.SizeCaption;
            obj.Status.handle().Tag = 'ExploreTransientStatus';
            obj.Status.handle().Visible = 'off';
            obj.buildActionsMenu(parent);
        end

        function buildActionsMenu(obj, parent)
            %BUILDACTIONSMENU Put secondary export work in an explicit menu.
            % The visible Explore surface stays focused on selecting and
            % comparing canonical images; the menu item retains the original
            % guarded canonical-copy callback and stable test tag.
            appFigure = ancestor(parent, 'figure');
            if isempty(appFigure) || ~isvalid(appFigure)
                return;
            end
            menus = findobj(appFigure, 'Type', 'uimenu', 'Tag', 'ExploreActionsMenu');
            if isempty(menus)
                obj.ActionsMenu = uimenu(appFigure, 'Text', 'Actions', ...
                    'Tag', 'ExploreActionsMenu');
            else
                obj.ActionsMenu = menus(1);
            end
            actions = findobj(obj.ActionsMenu, 'Type', 'uimenu', ...
                'Tag', 'ExploreCopyCanonicalArtifact');
            if isempty(actions)
                obj.CopyButton = uimenu(obj.ActionsMenu, ...
                    'Text', 'Copy canonical table...', 'Enable', 'off', ...
                    'Tag', 'ExploreCopyCanonicalArtifact', ...
                    'MenuSelectedFcn', @(~, ~) obj.onCopyCanonicalArtifact());
            else
                obj.CopyButton = actions(1);
                obj.CopyButton.MenuSelectedFcn = @(~, ~) obj.onCopyCanonicalArtifact();
            end
            exports = findobj(obj.ActionsMenu, 'Type', 'uimenu', ...
                'Tag', 'ExploreExportSingleCellTable');
            if isempty(exports)
                obj.SingleCellButton = uimenu(obj.ActionsMenu, ...
                    'Text', 'Export single-cell table...', 'Enable', 'off', ...
                    'Tag', 'ExploreExportSingleCellTable', ...
                    'MenuSelectedFcn', @(~, ~) obj.onExportSingleCellTable());
            else
                obj.SingleCellButton = exports(1);
                obj.SingleCellButton.MenuSelectedFcn = @(~, ~) obj.onExportSingleCellTable();
            end
        end

        function buildSamplesDrawer(obj, parent)
            theme = flimgui.view.AppTheme;
            obj.SamplesDrawer = uipanel(parent, 'Title', 'Samples', ...
                'Tag', 'ExploreSamplesDrawer', 'Visible', 'on');
            obj.SamplesDrawer.Layout.Column = 1;
            layout = uigridlayout(obj.SamplesDrawer, [3, 1]);
            layout.RowHeight = {44, '1x', 42};
            layout.Padding = theme.Spacing.PanelPadding;
            layout.RowSpacing = theme.Spacing.RowTight;
            obj.ProjectLabel = uilabel(layout, 'Text', 'No canonical run loaded', ...
                'FontWeight', 'bold', 'WordWrap', 'on', ...
                'Tooltip', 'The loaded canonical run output folder.');
            obj.SampleList = uilistbox(layout, 'Items', {}, ...
                'Tag', 'ExploreSampleList', ...
                'Tooltip', 'Sample identifier first; recorded canonical group follows.', ...
                'ValueChangedFcn', @(~, ~) obj.onSampleSelected());
            uilabel(layout, 'Text', 'Selections are read-only canonical data.', ...
                'WordWrap', 'on', 'FontColor', theme.Color.TextSecondary, ...
                'FontSize', theme.Font.SizeCaption);
        end

        function buildImageSurface(obj, parent)
            theme = flimgui.view.AppTheme;
            obj.ImageHost = uipanel(parent, 'BorderType', 'none', ...
                'BackgroundColor', theme.Color.AppBackground, 'Tag', 'ExploreImageSurface');
            obj.ImageHost.Layout.Column = 2;
            imageLayout = uigridlayout(obj.ImageHost, [1, 1]);
            imageLayout.Padding = theme.Spacing.NonePadding;

            obj.MainImageContainer = uipanel(imageLayout, 'BorderType', 'none', ...
                'Tag', 'ExploreMainImage', 'Visible', 'on');
            obj.MainImageContainer.Layout.Row = 1;
            obj.MainImageContainer.Layout.Column = 1;
            obj.MainImage = flimgui.view.widgets.ImagePreviewPanel(obj.MainImageContainer, 'Canonical image');
            obj.MainImage.showEmpty('No canonical image', ...
                'No completed canonical result is loaded.');

            obj.ComparisonContainer = uipanel(imageLayout, 'BorderType', 'none', ...
                'Tag', 'ExploreImageComparison', 'Visible', 'off');
            obj.ComparisonContainer.Layout.Row = 1;
            obj.ComparisonContainer.Layout.Column = 1;
        end

        function buildDetailsDrawer(obj, parent)
            theme = flimgui.view.AppTheme;
            obj.DetailsDrawer = uipanel(parent, 'Title', 'Details', ...
                'Tag', 'ExploreDetailsDrawer', 'Visible', 'off');
            obj.DetailsDrawer.Layout.Column = 3;
            layout = uigridlayout(obj.DetailsDrawer, [2, 1]);
            layout.RowHeight = {30, '1x'};
            layout.Padding = theme.Spacing.PanelPadding;
            layout.RowSpacing = theme.Spacing.RowTight;
            obj.DetailsSectionSelector = uidropdown(layout, ...
                'Items', {'Cell', 'QC', 'Provenance', 'Artifacts', 'Log'}, ...
                'Value', 'Cell', 'Tag', 'ExploreDetailsSectionSelector', ...
                'Tooltip', 'Choose a canonical detail section.', ...
                'ValueChangedFcn', @(src, ~) obj.showDetailsSection(src.Value));
            obj.DetailsSectionSelector.Layout.Row = 1;
            host = uipanel(layout, 'BorderType', 'none');
            host.Layout.Row = 2;
            hostLayout = uigridlayout(host, [1, 1]);
            hostLayout.Padding = theme.Spacing.NonePadding;
            obj.buildCellSection(hostLayout);
            obj.buildQcSection(hostLayout);
            obj.buildProvenanceSection(hostLayout);
            obj.buildArtifactSection(hostLayout);
            obj.buildLogSection(hostLayout);
            obj.showDetailsSection('Cell');
        end

        function buildCellSection(obj, parent)
            theme = flimgui.view.AppTheme;
            panel = obj.detailSectionPanel(parent, 'Cell');
            layout = uigridlayout(panel, [5, 1]);
            layout.RowHeight = {30, 140, 20, '1x', 1};
            layout.Padding = theme.Spacing.NonePadding;
            layout.RowSpacing = theme.Spacing.RowTight;
            navigation = uigridlayout(layout, [1, 3]);
            navigation.Layout.Row = 1;
            navigation.ColumnWidth = {76, '1x', 62};
            navigation.Padding = theme.Spacing.NonePadding;
            obj.PreviousButton = uibutton(navigation, 'Text', [char(9664), ' Prev'], ...
                'Enable', 'off', 'Tag', 'ExplorePreviousObject', ...
                'Tooltip', 'Previous canonical object.', ...
                'ButtonPushedFcn', @(~, ~) obj.moveObject(-1));
            obj.ObjectLabel = uilabel(navigation, 'Text', '0 of 0', ...
                'HorizontalAlignment', 'center');
            obj.ObjectLabel.Layout.Column = 2;
            obj.NextButton = uibutton(navigation, 'Text', ['Next ', char(9654)], ...
                'Enable', 'off', 'Tag', 'ExploreNextObject', ...
                'Tooltip', 'Next canonical object.', ...
                'ButtonPushedFcn', @(~, ~) obj.moveObject(1));
            obj.NextButton.Layout.Column = 3;
            obj.IdentityTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'Field', 'Value'}, 'RowName', {}, ...
                'Tooltip', ['Mask paths are relative to the original run folder. ' ...
                    'Not recorded also covers older runs and missing references.'], ...
                'Tag', 'ExploreIdentityTable');
            obj.IdentityTable.Layout.Row = 2;
            % Long paths must not push right-aligned numeric labels out of view.
            obj.IdentityTable.ColumnWidth = {140, 175};
            addStyle(obj.IdentityTable, uistyle('HorizontalAlignment', 'left'), 'column', 2);
            metricLabel = uilabel(layout, 'Text', 'Exact canonical metrics and units', ...
                'FontWeight', 'bold', 'FontColor', theme.Color.TextSecondary);
            metricLabel.Layout.Row = 3;
            obj.MetricTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'Metric', 'Value', 'Unit'}, 'RowName', {}, ...
                'Tag', 'ExploreMetricTable');
            obj.MetricTable.Layout.Row = 4;
        end

        function buildQcSection(obj, parent)
            panel = obj.detailSectionPanel(parent, 'QC');
            layout = uigridlayout(panel, [1, 1]);
            layout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            obj.QcTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'Field', 'Value'}, 'RowName', {}, ...
                'Tag', 'ExploreQcTable');
        end

        function buildProvenanceSection(obj, parent)
            panel = obj.detailSectionPanel(parent, 'Provenance');
            layout = uigridlayout(panel, [1, 1]);
            layout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            obj.ProvenanceTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'Field', 'Value'}, 'RowName', {}, ...
                'Tag', 'ExploreProvenanceTable');
            % Keep long, non-scientific source fingerprints from widening the
            % value column past recorded counts and schema values.
            obj.ProvenanceTable.ColumnWidth = {118, 174};
        end

        function buildArtifactSection(obj, parent)
            panel = obj.detailSectionPanel(parent, 'Artifacts');
            layout = uigridlayout(panel, [1, 1]);
            layout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            obj.ArtifactTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'ID', 'State', 'Reason', 'File'}, 'RowName', {}, ...
                'Tag', 'ExploreArtifactTable');
        end

        function buildLogSection(obj, parent)
            panel = obj.detailSectionPanel(parent, 'Log');
            layout = uigridlayout(panel, [1, 1]);
            layout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            obj.LogTable = uitable(layout, 'Data', {}, ...
                'ColumnName', {'Time', 'Level', 'Message'}, 'RowName', {}, ...
                'Tag', 'ExploreLogTable');
        end

        function panel = detailSectionPanel(obj, parent, name)
            panel = uipanel(parent, 'BorderType', 'none', 'Visible', 'off', ...
                'Tag', ['ExploreDetails', name]);
            panel.Layout.Row = 1;
            panel.Layout.Column = 1;
            obj.DetailSections.(matlab.lang.makeValidName(name)) = panel;
        end

        function requestStudioRefresh(obj)
            if obj.Presentation.requestRefresh()
                obj.refreshStudio();
            else
                obj.StudioRefreshPending = true;
            end
        end

        function requestLogRefresh(obj)
            if obj.Presentation.isActive()
                obj.refreshLogRows();
            else
                obj.LogRefreshPending = true;
            end
        end

        function refreshStudio(obj)
            samples = obj.Adapter.samples();
            obj.SampleLabels = samples.SampleLabel;
            previous = obj.SelectedSample;
            if isempty(samples)
                obj.SampleList.Items = {};
                obj.SelectedSample = "";
                obj.SelectedObjects = table();
                obj.ObjectIndex = 0;
                obj.ProjectLabel.Text = 'No canonical run loaded';
                obj.ProjectLabel.Tooltip = 'No completed canonical output folder is loaded.';
                obj.AvailabilityLabel.Text = 'No canonical results loaded';
                obj.AvailabilityLabel.Tooltip = 'Run the authoritative CLI to load canonical results here.';
                obj.AvailableArtifacts = struct([]);
                obj.SelectedArtifactId = "";
                obj.ArtifactSelector.Items = {'(no saved images)'};
                obj.ArtifactSelector.ItemsData = {'(no saved images)'};
                obj.ArtifactSelector.Value = '(no saved images)';
                obj.ArtifactSelector.Enable = 'off';
                obj.CompareButton.Enable = 'off';
                obj.CopyButton.Enable = 'off';
                obj.showSingleImage();
                obj.MainImage.showEmpty('No canonical image', ...
                    'No completed canonical result is loaded.');
                obj.clearSelectionViews();
                obj.refreshDetailsRows();
                obj.clearTransientStatus();
                return;
            end

            items = arrayfun(@(idx) sprintf('%s  %s  %s', ...
                char(samples.SampleLabel(idx)), char(8212), char(samples.GroupID(idx))), ...
                (1:height(samples))', 'UniformOutput', false);
            obj.SampleList.Items = items;
            selectedIndex = find(samples.SampleLabel == previous, 1, 'first');
            if isempty(selectedIndex)
                selectedIndex = 1;
            end
            obj.SampleList.Value = items{selectedIndex};
            obj.SelectedSample = samples.SampleLabel(selectedIndex);
            obj.ProjectLabel.Text = obj.projectName();
            obj.ProjectLabel.Tooltip = sprintf('Canonical run output folder:\n%s', char(obj.Session.OutputRoot));
            % Establish the selected-sample heading before rendering its
            % artifact. A selected unreadable image then replaces this quiet
            % normal state with its own persistent, actionable error.
            obj.updateAvailabilityState();
            obj.onSampleSelected();
        end

        function updateAvailabilityState(obj)
            outputRoot = char(obj.Session.OutputRoot);
            obj.clearTransientStatus();
            if obj.Session.ResultsStale
                obj.AvailabilityLabel.Text = 'Canonical result is stale';
                obj.AvailabilityLabel.Tooltip = ['Displayed values are from the last completed run. ' ...
                    'The editable draft has changed; rerun before interpretation or export.'];
                obj.CopyButton.Enable = 'off';
                obj.setSingleCellExportEnabled(false);
            elseif obj.Session.RunStatus == "completed"
                obj.AvailabilityLabel.Text = sprintf('Sample: %s', char(obj.SelectedSample));
                obj.AvailabilityLabel.Tooltip = sprintf('Canonical run output folder:\n%s', outputRoot);
                obj.CopyButton.Enable = obj.onOff(obj.hasCopyableCanonicalTable());
                obj.setSingleCellExportEnabled(obj.ExportService.hasSingleCellTable());
            else
                obj.AvailabilityLabel.Text = sprintf('Canonical run state: %s', char(obj.Session.RunStatus));
                obj.AvailabilityLabel.Tooltip = sprintf('Canonical run output folder:\n%s', outputRoot);
                obj.CopyButton.Enable = 'off';
                obj.setSingleCellExportEnabled(false);
            end
        end

        function setSingleCellExportEnabled(obj, enabled)
            if isempty(obj.SingleCellButton) || ~isvalid(obj.SingleCellButton)
                return;
            end
            obj.SingleCellButton.Enable = obj.onOff(enabled);
        end

        function value = hasCopyableCanonicalTable(obj)
            value = ~isempty(obj.Session.CellNetworkTable) || ~isempty(obj.Session.MainTable);
        end

        function onSampleSelected(obj)
            if isempty(obj.SampleList.Items)
                return;
            end
            selectedIndex = find(strcmp(obj.SampleList.Items, obj.SampleList.Value), 1, 'first');
            if isempty(selectedIndex) || selectedIndex > numel(obj.SampleLabels)
                return;
            end
            newSample = obj.SampleLabels(selectedIndex);
            sampleChanged = newSample ~= obj.SelectedSample;
            obj.SelectedSample = newSample;
            % The heading must track a direct list gesture even when the
            % selected artifact subsequently fails to render.
            obj.updateAvailabilityState();
            obj.SelectedObjects = obj.Adapter.objectsForSample(newSample);
            if sampleChanged || obj.ObjectIndex < 1 || ...
                    obj.ObjectIndex > height(obj.SelectedObjects)
                obj.ObjectIndex = min(1, height(obj.SelectedObjects));
            end
            obj.refreshArtifactChoices(newSample);
            obj.renderObject();
            obj.refreshDetailsRows();
        end

        function refreshArtifactChoices(obj, sampleLabel)
            artifacts = obj.imageArtifacts(sampleLabel);
            obj.AvailableArtifacts = artifacts;
            obj.ComparisonVisible = false;
            obj.showSingleImage();
            if isempty(artifacts)
                obj.SelectedArtifactId = "";
                obj.ArtifactSelector.Items = {'(no saved images)'};
                obj.ArtifactSelector.ItemsData = {'(no saved images)'};
                obj.ArtifactSelector.Value = '(no saved images)';
                obj.ArtifactSelector.Enable = 'off';
                obj.ArtifactSelector.Tooltip = 'No saved canonical image is recorded for this sample.';
                obj.CompareButton.Enable = 'off';
                obj.MainImage.showEmpty('No saved canonical image', ...
                    'This completed run has no saved image for the selected sample.');
                return;
            end
            labels = obj.artifactLabels(artifacts);
            artifactIds = cellstr(string({artifacts.id}));
            obj.ArtifactSelector.Items = labels;
            obj.ArtifactSelector.ItemsData = artifactIds;
            obj.ArtifactSelector.Enable = 'on';
            selectedIndex = find(string({artifacts.id}) == obj.SelectedArtifactId, 1, 'first');
            if isempty(selectedIndex)
                selectedIndex = 1;
            end
            obj.ArtifactSelector.Value = artifactIds{selectedIndex};
            obj.SelectedArtifactId = string(artifacts(selectedIndex).id);
            obj.updateArtifactSelectorTooltip(artifacts(selectedIndex));
            obj.CompareButton.Enable = obj.onOff(numel(artifacts) > 1);
            obj.renderSelectedArtifact();
        end

        function onArtifactSelected(obj)
            if isempty(obj.AvailableArtifacts) || isempty(obj.ArtifactSelector.Items)
                return;
            end
            selectedIndex = find(string(obj.ArtifactSelector.ItemsData) == ...
                string(obj.ArtifactSelector.Value), 1, 'first');
            if isempty(selectedIndex) || selectedIndex > numel(obj.AvailableArtifacts)
                return;
            end
            obj.SelectedArtifactId = string(obj.AvailableArtifacts(selectedIndex).id);
            obj.updateArtifactSelectorTooltip(obj.AvailableArtifacts(selectedIndex));
            obj.ComparisonVisible = false;
            obj.showSingleImage();
            obj.renderSelectedArtifact();
        end

        function renderSelectedArtifact(obj)
            if isempty(obj.AvailableArtifacts) || strlength(obj.SelectedArtifactId) == 0
                return;
            end
            selectedIndex = find(string({obj.AvailableArtifacts.id}) == obj.SelectedArtifactId, 1, 'first');
            if isempty(selectedIndex)
                return;
            end
            artifact = obj.AvailableArtifacts(selectedIndex);
            imagePath = obj.Session.artifactPath(artifact);
            try
                if isempty(imagePath)
                    error('flimgui:artifactPathUnavailable', ...
                        'The manifest image path is unavailable or unsafe.');
                end
                imageData = imread(imagePath);
                obj.MainImage.showImage(imageData, obj.artifactLabel(artifact));
                obj.LastArtifactIssueKey = "";
                obj.clearTransientStatus();
            catch ME
                obj.MainImage.showEmpty('Artifact unavailable', ME.message);
                obj.reportArtifactIssue('Saved image unavailable', artifact, ME);
            end
        end

        function artifacts = imageArtifacts(obj, sampleLabel)
            % Completed overlays of the sample, ordered by its display record
            % so the lifetime figure is the default selection.
            artifacts = struct([]);
            if isempty(obj.Session.ArtifactIndex)
                return;
            end
            artifacts = obj.Session.orderedOverlayArtifacts(string(sampleLabel));
        end

        function toggleComparison(obj)
            if numel(obj.AvailableArtifacts) < 2
                return;
            end
            if obj.ComparisonVisible
                obj.ComparisonVisible = false;
                obj.showSingleImage();
                return;
            end
            images = {};
            labels = {};
            unreadableCount = 0;
            for idx = 1:numel(obj.AvailableArtifacts)
                artifact = obj.AvailableArtifacts(idx);
                try
                    imagePath = obj.Session.artifactPath(artifact);
                    if isempty(imagePath)
                        error('flimgui:artifactPathUnavailable', ...
                            'The manifest image path is unavailable or unsafe.');
                    end
                    images{end + 1} = imread(imagePath); %#ok<AGROW>
                    labels{end + 1} = obj.artifactLabel(artifact); %#ok<AGROW>
                catch ME
                    unreadableCount = unreadableCount + 1;
                    obj.Session.log('error', ['Comparison image unavailable ' ...
                        '(artifact ID %s; manifest path %s): %s'], ...
                        char(string(artifact.id)), char(string(artifact.file)), ME.message);
                end
            end
            if numel(images) < 2
                obj.setTransientStatus('warning', 'Fewer than two readable images', ...
                    'Comparison requires at least two readable canonical artifacts.');
                return;
            end
            if isempty(obj.ComparisonGrid)
                obj.ComparisonGrid = flimgui.view.widgets.ImageComparisonGrid(obj.ComparisonContainer);
            end
            obj.ComparisonGrid.setImages(images, labels);
            obj.MainImageContainer.Visible = 'off';
            obj.ComparisonContainer.Visible = 'on';
            obj.ComparisonVisible = true;
            obj.CompareButton.Text = 'Single image';
            if unreadableCount > 0
                obj.setTransientStatus('warning', 'Some saved images unavailable', ...
                    'Unreadable saved artifacts were omitted from the comparison; see Log for full paths and errors.');
            else
                obj.clearTransientStatus();
            end
        end

        function showSingleImage(obj)
            obj.MainImageContainer.Visible = 'on';
            obj.ComparisonContainer.Visible = 'off';
            obj.ComparisonVisible = false;
            obj.CompareButton.Text = 'Compare';
        end

        function moveObject(obj, delta)
            if isempty(obj.SelectedObjects) || height(obj.SelectedObjects) == 0
                return;
            end
            obj.ObjectIndex = max(1, min(height(obj.SelectedObjects), ...
                obj.ObjectIndex + delta));
            obj.renderObject();
        end

        function renderObject(obj)
            count = height(obj.SelectedObjects);
            if count == 0 || obj.ObjectIndex < 1
                obj.ObjectLabel.Text = '0 of 0';
                obj.PreviousButton.Enable = 'off';
                obj.NextButton.Enable = 'off';
                obj.IdentityTable.Data = obj.Adapter.identityRows( ...
                    obj.SelectedSample, table(), 0, 0);
                obj.IdentityTable.Tooltip = 'No cell selected.';
                obj.MetricTable.Data = {};
                obj.QcTable.Data = {'Canonical QC flag', 'No canonical object rows'};
                return;
            end
            obj.ObjectLabel.Text = sprintf('%d of %d', obj.ObjectIndex, count);
            obj.PreviousButton.Enable = obj.onOff(obj.ObjectIndex > 1);
            obj.NextButton.Enable = obj.onOff(obj.ObjectIndex < count);
            row = obj.SelectedObjects(obj.ObjectIndex, :);
            identityRows = obj.Adapter.identityRows( ...
                obj.SelectedSample, row, obj.ObjectIndex, count);
            obj.IdentityTable.Data = identityRows;
            maskPathRow = find(strcmp(identityRows(:, 1), 'Mask path (run-relative)'), 1);
            if ~isempty(maskPathRow)
                obj.IdentityTable.Tooltip = sprintf('Mask path relative to the original run folder:\n%s', ...
                    char(string(identityRows{maskPathRow, 2})));
            end
            obj.MetricTable.Data = obj.Adapter.metricRows(row);
            obj.QcTable.Data = obj.Adapter.qcRows(obj.SelectedSample, obj.ObjectIndex);
            obj.updateProvenanceRows(row);
        end

        function clearSelectionViews(obj)
            obj.ObjectLabel.Text = '0 of 0';
            obj.PreviousButton.Enable = 'off';
            obj.NextButton.Enable = 'off';
            obj.IdentityTable.Data = {};
            obj.IdentityTable.Tooltip = 'No cell selected.';
            obj.MetricTable.Data = {};
            obj.QcTable.Data = {};
            obj.ProvenanceTable.Data = {};
            obj.ProvenanceTable.Tooltip = '';
        end

        function refreshDetailsRows(obj)
            obj.ArtifactTable.Data = obj.Adapter.artifactRows();
            obj.refreshLogRows();
            if isempty(obj.SelectedObjects) || obj.ObjectIndex < 1
                obj.updateProvenanceRows(table());
            end
        end

        function updateProvenanceRows(obj, objectRow)
            rows = obj.Adapter.provenanceRows(obj.SelectedSample, objectRow);
            obj.ProvenanceTable.Data = rows;
            % Bounded columns cannot show long adapter details or model hashes
            % in full. Segmentation rows are text even for an empty run.
            lines = string(rows(1:6, 1)) + ": " + string(rows(1:6, 2));
            obj.ProvenanceTable.Tooltip = char(strjoin(lines, newline));
        end

        function refreshLogRows(obj)
            entries = obj.Session.LogEntries;
            logRows = cell(numel(entries), 3);
            for idx = 1:numel(entries)
                logRows(idx, :) = {char(string(entries(idx).time, 'HH:mm:ss')), ...
                    upper(entries(idx).level), entries(idx).message};
            end
            obj.LogTable.Data = logRows;
        end

        function showDetailsSection(obj, name)
            name = char(string(name));
            fields = fieldnames(obj.DetailSections);
            for idx = 1:numel(fields)
                field = fields{idx};
                obj.DetailSections.(field).Visible = obj.onOff(strcmp(field, ...
                    matlab.lang.makeValidName(name)));
            end
            if ismember(name, obj.DetailsSectionSelector.Items)
                obj.DetailsSectionSelector.Value = name;
            end
        end

        function toggleSamplesDrawer(obj)
            % Synchronize a possible figure resize before interpreting this
            % gesture. Grid-managed panel bounds can still be settling when a
            % lazy Explore panel is first shown, whereas figure width is stable.
            obj.applyResponsiveLayout();
            obj.SamplesDrawerOpen = ~obj.SamplesDrawerOpen;
            if obj.isCompactWidth() && obj.SamplesDrawerOpen
                obj.DetailsDrawerOpen = false;
            end
            obj.applyResponsiveLayout();
        end

        function toggleDetailsDrawer(obj)
            % See toggleSamplesDrawer: first absorb a width transition so this
            % click opens the requested compact drawer instead of closing stale
            % wide-layout state.
            obj.applyResponsiveLayout();
            obj.DetailsDrawerOpen = ~obj.DetailsDrawerOpen;
            if obj.isCompactWidth() && obj.DetailsDrawerOpen
                obj.SamplesDrawerOpen = false;
            end
            obj.applyResponsiveLayout();
        end

        function applyResponsiveLayout(obj)
            if obj.ApplyingLayout || isempty(obj.ContentLayout) || ...
                    ~isvalid(obj.ContentLayout)
                return;
            end
            obj.ApplyingLayout = true;
            releaseLayout = onCleanup(@() obj.releaseLayoutFlag());
            compact = obj.isCompactWidth();
            if compact && ~obj.IsCompactLayout
                % A narrow window begins uncluttered. Drawers become focused
                % overlays one at a time instead of shrinking the image below
                % a usable width.
                obj.SamplesDrawerOpen = false;
                obj.DetailsDrawerOpen = false;
            end
            obj.IsCompactLayout = compact;
            if compact && obj.SamplesDrawerOpen && obj.DetailsDrawerOpen
                obj.SamplesDrawerOpen = false;
            end

            if compact
                if obj.SamplesDrawerOpen
                    widths = {260, '1x', 1};
                elseif obj.DetailsDrawerOpen
                    widths = {1, '1x', 320};
                else
                    widths = {1, '1x', 1};
                end
            else
                if obj.SamplesDrawerOpen && obj.DetailsDrawerOpen
                    widths = {flimgui.view.AppTheme.Spacing.SampleRailWidth, '1x', ...
                        flimgui.view.AppTheme.Spacing.DetailRailWidth};
                elseif obj.SamplesDrawerOpen
                    widths = {flimgui.view.AppTheme.Spacing.SampleRailWidth, '1x', 1};
                elseif obj.DetailsDrawerOpen
                    widths = {1, '1x', flimgui.view.AppTheme.Spacing.DetailRailWidth};
                else
                    widths = {1, '1x', 1};
                end
            end
            obj.ContentLayout.ColumnWidth = widths;
            obj.SamplesDrawer.Visible = obj.onOff(obj.SamplesDrawerOpen);
            obj.DetailsDrawer.Visible = obj.onOff(obj.DetailsDrawerOpen);
            clear releaseLayout
        end

        function releaseLayoutFlag(obj)
            obj.ApplyingLayout = false;
        end

        function compact = isCompactWidth(obj)
            compact = false;
            if isempty(obj.ContentHost) || ~isvalid(obj.ContentHost)
                return;
            end
            figureHandle = ancestor(obj.ContentHost, 'figure');
            if ~isempty(figureHandle) && isvalid(figureHandle)
                % The specification's breakpoint is the application viewport,
                % not an inner panel whose grid-managed Position can temporarily
                % report its construction placeholder during lazy activation.
                width = figureHandle.Position(3);
            else
                position = getpixelposition(obj.ContentHost, true);
                width = position(3);
            end
            compact = width < flimgui.view.AppTheme.Spacing.CompactBreakpoint;
        end

        function widths = normalToolbarWidths(~)
            % A quiet normal state leaves the shell header as the single
            % success status and gives the selection controls their space.
            widths = {76, 76, '1x', 150, 94, 1};
        end

        function widths = issueToolbarWidths(~)
            % An actionable image/export issue earns a compact local message;
            % its full detail remains available through the label tooltip.
            widths = {76, 76, '1x', 150, 94, 172};
        end

        function clearTransientStatus(obj)
            if isempty(obj.Status)
                return;
            end
            statusHandle = obj.Status.handle();
            if isempty(statusHandle) || ~isvalid(statusHandle)
                return;
            end
            obj.Status.clear();
            statusHandle.Tooltip = '';
            statusHandle.Visible = 'off';
            if ~isempty(obj.ToolbarLayout) && isvalid(obj.ToolbarLayout)
                obj.ToolbarLayout.ColumnWidth = obj.normalToolbarWidths();
            end
        end

        function setTransientStatus(obj, level, message, detail)
            if isempty(obj.Status)
                return;
            end
            switch lower(char(string(level)))
                case 'error'
                    obj.Status.setError(message);
                case 'warning'
                    obj.Status.setWarning(message);
                otherwise
                    obj.Status.setIdle(message);
            end
            statusHandle = obj.Status.handle();
            if isempty(statusHandle) || ~isvalid(statusHandle)
                return;
            end
            statusHandle.Tooltip = char(string(detail));
            statusHandle.Visible = 'on';
            if ~isempty(obj.ToolbarLayout) && isvalid(obj.ToolbarLayout)
                obj.ToolbarLayout.ColumnWidth = obj.issueToolbarWidths();
            end
        end

        function setActionsMenuVisible(obj, visible)
            if isempty(obj.ActionsMenu) || ~isvalid(obj.ActionsMenu)
                return;
            end
            obj.ActionsMenu.Visible = obj.onOff(visible);
        end

        function labels = artifactLabels(obj, artifacts)
            baseLabels = arrayfun(@(artifact) obj.artifactLabel(artifact), artifacts, ...
                'UniformOutput', false);
            labels = baseLabels;
            for idx = 1:numel(baseLabels)
                occurrence = sum(strcmp(baseLabels(1:idx), baseLabels{idx}));
                if occurrence > 1
                    labels{idx} = sprintf('%s (%d)', baseLabels{idx}, occurrence);
                end
            end
        end

        function updateArtifactSelectorTooltip(obj, artifact)
            artifactId = char(string(obj.fieldOr(artifact, 'id', '(not recorded)')));
            manifestPath = char(string(obj.fieldOr(artifact, 'file', '(not recorded)')));
            obj.ArtifactSelector.Tooltip = sprintf([ ...
                'Canonical artifact ID: %s\nManifest path: %s\n\n' ...
                'Choose one saved canonical image for the main view.'], ...
                artifactId, manifestPath);
        end

        function reportArtifactIssue(obj, message, artifact, exception)
            artifactId = char(string(obj.fieldOr(artifact, 'id', '(not recorded)')));
            manifestPath = char(string(obj.fieldOr(artifact, 'file', '(not recorded)')));
            detail = sprintf('Artifact ID: %s\nManifest path: %s\n\n%s', ...
                artifactId, manifestPath, exception.message);
            obj.setTransientStatus('error', message, detail);
            issueKey = string(sprintf('%s|%s|%s|%s', char(obj.Session.OutputRoot), ...
                char(string(message)), artifactId, manifestPath));
            if obj.LastArtifactIssueKey ~= issueKey
                obj.Session.log('error', '%s (artifact ID %s; manifest path %s): %s', ...
                    message, artifactId, manifestPath, exception.message);
                obj.LastArtifactIssueKey = issueKey;
            end
        end

        function onCopyCanonicalArtifact(obj)
            if obj.Session.ResultsStale || obj.Session.RunStatus ~= "completed"
                obj.setTransientStatus('error', 'Canonical copy blocked', ...
                    'Copy is available only for the currently displayed completed, non-stale CLI run.');
                return;
            end
            if ~isempty(obj.Session.CellNetworkTable)
                artifactId = 'cellNetworkTable';
            elseif ~isempty(obj.Session.MainTable)
                artifactId = 'mainTable';
            else
                obj.setTransientStatus('error', 'No canonical result table', ...
                    'The completed run does not contain a canonical table artifact to copy.');
                return;
            end
            try
                artifact = obj.ExportService.artifactInfo(artifactId);
                [~, ~, extension] = fileparts(char(artifact.file));
                [file, path] = uiputfile({['*', extension], 'Canonical CLI artifact'}, ...
                    'Copy Canonical Artifact As', char(artifact.file));
                if isequal(file, 0)
                    return;
                end
                receipt = obj.ExportService.copyArtifact(artifactId, fullfile(path, file));
                % A successful copy is recorded in the canonical session log;
                % do not reintroduce a second persistent success status here.
                obj.clearTransientStatus();
                obj.Session.log('info', 'Canonical artifact copied: %s', receipt.artifactPath);
            catch ME
                obj.setTransientStatus('error', 'Canonical copy failed', ME.message);
                obj.Session.log('error', 'Canonical artifact copy failed: %s', ME.message);
            end
        end

        function onExportSingleCellTable(obj)
            %ONEXPORTSINGLECELLTABLE Copy SingleCellTable.csv, its data
            % dictionary and the run manifest, byte for byte, for analysis
            % in other software. The Workbench writes no table of its own.
            if obj.Session.ResultsStale || obj.Session.RunStatus ~= "completed"
                obj.setTransientStatus('error', 'Single-cell export blocked', ...
                    'Export is available only for the currently displayed completed, non-stale CLI run.');
                return;
            end
            if ~obj.ExportService.hasSingleCellTable()
                obj.setTransientStatus('error', 'No single-cell table', ...
                    ['This run did not write SingleCellTable.csv. Runs from backend ' ...
                     'versions before December 2026 do not have one; rerun to create it.']);
                return;
            end
            try
                [file, path] = uiputfile({'*.csv', 'Single-cell table (CSV)'}, ...
                    'Export Single-Cell Table As', 'SingleCellTable.csv');
                if isequal(file, 0)
                    return;
                end
                receipt = obj.ExportService.copySingleCellTable(fullfile(path, file));
                obj.clearTransientStatus();
                obj.Session.log('info', 'Single-cell table exported: %s (dictionary %s)', ...
                    receipt.artifactPath, receipt.dictionaryPath);
            catch ME
                obj.setTransientStatus('error', 'Single-cell export failed', ME.message);
                obj.Session.log('error', 'Single-cell table export failed: %s', ME.message);
            end
        end

        function openSiblingTab(~, source, titleText)
            appFigure = ancestor(source, 'figure');
            if isempty(appFigure) || ~isvalid(appFigure) || ...
                    ~isappdata(appFigure, 'FlimguiApp')
                return;
            end
            app = getappdata(appFigure, 'FlimguiApp');
            if isa(app, 'flimgui.App')
                app.navigateTo(titleText);
            end
        end

        function name = projectName(obj)
            outputRoot = char(obj.Session.OutputRoot);
            if isempty(outputRoot)
                name = 'Canonical run';
                return;
            end
            [~, name] = fileparts(outputRoot);
            if isempty(name)
                name = outputRoot;
            end
        end

        function label = artifactLabel(obj, artifact)
            [~, name] = fileparts(char(string(obj.fieldOr(artifact, 'file', ''))));
            sampleLabel = char(string(obj.fieldOr(artifact, 'sampleLabel', '')));
            prefix = [sampleLabel, '_'];
            if ~isempty(sampleLabel) && startsWith(name, prefix)
                name = name((numel(prefix) + 1):end);
            end
            label = strtrim(regexprep(name, '[_-]+', ' '));
            if isempty(label)
                label = 'Saved image';
            end
        end
    end

    methods (Static, Access = private)
        function value = fieldOr(source, fieldName, fallback)
            if isstruct(source) && isfield(source, fieldName)
                value = source.(fieldName);
            else
                value = fallback;
            end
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
