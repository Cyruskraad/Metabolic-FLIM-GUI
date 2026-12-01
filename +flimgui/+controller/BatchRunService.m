classdef BatchRunService < flimgui.controller.PipelineService
    %BATCHRUNSERVICE Thin UI adapter for the authoritative CLI runner.
    %   This service contains no discovery, segmentation, metric, grouping,
    %   statistics, QC, phasor, clustering, classification, figure, export,
    %   or manifest logic. It only maps GUI progress/cancellation/logging to
    %   the versioned public backend facade.

    methods
        function obj = BatchRunService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function results = loadPreviousRun(obj, outputRoot)
            [results, manifest] = obj.Gateway.loadFlimRun(outputRoot);
            results.manifest = manifest;
        end

        function results = run(obj, datasetRoot, config, progressFcn)
            arguments
                obj
                datasetRoot (1,:) char
                config (1,1) struct
                progressFcn = []
            end

            obj.Session.resetCancel();
            hooks = struct( ...
                'ProgressFcn', @(event) obj.onProgress(event, progressFcn), ...
                'LogFcn', @(event) obj.onLog(event), ...
                'CancelFcn', @(~) obj.Session.CancelRequested);
            executionResult = obj.Gateway.runFlimAnalysis(datasetRoot, config, 'Hooks', hooks);
            if strcmp(executionResult.status, 'completed')
                [results, manifest] = obj.Gateway.loadFlimRun(executionResult.outputRoot);
                results.manifest = manifest;
                % Preserve non-artifact preflight context for the active
                % session; every scientific table still comes from disk.
                contextFields = {'preflight', 'dataset', 'scaleInfo'};
                for idx = 1:numel(contextFields)
                    name = contextFields{idx};
                    if isfield(executionResult, name)
                        results.(name) = executionResult.(name);
                    end
                end
            else
                results = executionResult;
            end
        end
    end

    methods
        % Public hook forwarders are intentional. The CLI invokes these
        % closures while its own scoped path is active; MATLAB can lose
        % access to private class methods after a direct script run has
        % reordered the path in the same process. They are presentation
        % adapters only and expose no scientific operation.
        function onProgress(~, event, progressFcn)
            if isempty(progressFcn)
                return;
            end
            info = event;
            info.stage = event.phase;
            info.index = event.current;
            if isfield(event, 'details') && isfield(event.details, 'sampleLabel')
                info.label = event.details.sampleLabel;
            end
            progressFcn(info);
        end

        function onLog(obj, event)
            level = event.level;
            if isempty(level)
                level = 'info';
            end
            if ~isempty(event.identifier)
                obj.log(level, '[%s] %s', event.identifier, event.message);
            else
                obj.log(level, '%s', event.message);
            end
        end
    end
end
