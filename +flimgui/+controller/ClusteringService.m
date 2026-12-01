classdef ClusteringService < flimgui.controller.PipelineService
    %CLUSTERINGSERVICE Read-only access to canonical CLI clustering artifacts.

    methods
        function obj = ClusteringService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function status = capabilityStatus(obj)
            available = isfield(obj.Session.LoadedRun, 'clusterAssignments');
            reason = '';
            if ~available
                reason = ['No completed ClusterAssignments.mat artifact is loaded. Enable ' ...
                    'config.clustering.enabled and start a new full CLI-backed run.'];
            end
            status = struct('available', available, 'reason', reason);
        end

        function artifacts = getCanonicalArtifacts(obj)
            status = obj.capabilityStatus();
            if ~status.available
                error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
            end
            artifacts = struct('clusterAssignments', obj.Session.LoadedRun.clusterAssignments);
            if isfield(obj.Session.LoadedRun, 'metricModules')
                artifacts.metricModules = obj.Session.LoadedRun.metricModules;
            end
            if isfield(obj.Session.LoadedRun, 'classificationReport')
                artifacts.classificationReport = obj.Session.LoadedRun.classificationReport;
            end
        end
    end
end
