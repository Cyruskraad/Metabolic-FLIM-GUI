classdef RobustStatsService < flimgui.controller.PipelineService
    %ROBUSTSTATSSERVICE Compatibility shell for a disabled GUI-only feature.
    %   Mixed-effects and alternate inferential calculations are scientific
    %   backend responsibilities. They remain unavailable until exposed by a
    %   versioned CLI capability and canonical artifact.

    methods
        function obj = RobustStatsService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function status = capabilityStatus(~)
            status = struct( ...
                'available', false, ...
                'reason', ['Mixed-effects inference is not provided by the selected CLI backend. ' ...
                    'GUI-only inference is disabled to prevent scientific drift.']);
        end

        function varargout = compareToNaive(obj, varargin)
            varargout = cell(1, nargout); %#ok<NASGU>
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end

        function varargout = runSampleLevelTest(obj, varargin)
            varargout = cell(1, nargout); %#ok<NASGU>
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end

        function varargout = runMixedEffectsTest(obj, varargin)
            varargout = cell(1, nargout); %#ok<NASGU>
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end
    end
end
