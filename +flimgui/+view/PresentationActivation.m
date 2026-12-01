classdef PresentationActivation < handle
    %PRESENTATIONACTIVATION Defers GUI refresh work while a view is hidden.
    %   This is presentation state only. It does not cache, transform, or
    %   modify authoritative session data; it records that a view should read
    %   the current session again when it becomes visible.

    properties (Access = private)
        Active (1,1) logical = true
        RefreshPending (1,1) logical = false
    end

    methods
        function runNow = requestRefresh(obj)
            %REQUESTREFRESH Return whether the caller should refresh now.
            runNow = obj.Active;
            if ~runNow
                obj.RefreshPending = true;
            end
        end

        function pending = activate(obj)
            %ACTIVATE Mark the view visible and consume its deferred refresh.
            obj.Active = true;
            pending = obj.RefreshPending;
            obj.RefreshPending = false;
        end

        function deactivate(obj)
            %DEACTIVATE Stop expensive presentation refreshes while hidden.
            obj.Active = false;
        end

        function value = isActive(obj)
            %ISACTIVE Read-only state used by a controller's light listeners.
            value = obj.Active;
        end
    end
end
