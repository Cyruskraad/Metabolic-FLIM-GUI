classdef (Abstract) PipelineService < handle
    %PIPELINESERVICE Abstract base for FLIM_GUI services.
    %
    %   Holds shared references to the PipelineGateway and RunSession, and
    %   centralizes how a service logs to the shared session (see
    %   RunSession.log) so every service's messages flow through one
    %   consistent path into the GUI's log panel. Every concrete service
    %   (ConfigService, DatasetService, ...) owns exactly one workflow -
    %   this keeps files small and single-responsibility.

    properties (SetAccess = protected)
        Gateway flimgui.controller.PipelineGateway
        Session flimgui.model.RunSession
    end

    methods
        function obj = PipelineService(gateway, session)
            obj.Gateway = gateway;
            obj.Session = session;
        end
    end

    methods (Access = protected)
        function log(obj, level, varargin)
            obj.Session.log(level, varargin{:});
        end

        function labelDir = findLabelDir(obj, label)
            %FINDLABELDIR Resolve one sample label to its dataset.labelDirs entry.
            %   Shared by every service that operates on a single named
            %   sample (SegmentationPreviewService, ManualSegmentationService, ...).
            dataset = obj.Session.Dataset;
            if isempty(dataset)
                error('flimgui:noDatasetLoaded', ...
                    'Discover/validate a dataset on the Dataset tab first.');
            end
            idx = find(strcmp(dataset.labels, label), 1);
            if isempty(idx)
                error('flimgui:unknownLabel', ...
                    'Sample label "%s" not found in the current dataset.', label);
            end
            labelDir = dataset.labelDirs(idx);
        end

        function mode = requireMode(obj)
            if isempty(obj.Session.ModeInfo)
                error('flimgui:noModeDetected', ...
                    'Discover/validate a dataset on the Dataset tab first.');
            end
            mode = obj.Session.ModeInfo.mode;
        end

        function config = requireConfig(obj)
            if isempty(obj.Session.Config)
                error('flimgui:noConfig', ...
                    'No configuration set - visit the Config tab first (or Apply defaults).');
            end
            config = obj.Session.Config;
        end
    end
end
