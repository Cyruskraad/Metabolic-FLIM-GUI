classdef RoiDrawingPanel < handle
    %ROIDRAWINGPANEL Interactive per-class ROI drawing on top of an image.
    %
    %   Uses the confirmed-safe design: addRoi(className) drops a small
    %   pre-positioned default images.roi.Polygon (explicit 'Position',
    %   confirmed working on uiaxes inside a uifigure) that the user
    %   drags into shape via native vertex dragging (right-click "Add
    %   Waypoint" for more detail, "Delete" to remove) - never a blocking
    %   freehand/polygon-draw call (drawpolygon/drawfreehand), whose
    %   responsiveness inside a uifigure callback was never independently
    %   verified and cannot be tested here (no tool drives real MATLAB
    %   mouse gestures).
    %
    %   ROI handles are the source of truth - getRoiPositions() reads
    %   .Position directly from each live handle on demand rather than
    %   maintaining a separately-synced copy: images.roi.Polygon's
    %   ROIMoved event only fires for interactive drags, not
    %   programmatic Position changes (confirmed live), so there is no
    %   reliable event to keep a cached copy in sync with anyway.

    properties (Access = private)
        ImagePanel
        Rois = images.roi.Polygon.empty % all live ROIs, draw order
        RoiClasses = {}                  % parallel cellstr, one per Rois element
        ClassColors
        NextDefaultOffset = 0
        RoiListChangedFcn = []
    end

    methods
        function obj = RoiDrawingPanel(parent, classColors)
            arguments
                parent
                classColors = containers.Map({'cell'}, {flimgui.view.AppTheme.Color.Info})
            end
            obj.ImagePanel = flimgui.view.widgets.ImagePreviewPanel(parent);
            obj.ClassColors = classColors;
        end

        function showImage(obj, img, titleText)
            arguments
                obj
                img
                titleText (1, :) char = ''
            end
            obj.ImagePanel.showImage(img, titleText);
            % A fresh image means any previously-drawn ROIs are gone from
            % the axes (cla() inside showImage destroys them) - clear our
            % tracking to match, without deleting handles cla() already dropped.
            obj.Rois = images.roi.Polygon.empty;
            obj.RoiClasses = {};
            obj.notifyListChanged();
        end

        function setRoiListChangedFcn(obj, fcn)
            %SETROILISTCHANGEDFCN FCN() is called (no arguments) whenever
            %   an ROI is added or removed (including via the built-in
            %   right-click Delete), so a caller can refresh an ROI list
            %   display.
            obj.RoiListChangedFcn = fcn;
        end

        function addRoi(obj, className)
            %ADDROI Drops a small pre-positioned default polygon near the
            %   center of the current view (so it's visible regardless of
            %   zoom level), in ClassColors(className)'s color, that the
            %   user drags into shape. Repeated adds are staggered so new
            %   ROIs don't land exactly on top of each other.
            arguments
                obj
                className (1, :) char
            end
            ax = obj.ImagePanel.getAxes();
            xl = ax.XLim;
            yl = ax.YLim;
            r = min(diff(xl), diff(yl)) * 0.08;
            stagger = mod(obj.NextDefaultOffset, 5) * r * 0.3;
            obj.NextDefaultOffset = obj.NextDefaultOffset + 1;
            cx = mean(xl) + stagger;
            cy = mean(yl) + stagger;
            defaultPos = [cx - r, cy - r; cx + r, cy - r; cx + r, cy + r; cx - r, cy + r];
            obj.addRoiAtPosition(className, defaultPos);
        end

        function addRoiAtPosition(obj, className, position)
            %ADDROIATPOSITION Like addRoi, but at an explicit [x,y]
            %   vertex POSITION rather than a small default square - used
            %   to reconstruct ROIs from a saved manual mask or an
            %   imported automatic segmentation result, both of which
            %   already have real vertex positions to place.
            arguments
                obj
                className (1, :) char
                position (:, 2) double
            end
            ax = obj.ImagePanel.getAxes();
            classIndex = nnz(strcmp(obj.RoiClasses, className)) + 1;
            newRoi = images.roi.Polygon(ax, 'Position', position, ...
                'Color', obj.colorForClass(className), ...
                'Label', sprintf('%s %d', obj.classDisplayName(className), classIndex), ...
                'LabelVisible', 'hover', 'Deletable', true);
            addlistener(newRoi, 'ObjectBeingDestroyed', @(src, ~) obj.onRoiDestroyed(src));

            obj.Rois(end + 1) = newRoi;
            obj.RoiClasses{end + 1} = className;
            obj.notifyListChanged();
        end

        function removeRoi(obj, index)
            %REMOVEROI 1-based INDEX into the current (live-only) ROI
            %   list, in draw order across all classes.
            if index < 1 || index > numel(obj.Rois)
                return;
            end
            delete(obj.Rois(index)); % triggers onRoiDestroyed -> untracks + notifies
        end

        function clearAll(obj)
            handles = obj.Rois;
            obj.Rois = images.roi.Polygon.empty;
            obj.RoiClasses = {};
            for i = 1:numel(handles)
                if isvalid(handles(i))
                    delete(handles(i));
                end
            end
            obj.notifyListChanged();
        end

        function positions = getRoiPositions(obj, className)
            %GETROIPOSITIONS Cell array of Position matrices ([x,y] rows)
            %   for every live ROI of CLASSNAME, in draw order.
            positions = {};
            for i = 1:numel(obj.Rois)
                if ~strcmp(obj.RoiClasses{i}, className)
                    continue;
                end
                pos = obj.safeReadRoiProperty(obj.Rois(i), 'Position');
                if ~isempty(pos)
                    positions{end + 1} = pos; %#ok<AGROW>
                end
            end
        end

        function n = numRois(obj, className)
            arguments
                obj
                className (1, :) char = ''
            end
            n = 0;
            for i = 1:numel(obj.Rois)
                if ~isempty(className) && ~strcmp(obj.RoiClasses{i}, className)
                    continue;
                end
                if obj.isRoiStillValid(obj.Rois(i))
                    n = n + 1;
                end
            end
        end

        function names = roiListEntries(obj)
            %ROILISTENTRIES One display string per live ROI, in draw
            %   order - what an "ROI list" UI control should show.
            names = {};
            for i = 1:numel(obj.Rois)
                label = obj.safeReadRoiProperty(obj.Rois(i), 'Label');
                if ~isempty(label)
                    names{end + 1} = char(label); %#ok<AGROW>
                end
            end
        end

        function axesHandle = getAxes(obj)
            axesHandle = obj.ImagePanel.getAxes();
        end
    end

    methods (Access = private)
        function tf = isRoiStillValid(~, roiHandle)
            %ISROISTILLVALID isvalid() checked and used in the same
            %   breath - see safeReadRoiProperty's header for why a
            %   separately-computed validity mask isn't safe here.
            try
                tf = isvalid(roiHandle);
            catch
                tf = false;
            end
        end

        function value = safeReadRoiProperty(obj, roiHandle, propertyName)
            %SAFEREADROIPROPERTY Returns [] instead of erroring if
            %   ROIHANDLE turns out to be invalid at read time, even if
            %   isvalid() was just checked - observed live: destroying
            %   many ROIs at once (e.g. closing the whole figure while
            %   dozens of imported ROIs still exist) can leave this
            %   panel's Rois array holding a handle whose own
            %   ObjectBeingDestroyed listener has fired (removing it
            %   elsewhere) but whose graphics object teardown completes
            %   at a point that doesn't line up with a validity check
            %   done immediately before this read - a plain
            %   isvalid()-then-read still throws "Invalid or deleted
            %   object" in that window. try/catch at the point of use is
            %   the only fully robust guard for that ordering.
            value = [];
            if ~obj.isRoiStillValid(roiHandle)
                return;
            end
            try
                value = roiHandle.(propertyName);
            catch
                value = [];
            end
        end

        function onRoiDestroyed(obj, roiHandle)
            idx = find(obj.Rois == roiHandle, 1);
            if ~isempty(idx)
                obj.Rois(idx) = [];
                obj.RoiClasses(idx) = [];
            end
            obj.notifyListChanged();
        end

        function notifyListChanged(obj)
            if ~isempty(obj.RoiListChangedFcn)
                obj.RoiListChangedFcn();
            end
        end

        function color = colorForClass(obj, className)
            if isKey(obj.ClassColors, className)
                color = obj.ClassColors(className);
            else
                color = flimgui.view.AppTheme.Color.Info;
            end
        end

        function name = classDisplayName(~, className)
            name = [upper(className(1)), className(2:end)];
        end
    end
end
