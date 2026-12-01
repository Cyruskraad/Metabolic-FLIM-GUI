classdef DatasetService < flimgui.controller.PipelineService
    %DATASETSERVICE Authoritative CLI preflight adapter for dataset validation.
    %
    %   discoverAndValidate delegates discovery, scale/mode detection, and
    %   input validation to PipelineGateway.preflightFlimAnalysis. It does
    %   not mirror script-local orchestration in the GUI.

    methods
        function obj = DatasetService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function result = discoverAndValidate(obj, datasetRoot, config)
            %DISCOVERANDVALIDATE Run discovery -> scale -> mode -> validation.
            %   Returns a result struct: dataset, scaleInfo, modeInfo,
            %   report, ok(logical), message(char summary). The authoritative
            %   preflight may throw for invalid input; callers present those
            %   validation errors without duplicating pipeline orchestration.
            result = struct('dataset', [], 'scaleInfo', [], 'modeInfo', [], ...
                'report', [], 'ok', false, 'message', '');

            preflight = obj.Gateway.preflightFlimAnalysis(datasetRoot, config);
            result.dataset = preflight.dataset;
            result.scaleInfo = preflight.scaleInfo;
            result.modeInfo = preflight.modeInfo;
            result.report = preflight.inputReport;
            result.preflight = preflight;
            result.ok = preflight.inputReport.ok;
            result.message = sprintf( ...
                ['%d sample(s) validated by the CLI backend (%s branch, %.4g um/px, ' ...
                 'lifetime input: %s).'], ...
                preflight.nSamples, preflight.mode, preflight.scaleInfo.pixelSize_um, ...
                preflight.lifetimeUnitValidation.resolvedInputUnit);
        end
    end
end
