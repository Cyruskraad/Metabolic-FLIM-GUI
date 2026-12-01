classdef ScatterPlotPanel < handle
    %SCATTERPLOTPANEL Categorical (per-cluster) scatter plot: AppTheme
    %   cluster colors, a legend, dataTipTextRow hover, and a click
    %   callback - the same SelectionChangedFcn(evtData) convention
    %   ImagePreviewPanel establishes in Epic 1, reused here (evtData.
    %   PointIndex is the clicked point's index into the ORIGINAL row
    %   order passed to plotClusters, i.e. before per-cluster grouping)
    %   so a future scatter-point <-> table-row linked selection can
    %   follow the same pattern PreviewTab already uses for images.
    %
    %   A click is resolved to "nearest plotted point to the click
    %   coordinate" (confirmed live: ButtonDownFcn's IntersectionPoint
    %   gives the click's data coordinate, not which marker was hit -
    %   unlike an image's pixel-exact indexing, discrete scatter points
    %   need nearest-neighbor matching).

    properties (Access = private)
        Axes
        SelectionChangedFcn = []
        SeriesHandles = matlab.graphics.chart.primitive.Scatter.empty
        PointIndices = {} % parallel to SeriesHandles: each series' original row indices
    end

    methods
        function obj = ScatterPlotPanel(parent)
            obj.Axes = uiaxes(parent);
            theme = flimgui.view.AppTheme;
            obj.Axes.Color = theme.Color.InsetBackground;
            obj.Axes.XColor = theme.Color.TextPrimary;
            obj.Axes.YColor = theme.Color.TextPrimary;
            obj.Axes.GridColor = theme.Color.TextDisabled;
            obj.Axes.Toolbar.Visible = 'on';
            enableDefaultInteractivity(obj.Axes);
        end

        function axesHandle = getAxes(obj)
            axesHandle = obj.Axes;
        end

        function setSelectionChangedFcn(obj, fcn)
            %SETSELECTIONCHANGEDFCN FCN(evtData) fires on a point click,
            %   evtData.PointIndex is the clicked point's index into the
            %   original row order passed to plotClusters.
            obj.SelectionChangedFcn = fcn;
        end

        function plotClusters(obj, scores, clusterIdx, hoverLabels, options)
            %PLOTCLUSTERS SCORES is an Nx2 projection (e.g. PCA/t-SNE
            %   output); CLUSTERIDX is a per-point (Nx1) cluster
            %   assignment; HOVERLABELS is an optional Nx1 cellstr shown
            %   in the hover tooltip alongside the cluster number (e.g.
            %   CellID) - pass {} to omit. OPTIONS.SERIESLABELS overrides
            %   the default "Cluster %d" legend text per unique(CLUSTERIDX)
            %   entry (e.g. {'NADH','FAD'} for a two-channel scatter that
            %   isn't really about clusters at all) - pass {} (default) to
            %   keep the cluster-number legend.
            arguments
                obj
                scores (:, 2) double
                clusterIdx (:, 1) double
                hoverLabels cell = {}
                options.XLabel (1, :) char = 'Component 1'
                options.YLabel (1, :) char = 'Component 2'
                options.SeriesLabels cell = {}
            end
            cla(obj.Axes);
            legend(obj.Axes, 'off');
            obj.SeriesHandles = matlab.graphics.chart.primitive.Scatter.empty;
            obj.PointIndices = {};

            uniqueClusters = unique(clusterIdx);
            hold(obj.Axes, 'on');
            for i = 1:numel(uniqueClusters)
                mask = clusterIdx == uniqueClusters(i);
                idx = find(mask);
                color = flimgui.view.AppTheme.clusterColor(i);
                if numel(options.SeriesLabels) >= i
                    displayName = options.SeriesLabels{i};
                else
                    displayName = sprintf('Cluster %d', uniqueClusters(i));
                end
                h = scatter(obj.Axes, scores(mask, 1), scores(mask, 2), 36, color, 'filled', ...
                    'DisplayName', displayName, ...
                    'ButtonDownFcn', @(src, evt) obj.onSeriesClicked(src, evt));
                clusterColData = repmat(uniqueClusters(i), nnz(mask), 1);
                dtt = h.DataTipTemplate;
                if ~isempty(hoverLabels)
                    dtt.DataTipRows(end + 1) = dataTipTextRow('ID', hoverLabels(idx));
                end
                dtt.DataTipRows(end + 1) = dataTipTextRow('Cluster', clusterColData);
                obj.SeriesHandles(end + 1) = h;
                obj.PointIndices{end + 1} = idx;
            end
            hold(obj.Axes, 'off');
            theme = flimgui.view.AppTheme;
            legendHandle = legend(obj.Axes, 'show', 'Location', 'bestoutside');
            legendHandle.Color = theme.Color.PanelBackground;
            legendHandle.TextColor = theme.Color.TextPrimary;
            legendHandle.EdgeColor = theme.Color.TextDisabled;
            xlabel(obj.Axes, options.XLabel, 'Interpreter', 'none', ...
                'Color', theme.Color.TextPrimary);
            ylabel(obj.Axes, options.YLabel, 'Interpreter', 'none', ...
                'Color', theme.Color.TextPrimary);
        end

        function clear(obj)
            cla(obj.Axes);
            legend(obj.Axes, 'off');
            obj.SeriesHandles = matlab.graphics.chart.primitive.Scatter.empty;
            obj.PointIndices = {};
        end
    end

    methods (Access = private)
        function onSeriesClicked(obj, srcHandle, evt)
            if isempty(obj.SelectionChangedFcn)
                return;
            end
            seriesIdx = find(obj.SeriesHandles == srcHandle, 1);
            if isempty(seriesIdx)
                return;
            end
            clickXY = evt.IntersectionPoint(1:2);
            seriesXY = [srcHandle.XData(:), srcHandle.YData(:)];
            distances = vecnorm(seriesXY - clickXY, 2, 2);
            [~, nearestLocal] = min(distances);
            originalRowIndex = obj.PointIndices{seriesIdx}(nearestLocal);
            evtData = struct('PointIndex', originalRowIndex);
            obj.SelectionChangedFcn(evtData);
        end
    end
end
