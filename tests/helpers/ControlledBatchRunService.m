classdef ControlledBatchRunService < handle
    %CONTROLLEDBATCHRUNSERVICE Deterministic GUI-only BatchRunTab double.
    %   It simulates synchronous callback interleavings without changing the
    %   authoritative CLI service or claiming backend coverage.

    properties
        Session
        DuringRunFcn = []
        RunCount (1,1) double = 0
        LoadCount (1,1) double = 0
        ObservedCancelRequested (1,1) logical = false
        EmitPostCallbackProgress (1,1) logical = false
        AfterPostCallbackProgressFcn = []
        Outcome (1,:) char = 'completed'
        FailureIdentifier (1,:) char = ''
        FailureMessage (1,:) char = 'Synthetic run failure.'
    end

    methods
        function obj = ControlledBatchRunService(session)
            obj.Session = session;
        end

        function results = run(obj, datasetRoot, config, progressFcn)
            obj.RunCount = obj.RunCount + 1;
            if ~isempty(progressFcn)
                progressFcn(struct('stage', 'sample', 'index', 1, 'total', 2, ...
                    'label', 'Synthetic sample 1'));
            end
            if ~isempty(obj.DuringRunFcn)
                obj.DuringRunFcn();
            end
            if obj.EmitPostCallbackProgress && ~isempty(progressFcn)
                progressFcn(struct('stage', 'sample', 'index', 2, 'total', 2, ...
                    'label', 'Synthetic sample 2'));
            end
            if ~isempty(obj.AfterPostCallbackProgressFcn)
                obj.AfterPostCallbackProgressFcn();
            end
            obj.ObservedCancelRequested = obj.Session.CancelRequested;
            if ~isempty(obj.FailureIdentifier)
                error(obj.FailureIdentifier, '%s', obj.FailureMessage);
            end
            cancelled = strcmp(obj.Outcome, 'cancelled') || obj.ObservedCancelRequested;
            if cancelled
                status = 'cancelled';
            else
                status = obj.Outcome;
            end
            results = struct('status', status, 'cancelled', cancelled, ...
                'config', config, 'outputRoot', fullfile(datasetRoot, 'synthetic-output'), ...
                'manifest', struct('status', status, 'artifacts', struct([])), ...
                'mainTable', table());
        end

        function results = loadPreviousRun(obj, outputRoot)
            obj.LoadCount = obj.LoadCount + 1;
            results = struct('status', 'completed', 'cancelled', false, ...
                'config', struct(), 'outputRoot', outputRoot, ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table());
        end
    end
end
