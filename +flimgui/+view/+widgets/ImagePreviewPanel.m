classdef ImagePreviewPanel < handle
    %IMAGEPREVIEWPANEL Shared axes with zoom/pan/save for raw/overlay images.
    %
    %   A pipeline visualization function that returns a real annotated
    %   MATLAB figure (e.g. generateOMIOverlay) is rasterized via
    %   exportgraphics rather than reparented into this panel's uiaxes via
    %   copyobj - reparenting a figure with its own colorbar/scale-bar/
    %   annotation layout risks silently breaking that layout logic. This
    %   mirrors the same reparenting-avoidance decision made for the
    %   Publication Figure tab.
    %
    %   SelectionChangedFcn/highlightRegion/addHoverMetric are deliberately
    %   generic (raw pixel coordinates, a caller-supplied mask, a
    %   caller-supplied value map) - this panel never bakes in cell/label
    %   semantics, so it stays reusable by any future feature that needs a
    %   clickable/hoverable image surface, not just the tab that built it
    %   first.

    properties (Access = private)
        Layout
        Axes
        TitleLabel
        ImageHandle
        SelectionChangedFcn = []
        HoverMetricRowIndex = []
    end

    methods
        function obj = ImagePreviewPanel(parent, titleText)
            arguments
                parent
                titleText (1,:) char = ''
            end
            obj.buildUI(parent, titleText);
        end

        function showImage(obj, img, titleText, options)
            arguments
                obj
                img
                titleText (1,:) char = ''
                options.Colormap = 'parula'
                options.DisplayRange (1,:) double = []
                options.ShowColorbar (1,1) logical = false
            end
            cla(obj.Axes);
            colorbar(obj.Axes, 'off');
            % SHOWEMPTY intentionally uses manual [0 1] limits for its
            % normalized message. Restore automatic image limits before
            % presenting a later artifact in the same reusable panel.
            obj.Axes.XLimMode = 'auto';
            obj.Axes.YLimMode = 'auto';
            obj.Axes.CLimMode = 'auto';
            obj.Axes.XTick = [];
            obj.Axes.YTick = [];
            obj.ImageHandle = [];
            obj.HoverMetricRowIndex = []; % cla() drops any prior DataTipTemplate customization
            if isempty(img)
                return;
            end
            if islogical(img) || (isnumeric(img) && ndims(img) == 3)
                obj.ImageHandle = imshow(img, 'Parent', obj.Axes);
            else
                obj.ImageHandle = imagesc(obj.Axes, img);
                colormap(obj.Axes, options.Colormap);
                if ~isempty(options.DisplayRange)
                    clim(obj.Axes, options.DisplayRange);
                end
                if options.ShowColorbar
                    colorbar(obj.Axes);
                end
                axis(obj.Axes, 'image');
            end
            % Establish the exact raster extent explicitly. UIAxes can
            % retain manual [0 1] limits across CLA after an empty-state
            % message, which otherwise crops a valid artifact to one
            % pixel and then propagates that crop through linked views.
            obj.Axes.XLim = [0.5, size(img, 2) + 0.5];
            obj.Axes.YLim = [0.5, size(img, 1) + 0.5];
            obj.ImageHandle.ButtonDownFcn = @(~, evt) obj.onImageClicked(evt);
            if ~isempty(titleText)
                obj.TitleLabel.Text = titleText;
            end
        end

        function showFigureAsImage(obj, figHandle, titleText)
            %SHOWFIGUREASIMAGE Rasterize FIGHANDLE into this panel, then
            %   close it - see class header for why this avoids copyobj.
            arguments
                obj
                figHandle
                titleText (1,:) char = ''
            end
            if isempty(figHandle) || ~isgraphics(figHandle)
                return;
            end
            tmpPng = [tempname(), '.png'];
            try
                exportgraphics(figHandle, tmpPng, 'Resolution', 150);
                img = imread(tmpPng);
                obj.showImage(img, titleText);
            catch ME
                warning('ImagePreviewPanel:RasterizeFailed', ...
                    'Could not rasterize figure for preview: %s', ME.message);
            end
            if isfile(tmpPng)
                delete(tmpPng);
            end
            close(figHandle);
        end

        function clear(obj)
            cla(obj.Axes);
            colorbar(obj.Axes, 'off');
            obj.ImageHandle = [];
            obj.HoverMetricRowIndex = [];
            obj.TitleLabel.Text = '';
        end

        function showEmpty(obj, titleText, message)
            %SHOWEMPTY Render an explicit artifact-availability state.
            %   Empty panels are intentional in the authoritative results
            %   browser: the GUI must not fabricate an image that the CLI
            %   did not persist for this run.
            cla(obj.Axes);
            colorbar(obj.Axes, 'off');
            obj.ImageHandle = [];
            obj.HoverMetricRowIndex = [];
            obj.TitleLabel.Text = titleText;
            text(obj.Axes, 0.5, 0.5, message, ...
                'Units', 'normalized', 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'middle', 'Color', ...
                flimgui.view.AppTheme.Color.TextSecondary, ...
                'FontSize', flimgui.view.AppTheme.Font.SizeCaption, ...
                'Interpreter', 'none');
            obj.Axes.XLim = [0 1];
            obj.Axes.YLim = [0 1];
            obj.Axes.XTick = [];
            obj.Axes.YTick = [];
        end

        function axesHandle = getAxes(obj)
            %GETAXES Read-only accessor to the underlying uiaxes - used by
            %   widgets that need to draw on top of (or synchronize zoom
            %   with) this panel's image, without this panel exposing any
            %   more of its internals than that.
            axesHandle = obj.Axes;
        end

        function setSelectionChangedFcn(obj, fcn)
            %SETSELECTIONCHANGEDFCN Register FCN(evtData) to be called when
            %   the displayed image is clicked. evtData is a struct with
            %   fields PixelX/PixelY (raw data-coordinate pixel location) -
            %   deliberately no cell/label semantics; the owning tab maps
            %   that coordinate to whatever domain object it cares about.
            obj.SelectionChangedFcn = fcn;
        end

        function highlightRegion(obj, mask, options)
            %HIGHLIGHTREGION Draw a boundary outline for MASK on top of the
            %   current image, without disturbing it (no cla).
            arguments
                obj
                mask (:, :) logical
                options.Color (1, 3) double = flimgui.view.AppTheme.Color.Info
                options.LineWidth (1, 1) double = 2
            end
            obj.clearOverlay();
            if ~any(mask(:))
                return;
            end
            boundaries = bwboundaries(mask);
            for i = 1:numel(boundaries)
                b = boundaries{i};
                line(obj.Axes, b(:, 2), b(:, 1), 'Color', options.Color, ...
                    'LineWidth', options.LineWidth, 'Tag', 'ImagePreviewPanelHighlight', ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end
        end

        function clearOverlay(obj)
            delete(findobj(obj.Axes, 'Tag', 'ImagePreviewPanelHighlight'));
        end

        function addHoverMetric(obj, label, valueMap)
            %ADDHOVERMETRIC Show LABEL: valueMap(row,col) in the data-cursor
            %   tooltip when hovering the current image. VALUEMAP must be
            %   the same size as the currently-shown image. Safe to call
            %   repeatedly on the same image (e.g. a caller switching
            %   which metric to show) - the previously-added row is
            %   replaced, not accumulated; a fresh showImage() call resets
            %   this tracking since cla() drops the old DataTipTemplate
            %   entirely.
            arguments
                obj
                label (1, :) char
                valueMap (:, :) double
            end
            if isempty(obj.ImageHandle) || ~isvalid(obj.ImageHandle)
                return;
            end
            seedDatatip = datatip(obj.ImageHandle, 1, 1);
            dtt = obj.ImageHandle.DataTipTemplate;
            if ~isempty(obj.HoverMetricRowIndex) && obj.HoverMetricRowIndex <= numel(dtt.DataTipRows)
                dtt.DataTipRows(obj.HoverMetricRowIndex) = [];
            end
            dtt.DataTipRows(end + 1) = dataTipTextRow(label, valueMap);
            obj.HoverMetricRowIndex = numel(dtt.DataTipRows);
            delete(seedDatatip);
        end
    end

    methods (Access = private)
        function buildUI(obj, parent, titleText)
            obj.Layout = uigridlayout(parent, [2, 1]);
            obj.Layout.RowHeight = {20, '1x'};
            obj.Layout.Padding = [2 2 2 2];
            obj.Layout.RowSpacing = 2;

            obj.TitleLabel = uilabel(obj.Layout, 'Text', titleText, 'FontWeight', 'bold');
            obj.TitleLabel.Layout.Row = 1;

            obj.Axes = uiaxes(obj.Layout);
            obj.Axes.Layout.Row = 2;
            obj.Axes.Toolbar.Visible = 'on';
            enableDefaultInteractivity(obj.Axes);
            obj.Axes.XTick = [];
            obj.Axes.YTick = [];
            axis(obj.Axes, 'image');
        end

        function onImageClicked(obj, evt)
            %ONIMAGECLICKED Reads evt.IntersectionPoint (the standard hit
            %   location MATLAB provides for image/surface/patch
            %   ButtonDownFcn callbacks) rather than obj.Axes.CurrentPoint
            %   - CurrentPoint is read-only and cannot be driven
            %   programmatically, whereas IntersectionPoint is testable by
            %   constructing a plain struct with that field and invoking
            %   the callback directly.
            if isempty(obj.SelectionChangedFcn)
                return;
            end
            pt = evt.IntersectionPoint;
            evtData = struct('PixelX', pt(1), 'PixelY', pt(2));
            obj.SelectionChangedFcn(evtData);
        end
    end
end
