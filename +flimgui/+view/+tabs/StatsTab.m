classdef StatsTab < handle
    %STATSTAB Read-only browser for canonical CLI statistics.
    %   Re-running inference or adding GUI-only mixed-effects calculations
    %   is prohibited by the authoritative backend boundary.

    properties (Access = private)
        Session
        StatsService
        VariableDropdown
        PairDropdown
        Status
        ClusteredTable
        SummaryTable
        DetailTable
        Presentation
    end

    methods
        function obj = StatsTab(parentTab, statsService, ~, robustStatsService, session)
            obj.Session = session;
            obj.StatsService = statsService;
            obj.Presentation = flimgui.view.PresentationActivation();
            obj.buildUI(parentTab, robustStatsService.capabilityStatus());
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

        function buildUI(obj, parentTab, robustCapability)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [5, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, 50, '1.6x', '1.4x', '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 6]);
            toolbar.ColumnWidth = {200, 200, 150, 190, 36, '1x'};
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.VariableDropdown = uidropdown(toolbar, 'Items', {'(none)'}, ...
                'Tooltip', 'Canonical statistical variable to inspect.', ...
                'ValueChangedFcn', @(~, ~) obj.onSelectionChanged());
            obj.PairDropdown = uidropdown(toolbar, 'Items', {'(none)'}, ...
                'Tooltip', 'Canonical condition pair to inspect.', ...
                'ValueChangedFcn', @(~, ~) obj.onSelectionChanged());
            uibutton(toolbar, 'Text', 'Re-run Statistics', ...
                'Enable', 'off', ...
                'Tooltip', ['Statistics are owned by the CLI backend. Change config.stats and ' ...
                    'start a new full run to preserve provenance.']);
            uibutton(toolbar, 'Text', 'Compute Robust Comparison', ...
                'Enable', 'off', 'Tooltip', robustCapability.reason);
            uibutton(toolbar, 'Text', theme.Icon.Refresh, ...
                'Tooltip', 'Refresh loaded canonical artifacts', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);

            note = uilabel(outer, ...
                'Text', ['Field- and dish-aware contrasts treat the field of view (and, when ' ...
                    'stats.acquisitionAware.dishPattern is set, the dish) as the unit. The legacy ' ...
                    'panel below treats each cell as an observation and is kept for compatibility; ' ...
                    'cell rows are not independent replicates.'], ...
                'WordWrap', 'on', 'FontColor', theme.Color.Warning, ...
                'VerticalAlignment', 'top');
            note.Layout.Row = 2;

            clusteredContainer = uipanel(outer, ...
                'Title', 'Field- and dish-aware contrasts (AcquisitionAwareStatistics.csv)');
            clusteredLayout = uigridlayout(clusteredContainer, [1, 1]);
            clusteredLayout.Padding = theme.Spacing.PanelPadding;
            obj.ClusteredTable = uitable(clusteredLayout, 'Data', {}, 'ColumnName', {});

            summaryContainer = uipanel(outer, ...
                'Title', 'Legacy panel, cells as observations (Statistical_Results.xlsx)');
            summaryLayout = uigridlayout(summaryContainer, [1, 1]);
            summaryLayout.Padding = theme.Spacing.PanelPadding;
            obj.SummaryTable = uitable(summaryLayout, 'Data', {}, 'ColumnName', {});

            detailContainer = uipanel(outer, 'Title', 'Canonical result detail');
            detailLayout = uigridlayout(detailContainer, [1, 1]);
            detailLayout.Padding = theme.Spacing.PanelPadding;
            obj.DetailTable = uitable(detailLayout, 'Data', {}, ...
                'ColumnName', {'Field', 'Value'});
        end

        function refresh(obj)
            variables = obj.StatsService.availableVariables(obj.Session.StatsResults);
            pairs = obj.StatsService.availablePairs(obj.Session.StatsResults);
            if isempty(variables)
                variables = {'(no statistics loaded)'};
            end
            if isempty(pairs)
                pairs = {'(no pairs loaded)'};
            end
            obj.VariableDropdown.Items = variables;
            obj.PairDropdown.Items = pairs;
            obj.refreshClustered();
            obj.refreshSummary();
            obj.onSelectionChanged();
            if obj.Session.ResultsStale
                obj.Status.setWarning(['Statistics are canonical but stale: configuration has changed ' ...
                    'since the loaded run. Re-run before interpretation.']);
            elseif startsWith(variables{1}, '(')
                obj.Status.setWarning('No canonical statistical results are loaded.');
            else
                obj.Status.setIdle('Canonical CLI statistics loaded.');
            end
        end

        function refreshClustered(obj)
            try
                clustered = obj.StatsService.acquisitionAwareTable();
            catch ME
                obj.ClusteredTable.Data = {};
                obj.ClusteredTable.ColumnName = {};
                obj.Status.setError(sprintf('Could not read field- and dish-aware contrasts: %s', ME.message));
                return;
            end
            if isempty(clustered) || height(clustered) == 0
                obj.ClusteredTable.Data = {['Not written by this run ' ...
                    '(stats.acquisitionAware.enabled, at least two fields per arm).']};
                obj.ClusteredTable.ColumnName = {'Field- and dish-aware contrasts'};
            else
                [data, names] = flimgui.model.TableAdapter.fromPlainTable(clustered);
                obj.ClusteredTable.Data = data;
                obj.ClusteredTable.ColumnName = names;
            end
        end

        function refreshSummary(obj)
            try
                summary = obj.StatsService.computeSummaryTable(obj.Session.StatsResults);
            catch ME
                obj.SummaryTable.Data = {};
                obj.SummaryTable.ColumnName = {};
                obj.Status.setError(sprintf('Could not read canonical summary: %s', ME.message));
                return;
            end
            if isempty(summary)
                obj.SummaryTable.Data = {};
                obj.SummaryTable.ColumnName = {};
            else
                [data, names] = flimgui.model.TableAdapter.fromPlainTable(summary);
                obj.SummaryTable.Data = data;
                obj.SummaryTable.ColumnName = names;
            end
        end

        function onSelectionChanged(obj)
            variable = obj.VariableDropdown.Value;
            pair = obj.PairDropdown.Value;
            if startsWith(variable, '(') || startsWith(pair, '(')
                obj.DetailTable.Data = {};
                return;
            end
            detail = obj.StatsService.pairDetail( ...
                obj.Session.StatsResults, variable, pair);
            obj.DetailTable.Data = obj.flattenDetail(detail);
        end
    end

    methods (Static, Access = private)
        function rows = flattenDetail(detail)
            rows = cell(0, 2);
            if isempty(detail)
                return;
            end
            fields = fieldnames(detail);
            for idx = 1:numel(fields)
                name = fields{idx};
                value = detail.(name);
                if isstruct(value) && isscalar(value)
                    nested = fieldnames(value);
                    for j = 1:numel(nested)
                        rows(end + 1, :) = {sprintf('%s.%s', name, nested{j}), ...
                            flimgui.model.TableAdapter.formatValue(value.(nested{j}))}; %#ok<AGROW>
                    end
                else
                    rows(end + 1, :) = {name, ...
                        flimgui.model.TableAdapter.formatValue(value)}; %#ok<AGROW>
                end
            end
        end
    end
end
