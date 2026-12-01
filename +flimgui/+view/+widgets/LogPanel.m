classdef LogPanel < handle
    %LOGPANEL Shared scrolling widget for bounded RunSession log history.
    %
    %   BatchRunService feeds RunSession from the authoritative CLI LogFcn
    %   hook. This presentation widget renders that retained history and does
    %   not intercept stdout or reproduce backend logging.

    properties (Access = private)
        Parent
        TextArea
        Session
        Listener
        Lines (1, :) cell = {}
        MaxLines (1, 1) double = 1000
        Expanded (1,1) logical = true
        PresentationActive (1,1) logical = true
    end

    methods
        function obj = LogPanel(parent, session)
            obj.Parent = parent;
            obj.Session = session;
            layout = uigridlayout(parent, [1, 1]);
            layout.Padding = flimgui.view.AppTheme.Spacing.TightPadding;
            obj.TextArea = uitextarea(layout, 'Editable', 'off', ...
                'FontName', flimgui.view.AppTheme.Font.Monospace, ...
                'FontSize', flimgui.view.AppTheme.Font.SizeMonospace, ...
                'Value', {'(log empty)'});
            obj.Listener = obj.Session.addPresentationListener('LogAppended', ...
                @(~, evt) obj.onLogAppended(evt));
        end

        function setExpanded(obj, value)
            %SETEXPANDED Render bounded history only when the user opens it.
            obj.Expanded = logical(value);
            if obj.Expanded && obj.PresentationActive
                obj.renderSessionEntries();
            end
        end

        function setPresentationActive(obj, value)
            %SETPRESENTATIONACTIVE Avoid scrolling a hidden Run workspace.
            obj.PresentationActive = logical(value);
            if obj.PresentationActive && obj.Expanded
                obj.renderSessionEntries();
            end
        end

        function clearLog(obj)
            obj.Lines = {};
            if obj.uiAlive()
                obj.TextArea.Value = {''};
            end
        end

        function release(obj)
            %RELEASE Detach the presentation listener before UI teardown.
            if ~isempty(obj.Listener) && isvalid(obj.Listener)
                delete(obj.Listener);
            end
            obj.Listener = [];
        end

        function delete(obj)
            obj.release();
        end
    end

    methods (Access = private)
        function onLogAppended(obj, ~)
            % The RunSession retains the source-of-truth bounded
            % history. Do not touch a collapsed or inactive text area.
            if obj.Expanded && obj.PresentationActive
                obj.renderSessionEntries();
            end
        end

        function renderSessionEntries(obj)
            if ~obj.uiAlive()
                return;
            end
            entries = obj.Session.LogEntries;
            if numel(entries) > obj.MaxLines
                entries = entries((end - obj.MaxLines + 1):end);
            end
            if isempty(entries)
                obj.Lines = {'(log empty)'};
            else
                obj.Lines = arrayfun(@(entry) sprintf('[%s] %s: %s', ...
                    string(entry.time, 'HH:mm:ss'), upper(entry.level), entry.message), ...
                    entries, 'UniformOutput', false);
            end
            obj.TextArea.Value = obj.Lines;
            scroll(obj.TextArea, 'bottom');
        end

        function tf = uiAlive(obj)
            tf = ~isempty(obj.Parent) && isvalid(obj.Parent) && ...
                ~isempty(obj.TextArea) && isvalid(obj.TextArea);
        end
    end
end
