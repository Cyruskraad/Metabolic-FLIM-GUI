classdef ClusteringTab < handle
    %CLUSTERINGTAB Read-only renderer for authoritative CLI artifacts.
    %   Clustering configuration is edited on Config and executed only by
    %   the CLI. This view never fits, projects, selects k, or recomputes
    %   cluster summaries.

    properties (Access = private)
        Session
        ClusteringService
        Status
        RunButton
        ScatterPanel
        DiagnosticsAxes
        ResultsTableView
        Presentation
    end

    methods
        function obj = ClusteringTab(parentTab, clusteringService, ~, session)
            obj.Session = session;
            obj.ClusteringService = clusteringService;
            obj.Presentation = flimgui.view.PresentationActivation();
            obj.buildUI(parentTab);
            obj.Session.addPresentationListener('StateChanged', @(~, ~) obj.requestPresentationRefresh());
            obj.refresh();
        end

        function activatePresentation(obj)
            if obj.Presentation.activate()
                obj.refresh();
            end
        end

        function deactivatePresentation(obj)
            obj.Presentation.deactivate();
        end

        function value = isPresentationActive(obj)
            value = obj.Presentation.isActive();
        end
    end

    methods (Access = private)
        function requestPresentationRefresh(obj)
            if obj.Presentation.requestRefresh()
                obj.refresh();
            end
        end

        function buildUI(obj, parentTab)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [3, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, '1x', 220};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 3]);
            toolbar.ColumnWidth = {190, '1x', 260};
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.RunButton = uibutton(toolbar, ...
                'Text', 'Load CLI Clustering', ...
                'Tag', 'LoadCliClusteringButton', ...
                'FontWeight', 'bold', ...
                'Tooltip', ['Render ClusterAssignments.mat from the loaded run. ' ...
                    'Enable clustering in Config and run the full pipeline to recompute.'], ...
                'ButtonPushedFcn', @(~, ~) obj.onLoadArtifact());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);
            disclosure = uilabel(toolbar, ...
                'Text', ['Artifact-backed view: algorithms, k selection, embeddings, labels, ' ...
                    'profiles, and silhouette scores are produced by the CLI.'], ...
                'WordWrap', 'on', 'FontColor', theme.Color.TextSecondary);
            disclosure.Layout.Column = 3;

            plots = uigridlayout(outer, [1, 2]);
            plots.Layout.Row = 2;
            plots.ColumnWidth = {'1x', '1x'};
            plots.Padding = theme.Spacing.NonePadding;
            scatterContainer = uipanel(plots, 'Title', 'CLI Cluster Embedding');
            scatterLayout = uigridlayout(scatterContainer, [1, 1]);
            scatterLayout.Padding = theme.Spacing.TightPadding;
            obj.ScatterPanel = flimgui.view.widgets.ScatterPlotPanel(scatterLayout);
            diagnosticsContainer = uipanel(plots, 'Title', 'CLI Silhouette Scores');
            diagnosticsLayout = uigridlayout(diagnosticsContainer, [1, 1]);
            diagnosticsLayout.Padding = theme.Spacing.TightPadding;
            obj.DiagnosticsAxes = uiaxes(diagnosticsLayout);
            obj.DiagnosticsAxes.Toolbar.Visible = 'on';

            tableContainer = uipanel(outer, 'Title', 'CLI Per-Cluster Profiles');
            tableContainer.Layout.Row = 3;
            obj.ResultsTableView = flimgui.view.widgets.DynamicTableView(tableContainer);
        end

        function refresh(obj)
            % A StateChanged event may bind a different completed run with
            % another valid clustering artifact. Clear rendered A-state
            % before offering B-state for loading so no plot is mislabeled.
            obj.clearPlots();
            capability = obj.ClusteringService.capabilityStatus();
            if capability.available
                obj.RunButton.Enable = 'on';
                if obj.Session.ResultsStale
                    obj.Status.setWarning(['Canonical clustering belongs to the previous run; ' ...
                        'configuration has changed.']);
                else
                    obj.Status.setIdle('Canonical clustering artifact available.');
                end
            else
                obj.RunButton.Enable = 'off';
                obj.Status.setWarning(capability.reason);
                obj.clearPlots();
            end
        end

        function onLoadArtifact(obj)
            try
                artifacts = obj.ClusteringService.getCanonicalArtifacts();
                payload = artifacts.clusterAssignments;
                if ~isstruct(payload) || ~isfield(payload, 'clusterResult') || ...
                        ~isfield(payload, 'cellInfo') || ~istable(payload.cellInfo)
                    error('flimgui:invalidClusteringArtifact', ...
                        'ClusterAssignments.mat is missing clusterResult or cellInfo.');
                end
                result = payload.clusterResult;
                required = {'embedding2D', 'labels', 'clusterProfiles', ...
                    'silhouetteScores', 'k', 'method'};
                if ~all(isfield(result, required)) || ...
                        size(result.embedding2D, 2) < 2 || ...
                        size(result.embedding2D, 1) ~= numel(result.labels) || ...
                        ~istable(result.clusterProfiles)
                    error('flimgui:invalidClusteringArtifact', ...
                        'The canonical clusterResult schema is incomplete or inconsistent.');
                end
                hoverLabels = obj.labelsForRows(payload.cellInfo, numel(result.labels));
                obj.ScatterPanel.plotClusters(result.embedding2D(:, 1:2), ...
                    result.labels(:), hoverLabels, ...
                    'XLabel', 'CLI embedding 1', 'YLabel', 'CLI embedding 2');
                obj.ResultsTableView.setData(table2cell(result.clusterProfiles), ...
                    result.clusterProfiles.Properties.VariableNames);
                obj.renderSilhouette(result.silhouetteScores, result.labels);
                obj.Status.setSuccess(sprintf( ...
                    'Loaded CLI clustering (%s, k=%d, %d cell(s)).', ...
                    char(string(result.method)), result.k, numel(result.labels)));
            catch ME
                obj.clearPlots();
                obj.Status.setError(ME.message);
            end
        end

        function renderSilhouette(obj, scores, labels)
            ax = obj.DiagnosticsAxes;
            cla(ax);
            finiteRows = isfinite(scores(:)) & isfinite(labels(:));
            scores = scores(finiteRows);
            labels = labels(finiteRows);
            if isempty(scores)
                title(ax, 'No finite silhouette scores in artifact');
                return;
            end
            [~, order] = sort(labels);
            scores = scores(order);
            barh(ax, scores, 'FaceColor', flimgui.view.AppTheme.Color.Accent, ...
                'EdgeColor', 'none');
            xlabel(ax, 'CLI silhouette value');
            ylabel(ax, 'Artifact row (grouped by cluster)');
            title(ax, sprintf('CLI silhouette scores (%d rows)', numel(scores)));
            grid(ax, 'on');
        end

        function clearPlots(obj)
            obj.ScatterPanel.clear();
            cla(obj.DiagnosticsAxes);
            obj.ResultsTableView.setData({}, {});
        end
    end

    methods (Static, Access = private)
        function labels = labelsForRows(cellInfo, rowCount)
            if height(cellInfo) ~= rowCount
                error('flimgui:invalidClusteringArtifact', ...
                    'cellInfo row count does not match cluster labels.');
            end
            if ismember('CellID', cellInfo.Properties.VariableNames)
                labels = cellstr(string(cellInfo.CellID));
            elseif ismember('ImageLabel', cellInfo.Properties.VariableNames)
                labels = cellstr(string(cellInfo.ImageLabel));
            else
                labels = arrayfun(@(idx) sprintf('Artifact row %d', idx), ...
                    (1:rowCount)', 'UniformOutput', false);
            end
        end
    end
end
