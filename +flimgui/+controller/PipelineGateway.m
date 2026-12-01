classdef PipelineGateway < handle
    %PIPELINEGATEWAY The only class that names/calls FLIM_Pipeline functions.
    %
    %   Every other GUI class reaches FLIM_Pipeline exclusively through an
    %   instance of this class. That means if the separate, active
    %   development session on FLIM_Pipeline renames a function, changes a
    %   signature, or reshapes a struct, THIS is the one file to update -
    %   nothing else in FLIM_GUI should call a pipeline function by name
    %   directly.
    %
    %   At construction, every pipeline entry point this gateway knows how
    %   to call is existence-checked once (see ApiStatus/missingFunctions)
    %   so a compatibility break can be surfaced proactively (e.g. from a
    %   Dependencies tab) rather than discovered mid-run. Every call is
    %   wrapped in try/catch and rethrown with an actionable message.

    properties (SetAccess = private)
        PipelineRoot (1,1) string
        ApiStatus struct
        Capabilities struct
    end

    properties (Access = private)
        Busy (1,1) logical = false
        RequiredFunctions (1,:) cell = { ...
            'getFlimPipelineCapabilities', 'preflightFlimAnalysis', ...
            'runFlimAnalysis', 'loadFlimRun', 'getDefaultConfig', ...
            'validateConfiguration', 'loadChannelImages', ...
            'generatePublicationFigure'}
    end

    methods
        function obj = PipelineGateway(pipelineRoot)
            if ~flimgui.controller.PipelineGateway.isCompatibleRoot(pipelineRoot)
                error('flimgui:invalidPipelineRoot', ...
                    'The selected folder does not expose a compatible FLIM backend: %s', ...
                    char(pipelineRoot));
            end
            obj.PipelineRoot = string(pipelineRoot);
            obj.ApiStatus = obj.scanApiSurface();
            obj.Capabilities = obj.invoke('getFlimPipelineCapabilities', 1);
            if obj.Capabilities.apiMajor ~= 1
                error('flimgui:incompatiblePipelineApi', ...
                    'FLIM backend API major %g is incompatible; this GUI requires major 1.', ...
                    obj.Capabilities.apiMajor);
            end
        end

        function status = scanApiSurface(obj)
            %SCANAPISURFACE Re-check every required function's presence on path.
            %   Callable at any time (e.g. from a "Check Pipeline
            %   Compatibility" button) to re-scan after the pipeline
            %   changes underneath a running app.
            incomingPath = path;
            cleanup = onCleanup(@() path(incomingPath));
            obj.addScopedBackendPaths();
            status = struct();
            for i = 1:numel(obj.RequiredFunctions)
                name = obj.RequiredFunctions{i};
                resolved = which(name);
                status.(name) = obj.isOwnedPath(resolved);
            end
        end

        function refreshApiStatus(obj)
            obj.ApiStatus = obj.scanApiSurface();
        end

        function missing = missingFunctions(obj)
            names = fieldnames(obj.ApiStatus);
            mask = ~structfun(@(v) v, obj.ApiStatus);
            missing = names(mask);
        end

        function varargout = invoke(obj, fcnName, nargoutRequested, varargin)
            %INVOKE Call the selected backend with exact path restoration.
            if ~isfield(obj.ApiStatus, fcnName) || ~obj.ApiStatus.(fcnName)
                error('flimgui:pipelineFunctionMissing', ...
                    ['Pipeline function "%s" was not found on the MATLAB path ' ...
                     '(expected under %s/functions). FLIM_Pipeline may have been ' ...
                     'renamed, moved, or is still being edited by another session - ' ...
                     'check the Dependencies tab or re-run refreshApiStatus().'], ...
                    fcnName, obj.PipelineRoot);
            end
            if obj.Busy
                error('flimgui:pipelineBusy', ...
                    'A FLIM backend call is already active; duplicate runs are not allowed.');
            end
            obj.Busy = true;
            busyCleanup = onCleanup(@() obj.releaseBusy());
            incomingPath = path;
            pathCleanup = onCleanup(@() path(incomingPath));
            obj.addScopedBackendPaths();
            resolved = which(fcnName);
            if ~obj.isOwnedPath(resolved)
                error('flimgui:pipelineFunctionShadowed', ...
                    ['Backend function "%s" resolved outside the selected pipeline root. ' ...
                     'Resolved path: %s'], fcnName, resolved);
            end
            [varargout{1:nargoutRequested}] = feval(fcnName, varargin{:});
        end

        % --- Thin, explicit wrappers (one per pipeline entry point) --------------

        function config = getDefaultConfig(obj)
            config = obj.invoke('getDefaultConfig', 1);
        end

        function capabilities = getCapabilities(obj)
            capabilities = obj.invoke('getFlimPipelineCapabilities', 1);
        end

        function preflight = preflightFlimAnalysis(obj, datasetRoot, config)
            preflight = obj.invoke('preflightFlimAnalysis', 1, datasetRoot, config);
        end

        function results = runFlimAnalysis(obj, datasetRoot, config, varargin)
            results = obj.invoke('runFlimAnalysis', 1, datasetRoot, config, varargin{:});
        end

        function [results, manifest] = loadFlimRun(obj, outputRoot, varargin)
            [results, manifest] = obj.invoke('loadFlimRun', 2, outputRoot, varargin{:});
        end

        function validateConfiguration(obj, config)
            obj.invoke('validateConfiguration', 0, config);
        end

        function channelData = loadChannelImages(obj, labelDir, mode)
            channelData = obj.invoke('loadChannelImages', 1, labelDir, mode);
        end

        function figHandle = generatePublicationFigure(obj, controlData, treatmentData, stats, varName, varargin)
            figHandle = obj.invoke('generatePublicationFigure', 1, controlData, treatmentData, stats, varName, varargin{:});
        end

    end

    methods (Static)
        function tf = isCompatibleRoot(folder)
            %ISCOMPATIBLEROOT Bootstrap and negotiate the exact CLI facade.
            %   PipelineGateway is the sole GUI class allowed to name CLI
            %   functions, including during locator/startup negotiation.
            folder = char(folder);
            tf = ~isempty(folder) && isfolder(folder) && ...
                isfile(fullfile(folder, 'run_flim_analysis.m')) && ...
                isfile(fullfile(folder, 'getFlimPipelineCapabilities.m')) && ...
                isfile(fullfile(folder, 'preflightFlimAnalysis.m')) && ...
                isfile(fullfile(folder, 'runFlimAnalysis.m')) && ...
                isfile(fullfile(folder, 'loadFlimRun.m')) && ...
                isfile(fullfile(folder, 'functions', 'io', 'getDefaultConfig.m'));
            if ~tf
                return;
            end
            incomingPath = path;
            cleanup = onCleanup(@() path(incomingPath)); %#ok<NASGU>
            addpath(folder, '-begin');
            addpath(genpath(fullfile(folder, 'functions')), '-begin');
            try
                resolved = which('getFlimPipelineCapabilities');
                capabilities = getFlimPipelineCapabilities();
                canonicalFolder = char(java.io.File(folder).getCanonicalPath());
                canonicalResolved = char(java.io.File(resolved).getCanonicalPath());
                canonicalCapabilityRoot = char(java.io.File( ...
                    char(capabilities.pipelineRoot)).getCanonicalPath());
                tf = startsWith(canonicalResolved, [canonicalFolder, filesep]) && ...
                    capabilities.apiMajor == 1 && ...
                    strcmp(canonicalCapabilityRoot, canonicalFolder);
            catch
                tf = false;
            end
        end
    end

    methods (Access = private)
        function addScopedBackendPaths(obj)
            root = char(obj.PipelineRoot);
            addpath(root, '-begin');
            addpath(genpath(fullfile(root, 'functions')), '-begin');
        end

        function tf = isOwnedPath(obj, resolved)
            if isempty(resolved)
                tf = false;
                return;
            end
            root = char(java.io.File(char(obj.PipelineRoot)).getCanonicalPath());
            resolved = char(java.io.File(char(resolved)).getCanonicalPath());
            tf = startsWith(resolved, [root, filesep]);
        end

        function releaseBusy(obj)
            obj.Busy = false;
        end
    end
end
