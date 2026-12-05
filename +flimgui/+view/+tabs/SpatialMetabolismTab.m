classdef SpatialMetabolismTab < handle
    %SPATIALMETABOLISMTAB Exposes three already-computed, currently
    %   invisible high-res per-cell analyses: Zonal Metabolism
    %   (perinuclear-vs-peripheral gradients), Mitochondrial Network
    %   (skeleton morphology/fragmentation), and Colocalization
    %   (NADH/FAD Pearson/Manders coefficients) - all flattened into
    %   Session.CellNetworkTable by every high-res batch run already, via
    %   SpatialMetabolismAdapter's schema-agnostic column selectors. Pure
    %   visualization of existing data - no new pipeline computation, no
    %   FLIM_Pipeline changes.
    %
    %   Operates on the full CellNetworkTable (all cells across the whole
    %   batch), not a per-sample/per-pair selection - unlike Clustering's
    %   data-source menu, this tab's point is "browse/plot these already-
    %   computed columns," not hypothesis testing, so no condition
    %   pooling/faceting is needed for a first version.

    properties (Access = private)
        Session
        ModeDropdown
        XDropdown
        YDropdown
        PlotButton
        Status
        ScatterPanel
        ResultsTableView
        Presentation
    end

    methods
        function obj = SpatialMetabolismTab(parentTab, session)
            obj.Session = session;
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
            outer = uigridlayout(parentTab, [2, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 6]);
            toolbar.ColumnWidth = {200, 190, 190, 90, 36, '1x'};
            toolbar.Layout.Row = 1;
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.ModeDropdown = uidropdown(toolbar, ...
                'Items', {'Zonal Metabolism', 'Mitochondrial Network', 'Colocalization'}, ...
                'Tooltip', 'Which already-computed high-res spatial/network analysis to view.', ...
                'ValueChangedFcn', @(~, ~) obj.onModeChanged());
            obj.XDropdown = uidropdown(toolbar, 'Items', {'(none)'}, 'Tooltip', 'X-axis metric.');
            obj.YDropdown = uidropdown(toolbar, 'Items', {'(none)'}, 'Tooltip', 'Y-axis metric.');
            obj.PlotButton = uibutton(toolbar, 'Text', 'Plot', 'FontWeight', 'bold', ...
                'Tooltip', 'Plot every cell as a point using the selected X/Y metrics.', ...
                'ButtonPushedFcn', @(~, ~) obj.onPlot());
            uibutton(toolbar, 'Text', theme.Icon.Refresh, 'Tooltip', 'Refresh', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);

            content = uigridlayout(outer, [2, 1]);
            content.Layout.Row = 2;
            content.RowHeight = {'1x', 260};
            content.Padding = theme.Spacing.NonePadding;

            scatterContainer = uipanel(content, 'Title', 'Per-Cell Scatter');
            scatterInnerLayout = uigridlayout(scatterContainer, [1, 1]);
            scatterInnerLayout.Padding = theme.Spacing.TightPadding;
            obj.ScatterPanel = flimgui.view.widgets.ScatterPlotPanel(scatterInnerLayout);

            tableContainer = uipanel(content, 'Title', 'Per-Cell Values');
            tableContainer.Layout.Row = 2;
            obj.ResultsTableView = flimgui.view.widgets.DynamicTableView(tableContainer);
        end

        function mode = currentMode(obj)
            mode = '';
            if ~isempty(obj.Session.ModeInfo)
                mode = obj.Session.ModeInfo.mode;
            end
        end

        function refresh(obj)
            obj.onModeChanged();
            if obj.Session.ResultsStale && height(obj.Session.CellNetworkTable) > 0
                obj.Status.setWarning(['Displayed high-resolution metrics belong to the previous run; ' ...
                    'configuration has changed.']);
            end
        end

        function onModeChanged(obj)
            obj.ScatterPanel.clear();
            if ~strcmp(obj.currentMode(), 'highres') || height(obj.Session.CellNetworkTable) == 0
                obj.XDropdown.Items = {'(no high-res data available)'};
                obj.YDropdown.Items = {'(no high-res data available)'};
                obj.ResultsTableView.setData({}, {});
                obj.Status.setIdle('Run a high-res batch to populate this tab.');
                return;
            end
            cellNetworkTable = obj.Session.CellNetworkTable;
            columns = flimgui.model.SpatialMetabolismAdapter.availableColumnsFor(cellNetworkTable, obj.ModeDropdown.Value);
            % Per-channel intensity columns stay in the canonical table but
            % are not displayed unless the loaded run included them.
            hidden = obj.Session.hiddenChannelIntensityColumns();
            columns = setdiff(columns, hidden, 'stable');
            if isempty(columns)
                obj.XDropdown.Items = {'(no columns available for this mode)'};
                obj.YDropdown.Items = {'(no columns available for this mode)'};
                obj.ResultsTableView.setData({}, {});
                obj.Status.setIdle('No columns for this mode in the current dataset.');
                return;
            end
            obj.XDropdown.Items = columns;
            obj.YDropdown.Items = columns;
            obj.XDropdown.Value = columns{1};
            obj.YDropdown.Value = columns{min(2, numel(columns))};

            filtered = flimgui.model.SpatialMetabolismAdapter.filterTable(cellNetworkTable, obj.ModeDropdown.Value);
            filtered(:, intersect(filtered.Properties.VariableNames, hidden, 'stable')) = [];
            [data, columnNames] = flimgui.model.TableAdapter.fromPlainTable(filtered);
            obj.ResultsTableView.setData(data, columnNames);
            obj.Status.setIdle(sprintf('%d cell(s), %d metric(s) available.', height(filtered), numel(columns)));
        end

        function onPlot(obj)
            xName = obj.XDropdown.Value;
            yName = obj.YDropdown.Value;
            if startsWith(xName, '(') || startsWith(yName, '(')
                obj.Status.setError('No data available to plot for this mode.');
                return;
            end
            try
                tbl = obj.Session.CellNetworkTable;
                x = double(tbl.(xName));
                y = double(tbl.(yName));
                keep = isfinite(x) & isfinite(y);
                if nnz(keep) == 0
                    obj.Status.setError('No complete (non-NaN) rows for the selected X/Y metrics.');
                    return;
                end
                hoverLabels = flimgui.model.ClusterDataAdapter.resolveHoverLabels(tbl);
                scores = [x(keep), y(keep)];
                clusterIdx = ones(nnz(keep), 1);
                obj.ScatterPanel.plotClusters(scores, clusterIdx, hoverLabels(keep), ...
                    'XLabel', xName, 'YLabel', yName, 'SeriesLabels', {'Cells'});
                obj.Status.setSuccess(sprintf('Plotted %d cell(s).', nnz(keep)));
            catch ME
                obj.Status.setError(ME.message);
            end
        end
    end
end
