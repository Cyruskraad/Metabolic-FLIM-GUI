classdef ImageComparisonGrid < handle
    %IMAGECOMPARISONGRID Shows every saved overlay image for one sample
    %   side by side, instead of a single dropdown-driven viewer that
    %   only shows one at a time. run_flim_analysis.m saves 1-3 images
    %   per Large_FOV sample (segmented-area, ORR, OMI-index - the latter
    %   two skipped for a zero-cell sample) and exactly 1 per high-res
    %   sample (cell/nucleus/mito mask overlay), so this never needs more
    %   than a single row.
    %
    %   Panels' zoom/pan are linked (linkaxes, confirmed working on
    %   uiaxes) whenever more than one image is shown - safe because
    %   every caller only ever compares images that share the same FOV/
    %   pixel size (either multiple saved images for one sample, or
    %   multiple samples from the same dataset in the Compare tab).

    properties (Access = private)
        Container
        InnerLayout
        Panels = flimgui.view.widgets.ImagePreviewPanel.empty
    end

    methods
        function obj = ImageComparisonGrid(parent)
            obj.Container = parent;
            obj.buildEmptyState('(no saved images for this sample)');
        end

        function setImages(obj, images, titles)
            %SETIMAGES IMAGES/TITLES are same-length cell arrays; each
            %   image gets its own ImagePreviewPanel, laid out side by
            %   side in one row. Call with {} (or omit) to clear.
            arguments
                obj
                images (1, :) cell = {}
                titles (1, :) cell = repmat({''}, 1, numel(images))
            end
            delete(obj.InnerLayout);
            obj.Panels = flimgui.view.widgets.ImagePreviewPanel.empty;
            if isempty(images)
                obj.buildEmptyState('(no saved images for this sample)');
                return;
            end
            n = numel(images);
            obj.InnerLayout = uigridlayout(obj.Container, [1, n]);
            obj.InnerLayout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            for i = 1:n
                panelContainer = uipanel(obj.InnerLayout, 'BorderType', 'line');
                panel = flimgui.view.widgets.ImagePreviewPanel(panelContainer);
                panel.showImage(images{i}, titles{i});
                obj.Panels(end + 1) = panel;
            end
            if n > 1
                linkaxes(arrayfun(@(p) p.getAxes(), obj.Panels), 'xy');
            end
        end

        function clear(obj)
            delete(obj.InnerLayout);
            obj.Panels = flimgui.view.widgets.ImagePreviewPanel.empty;
            obj.buildEmptyState('(no saved images for this sample)');
        end
    end

    methods (Access = private)
        function buildEmptyState(obj, message)
            obj.InnerLayout = uigridlayout(obj.Container, [1, 1]);
            obj.InnerLayout.Padding = flimgui.view.AppTheme.Spacing.NonePadding;
            uilabel(obj.InnerLayout, 'Text', message, ...
                'HorizontalAlignment', 'center', ...
                'FontColor', flimgui.view.AppTheme.Color.TextSecondary);
        end
    end
end
