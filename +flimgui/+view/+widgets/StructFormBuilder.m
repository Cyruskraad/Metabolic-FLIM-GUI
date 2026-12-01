classdef StructFormBuilder < handle
    %STRUCTFORMBUILDER Generic recursive struct -> uicontrols form engine.
    %
    %   Given a flimgui.model.ConfigFormModel node array, builds one flat,
    %   scrollable, indented form (nested struct fields become a bold
    %   section-header row followed by their indented children - not a
    %   nested uipanel-in-uipanel tree, which is fragile to auto-size in
    %   uifigure). build() can be called again on the SAME instance to
    %   rebuild against a new node array (e.g. after FLIM_Pipeline's
    %   config shape changes) - it clears and repopulates its layout.
    %
    %   getValues() reads every control back into a struct of the same
    %   shape as the node array that was built. A leaf whose control type
    %   could not be determined (valueType 'unknown') is left unedited -
    %   its original value is round-tripped as-is, which is how this form
    %   avoids ever crashing on a pipeline config field of a type nobody
    %   anticipated.

    properties
        ValueChangedFcn = []
    end
    properties (Access = private)
        Parent
        Layout
        ControlMap containers.Map   % dotted path -> uicomponent handle (leaf controls only)
        MetaMap containers.Map      % dotted path -> node
        InitialValues containers.Map
        Browsing (1,1) logical = false
    end

    methods
        function obj = StructFormBuilder(parent)
            obj.Parent = parent;
            obj.ControlMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.MetaMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.InitialValues = containers.Map('KeyType', 'char', 'ValueType', 'any');
        end

        function build(obj, nodes)
            if ~isempty(obj.Layout) && isvalid(obj.Layout)
                delete(obj.Layout);
            end
            obj.ControlMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.MetaMap = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.InitialValues = containers.Map('KeyType', 'char', 'ValueType', 'any');

            rows = obj.flattenRows(nodes, 0);
            nRows = max(numel(rows), 1);

            obj.Layout = uigridlayout(obj.Parent, [nRows, 2]);
            obj.Layout.ColumnWidth = {240, '1x'};
            obj.Layout.RowHeight = repmat({30}, 1, nRows);
            obj.Layout.RowSpacing = 4;
            obj.Layout.Scrollable = 'on';

            for i = 1:numel(rows)
                row = rows(i);
                if strcmp(row.kind, 'section')
                    obj.addSectionRow(i, row);
                else
                    obj.addFieldRow(i, row);
                end
            end
        end

        function config = getValues(obj, baseConfig)
            %GETVALUES Reconstruct a config struct from current control values.
            %   BASECONFIG (optional) supplies fallback values for any
            %   path this form did not render a control for (e.g. an
            %   'unknown'-type leaf) - typically the config the form was
            %   built from.
            arguments
                obj
                baseConfig struct = struct()
            end
            config = baseConfig;
            paths = keys(obj.MetaMap);
            for i = 1:numel(paths)
                path = paths{i};
                node = obj.MetaMap(path);
                if isKey(obj.ControlMap, path)
                    value = obj.readControl(obj.ControlMap(path), node);
                else
                    value = node.value;
                end
                config = flimgui.model.ConfigFormModel.setValueAtPath(config, path, value);
            end
        end

        function highlighted = highlightPath(obj, matchText)
            %HIGHLIGHTPATH Best-effort highlight of the control whose path
            %   appears in MATCHTEXT (typically an exception message from
            %   validateConfiguration). Longer/more specific paths are
            %   preferred. Returns true if something was highlighted.
            obj.clearHighlights();
            paths = keys(obj.ControlMap);
            candidates = paths(cellfun(@(p) contains(matchText, p), paths));
            highlighted = ~isempty(candidates);
            if ~highlighted
                return;
            end
            [~, idx] = max(cellfun(@numel, candidates));
            ctrl = obj.ControlMap(candidates{idx});
            if isprop(ctrl, 'BackgroundColor')
                ctrl.BackgroundColor = flimgui.view.AppTheme.Color.ErrorSurface;
            end
        end

        function clearHighlights(obj)
            paths = keys(obj.ControlMap);
            for i = 1:numel(paths)
                ctrl = obj.ControlMap(paths{i});
                if isvalid(ctrl) && isprop(ctrl, 'BackgroundColor')
                    ctrl.BackgroundColor = flimgui.view.AppTheme.Color.PanelBackground;
                end
            end
        end
    end

    methods (Access = private)
        function rows = flattenRows(obj, nodes, depth)
            rows = struct('kind', {}, 'node', {}, 'depth', {});
            for i = 1:numel(nodes)
                node = nodes(i);
                if strcmp(node.valueType, 'struct') && ~isempty(node.children)
                    rows(end+1) = struct('kind', 'section', 'node', node, 'depth', depth); %#ok<AGROW>
                    rows = [rows, obj.flattenRows(node.children, depth + 1)]; %#ok<AGROW>
                else
                    rows(end+1) = struct('kind', 'field', 'node', node, 'depth', depth); %#ok<AGROW>
                end
            end
        end

        function addSectionRow(obj, rowIdx, row)
            lbl = uilabel(obj.Layout, 'Text', [obj.indent(row.depth), row.node.label], ...
                'FontWeight', 'bold');
            lbl.Layout.Row = rowIdx;
            lbl.Layout.Column = [1 2];
        end

        function addFieldRow(obj, rowIdx, row)
            node = row.node;
            nameLbl = uilabel(obj.Layout, 'Text', [obj.indent(row.depth), node.label], ...
                'Tooltip', ['config.', node.path]);
            nameLbl.Layout.Row = rowIdx;
            nameLbl.Layout.Column = 1;

            kind = '';
            if ~isempty(node.hint) && isfield(node.hint, 'kind')
                kind = node.hint.kind;
            end

            switch kind
                case 'folder'
                    ctrl = obj.buildFolderControl(rowIdx, node);
                case 'enum'
                    ctrl = obj.buildEnumControl(rowIdx, node);
                case 'cellstrList'
                    ctrl = obj.buildTextControl(rowIdx, node, strjoin(cellstr(node.value), ', '));
                case 'readonlyHandle'
                    ctrl = obj.buildFunctionHandleControl(rowIdx, node);
                otherwise
                    ctrl = obj.buildGenericControl(rowIdx, node);
            end

            obj.ControlMap(node.path) = ctrl;
            obj.MetaMap(node.path) = node;
            ctrl.Tag = ['ConfigField_' matlab.lang.makeValidName(node.path)];
            tip = ['config.' node.path];
            if ~isempty(node.hint)
                for field = {'unit', 'description'}
                    if isfield(node.hint, field{1}), tip = [tip newline node.hint.(field{1})]; end %#ok<AGROW>
                end
            end
            ctrl.Tooltip = tip;
            if isprop(ctrl, 'Value')
                obj.InitialValues(node.path) = ctrl.Value;
            end
            if isprop(ctrl, 'ValueChangedFcn')
                ctrl.ValueChangedFcn = @(~,~) obj.onChanged();
            end
        end

        function ctrl = buildGenericControl(obj, rowIdx, node)
            switch node.valueType
                case 'logical'
                    ctrl = uicheckbox(obj.Layout, 'Text', '', 'Value', logical(node.value));
                case 'numericScalar'
                    ctrl = uieditfield(obj.Layout, 'numeric', 'Value', double(node.value));
                case 'numericVector'
                    ctrl = obj.buildTextControl(rowIdx, node, mat2str(node.value));
                    return;
                case 'numericEmpty'
                    ctrl = obj.buildTextControl(rowIdx, node, '');
                    return;
                case 'cellstrList'
                    ctrl = obj.buildTextControl(rowIdx, node, strjoin(cellstr(node.value), ', '));
                    return;
                case 'char'
                    ctrl = obj.buildTextControl(rowIdx, node, char(node.value));
                    return;
                otherwise % 'unknown', 'functionHandle' with no hint
                    ctrl = uilabel(obj.Layout, 'Text', ...
                        sprintf('(%s - not editable here)', class(node.value)), ...
                        'FontAngle', 'italic', 'FontColor', [0.5 0.5 0.5]);
            end
            ctrl.Layout.Row = rowIdx;
            ctrl.Layout.Column = 2;
        end

        function ctrl = buildTextControl(obj, rowIdx, node, initialText) %#ok<INUSD>
            ctrl = uieditfield(obj.Layout, 'text', 'Value', initialText);
            ctrl.Layout.Row = rowIdx;
            ctrl.Layout.Column = 2;
        end

        function ctrl = buildEnumControl(obj, rowIdx, node)
            options = node.hint.options;
            currentValue = char(node.value);
            if ~ismember(currentValue, options)
                options{end+1} = currentValue;
            end
            ctrl = uidropdown(obj.Layout, 'Items', options, 'Value', currentValue);
            ctrl.Layout.Row = rowIdx;
            ctrl.Layout.Column = 2;
        end

        function ctrl = buildFunctionHandleControl(obj, rowIdx, node)
            if isa(node.value, 'function_handle')
                initialText = func2str(node.value);
            else
                initialText = '';
            end
            ctrl = uieditfield(obj.Layout, 'text', 'Value', initialText, ...
                'Placeholder', '(blank = built-in; else an existing on-path function name)');
            ctrl.Layout.Row = rowIdx;
            ctrl.Layout.Column = 2;
        end

        function ctrl = buildFolderControl(obj, rowIdx, node)
            cellLayout = uigridlayout(obj.Layout, [1, 2]);
            cellLayout.Layout.Row = rowIdx;
            cellLayout.Layout.Column = 2;
            cellLayout.ColumnWidth = {'1x', 80};
            cellLayout.Padding = [0 0 0 0];
            cellLayout.ColumnSpacing = 4;

            ctrl = uieditfield(cellLayout, 'text', 'Value', char(node.value));
            ctrl.Layout.Column = 1;

            browseBtn = uibutton(cellLayout, 'Text', 'Browse...');
            browseBtn.Layout.Column = 2;
            browseBtn.ButtonPushedFcn = @(~, ~) obj.onBrowseFolder(ctrl);
        end

        function onBrowseFolder(obj, editField)
            if obj.Browsing || ~isvalid(editField), return; end
            obj.Browsing = true;
            cleanup = onCleanup(@() obj.endBrowse());
            startDir = editField.Value;
            if isempty(startDir) || ~isfolder(startDir)
                startDir = pwd;
            end
            selected = uigetdir(startDir);
            if isvalid(editField) && ~isequal(selected, 0)
                editField.Value = selected;
                obj.onChanged();
            end
        end

        function endBrowse(obj)
            obj.Browsing = false;
        end

        function onChanged(obj)
            if ~isempty(obj.ValueChangedFcn), obj.ValueChangedFcn(); end
        end

        function value = readControl(obj, ctrl, node)
            kind = '';
            if ~isempty(node.hint) && isfield(node.hint, 'kind')
                kind = node.hint.kind;
            end

            if ~isvalid(ctrl)
                value = node.value;
                return;
            end

            if isa(ctrl, 'matlab.ui.control.Label')
                value = node.value; % unknown/unhandled type - round-trip unchanged
                return;
            end

            if isKey(obj.InitialValues, node.path) && isequaln(ctrl.Value, obj.InitialValues(node.path))
                value = node.value;
                return;
            end

            switch kind
                case 'cellstrList'
                    value = flimgui.view.widgets.StructFormBuilder.parseCellstrList(ctrl.Value);
                case 'readonlyHandle'
                    txt = strtrim(ctrl.Value);
                    if isempty(txt)
                        value = [];
                    elseif exist(txt, 'file') == 2 || exist(txt, 'builtin') == 5
                        value = str2func(txt);
                    else
                        error('flimgui:ConfigForm:ParseError', '%s: enter an existing function name or clear the field.', node.path);
                    end
                otherwise
                    switch node.valueType
                        case 'logical'
                            value = logical(ctrl.Value);
                        case 'numericScalar'
                            value = double(ctrl.Value);
                        case 'numericVector'
                            [parsed, valid] = obj.parseNumeric(ctrl.Value);
                            if valid
                                value = parsed;
                            else
                                error('flimgui:ConfigForm:ParseError', '%s: enter a numeric vector such as [10 10]. Your text is retained.', node.path);
                            end
                        case 'numericEmpty'
                            txt = strtrim(ctrl.Value);
                            if isempty(txt)
                                value = [];
                            else
                                [num, valid] = obj.parseNumeric(txt);
                                if ~valid
                                    error('flimgui:ConfigForm:ParseError', '%s: enter numeric values or clear the field. Your text is retained.', node.path);
                                else
                                    value = num;
                                end
                            end
                        case 'cellstrList'
                            value = flimgui.view.widgets.StructFormBuilder.parseCellstrList(ctrl.Value);
                        case 'char'
                            value = char(ctrl.Value);
                        otherwise
                            value = node.value;
                    end
            end
        end

        function txt = indent(~, depth)
            txt = repmat('    ', 1, depth);
        end
    end

    methods (Static, Access = private)
        function [value, valid] = parseNumeric(txt)
            % Parse literals only; never evaluate user text as MATLAB code.
            txt = strtrim(txt);
            if startsWith(txt, '[') && endsWith(txt, ']'), txt = strtrim(txt(2:end-1)); end
            if isempty(txt), value = []; valid = true; return; end
            tokens = regexp(txt, '[,\s]+', 'split');
            pattern = '^[+-]?(?:(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|Inf|NaN)$';
            valid = all(cellfun(@(x) ~isempty(regexpi(x, pattern, 'once')), tokens));
            value = str2double(tokens);
        end
        function c = parseCellstrList(txt)
            parts = strsplit(txt, ',');
            c = strtrim(parts);
            c = c(~cellfun(@isempty, c));
        end
    end
end
