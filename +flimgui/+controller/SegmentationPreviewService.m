classdef SegmentationPreviewService < flimgui.controller.PipelineService
    %SEGMENTATIONPREVIEWSERVICE Capability shell for canonical overlays.
    %   Live segmentation/metric preview is disabled until the CLI exposes a
    %   public preview API. PreviewTab reads saved CLI overlays directly.

    methods
        function obj = SegmentationPreviewService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function status = capabilityStatus(~)
            status = struct('available', false, ...
                'reason', ['Live scientific preview is unavailable in backend API 1. ' ...
                    'Run the full pipeline and inspect its saved canonical overlays.']);
        end

        function [nadh, fad] = loadRawChannels(obj, labelDir, mode)
            %LOADRAWCHANNELS Read-only presentation input; no segmentation.
            nadh = obj.Gateway.loadChannelImages(labelDir.nadhPath, mode);
            fad = obj.Gateway.loadChannelImages(labelDir.fadPath, mode);
        end

        function varargout = segmentOnly(obj, varargin)
            varargout = cell(1, nargout); %#ok<NASGU>
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end

        function varargout = computeMetrics(obj, varargin)
            varargout = cell(1, nargout); %#ok<NASGU>
            status = obj.capabilityStatus();
            error('flimgui:backendCapabilityUnavailable', '%s', status.reason);
        end
    end
end
