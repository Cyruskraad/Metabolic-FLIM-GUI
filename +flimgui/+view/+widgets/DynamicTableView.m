classdef DynamicTableView < handle
    %DYNAMICTABLEVIEW Generic uitable renderer: column show/hide, row-click hook.
    %
    %   Column names are supplied fresh on every setData() call and the
    %   show/hide list is rebuilt from them - this is what lets a Results/
    %   Stats view keep working as FLIM_Pipeline's metric set (24 fields
    %   Large_FOV, ~54 high-res, and growing) changes shape over time,
    %   without this widget ever hardcoding a column name.

    properties (Access = private)
        ColumnListbox
        Table
        AllColumnNames = {}
        AllData = {}
        RowClickCallback = []
    end

    methods
        function obj = DynamicTableView(parent)
            obj.buildUI(parent);
        end

        function setData(obj, data, columnNames)
            obj.AllData = data;
            obj.AllColumnNames = columnNames;
            obj.ColumnListbox.Items = columnNames;
            obj.ColumnListbox.Value = columnNames;
            obj.refreshTable();
        end

        function setRowClickedCallback(obj, fcn)
            obj.RowClickCallback = fcn;
        end

        function [data, columnNames] = getVisibleData(obj)
            %GETVISIBLEDATA The currently-displayed (column-filtered) grid
            %   - "what you see is what you get" for export.
            data = obj.Table.Data;
            columnNames = obj.Table.ColumnName;
        end

        function highlightRow(obj, rowIdx)
            %HIGHLIGHTROW Programmatically select ROWIDX (1-based), e.g. in
            %   response to a click on a linked image panel. Does not
            %   re-fire setRowClickedCallback's callback (confirmed:
            %   programmatic uitable.Selection assignment does not trigger
            %   CellSelectionCallback), so no feedback-loop guard is needed.
            if isempty(obj.Table.Data) || rowIdx < 1 || rowIdx > size(obj.Table.Data, 1)
                return;
            end
            % SelectionType must be set BEFORE Selection - Selection's
            % expected shape depends on the CURRENT SelectionType at
            % assignment time ('row' wants a plain row-index vector, not
            % the [row col] pairs 'cell' mode wants); setting them in the
            % other order silently resets Selection to [] (confirmed live).
            obj.Table.SelectionType = 'row';
            obj.Table.Selection = rowIdx;
        end

        function clearHighlight(obj)
            obj.Table.Selection = [];
        end
    end

    methods (Access = private)
        function buildUI(obj, parent)
            theme = flimgui.view.AppTheme;
            layout = uigridlayout(parent, [1, 2]);
            layout.ColumnWidth = {150, '1x'};
            layout.Padding = theme.Spacing.NonePadding;

            sidePanel = uipanel(layout, 'Title', 'Columns');
            sideLayout = uigridlayout(sidePanel, [1, 1]);
            sideLayout.Padding = theme.Spacing.TightPadding;
            obj.ColumnListbox = uilistbox(sideLayout, 'Multiselect', 'on', ...
                'Items', {}, 'Tooltip', 'Show/hide columns.', ...
                'ValueChangedFcn', @(~, ~) obj.refreshTable());

            obj.Table = uitable(layout, 'Data', {}, 'ColumnName', {}, ...
                'Tooltip', 'Click a row to see its per-cell detail and saved overlay images below.', ...
                'CellSelectionCallback', @(~, evt) obj.onCellSelection(evt));
        end

        function refreshTable(obj)
            if isempty(obj.AllColumnNames)
                obj.Table.Data = {};
                obj.Table.ColumnName = {};
                return;
            end
            visibleCols = obj.ColumnListbox.Value;
            mask = ismember(obj.AllColumnNames, visibleCols);
            keep = find(mask);
            obj.Table.ColumnName = obj.AllColumnNames(keep);
            if isempty(obj.AllData)
                obj.Table.Data = {};
            else
                obj.Table.Data = obj.AllData(:, keep);
            end
        end

        function onCellSelection(obj, evt)
            if isempty(obj.RowClickCallback) || isempty(evt.Indices)
                return;
            end
            rowIdx = evt.Indices(1, 1);
            obj.RowClickCallback(rowIdx);
        end
    end
end
