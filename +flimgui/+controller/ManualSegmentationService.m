classdef ManualSegmentationService < flimgui.controller.PipelineService
    %MANUALSEGMENTATIONSERVICE Disabled until a CLI-native mask API exists.
    %   Existing masks are never modified or deleted. Read-only source image
    %   loading remains available so the disabled tab can show context.

    methods
        function obj = ManualSegmentationService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function [nadh, fad] = loadChannels(obj, labelDir, mode)
            nadh = obj.Gateway.loadChannelImages(labelDir.nadhPath, mode);
            fad = obj.Gateway.loadChannelImages(labelDir.fadPath, mode);
        end

        function tf = hasManualMask(~, datasetRoot, label)
            tf = isfile(fullfile(char(datasetRoot), 'ManualMasks', ...
                [matlab.lang.makeValidName(char(label)), '_ManualMask.mat']));
        end

        function status = capabilityStatus(~)
            status = struct('available', false, ...
                'reason', ['Manual segmentation is disabled because backend API 1 has no ' ...
                    'provenance-safe manual-mask input contract. Existing mask files are preserved.']);
        end

        function varargout = buildLowResSegResult(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = computeLowResManualMetrics(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = buildMaskFromRois(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = validateHighResCells(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = computeHighResManualMetrics(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = importAutomaticSegmentation(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = saveManualMask(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = loadManualMask(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end

        function varargout = buildLowResFallbackSegmentationFcn(obj, varargin)
            varargout = cell(1, nargout);
            obj.raiseUnavailable();
        end
    end

    methods (Access = private)
        function raiseUnavailable(obj)
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end
    end
end
