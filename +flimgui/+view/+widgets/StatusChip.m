classdef StatusChip < handle
    %STATUSCHIP One reusable status-label widget (success/warning/error/busy/idle).
    %
    %   Replaces the identical private setStatus(obj, text, color) method
    %   that used to be duplicated across DatasetTab, PreviewTab,
    %   BatchRunTab, StatsTab, and PublicationFigureTab.

    properties (Access = private)
        Label
    end

    methods
        function obj = StatusChip(parent)
            obj.Label = uilabel(parent, 'Text', '', 'FontAngle', 'italic');
        end

        function setSuccess(obj, message)
            obj.render(flimgui.view.AppTheme.Icon.Success, message, flimgui.view.AppTheme.Color.Success);
        end

        function setWarning(obj, message)
            obj.render(flimgui.view.AppTheme.Icon.Warning, message, flimgui.view.AppTheme.Color.Warning);
        end

        function setError(obj, message)
            obj.render(flimgui.view.AppTheme.Icon.Error, message, flimgui.view.AppTheme.Color.Error);
        end

        function setBusy(obj, message)
            obj.render(flimgui.view.AppTheme.Icon.Busy, message, flimgui.view.AppTheme.Color.Info);
        end

        function setIdle(obj, message)
            arguments
                obj
                message (1, :) char = ''
            end
            obj.render(flimgui.view.AppTheme.Icon.Idle, message, flimgui.view.AppTheme.Color.TextSecondary);
        end

        function clear(obj)
            obj.Label.Text = '';
        end

        function h = handle(obj)
            %HANDLE Underlying uilabel, for layout placement (Layout.Row/Column).
            h = obj.Label;
        end
    end

    methods (Access = private)
        function render(obj, icon, message, color)
            if isempty(message)
                obj.Label.Text = '';
            else
                obj.Label.Text = [icon, '  ', message];
            end
            obj.Label.FontColor = color;
        end
    end
end
