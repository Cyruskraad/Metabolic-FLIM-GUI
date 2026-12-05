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

        function maps = loadLifetimeMaps(obj, labelDir, mode)
            %LOADLIFETIMEMAPS Input amplitude-weighted lifetime maps of one sample.
            %   MAPS.nadh and MAPS.fad are the fitted tau_Av_Amp maps read and
            %   unit-converted by the backend; MAPS.unit is 'ns' (or 'as
            %   stored' with a backend that predates the conversion API).
            %   Per-channel intensity and photon-count images are not part
            %   of the default preview (December 2026).
            [nadh, fad] = obj.loadRawChannels(labelDir, mode);
            [maps.nadh, maps.unit] = obj.Gateway.lifetimeImageInNanoseconds(nadh.tauAvAmp);
            maps.fad = obj.Gateway.lifetimeImageInNanoseconds(fad.tauAvAmp);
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
