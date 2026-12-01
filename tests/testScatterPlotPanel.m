classdef testScatterPlotPanel < matlab.unittest.TestCase
    %TESTSCATTERPLOTPANEL Tests for the Epic 3 ScatterPlotPanel widget -
    %   categorical cluster scatter with hover/click, mirroring
    %   ImagePreviewPanel's own selection-callback convention.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.ScatterPlotPanel'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createFigure(testCase)
            testCase.Figure = uifigure('Visible', 'off', 'Position', [0 0 500 400]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testPlotClustersCreatesOneSeriesPerCluster(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            scores = [1 1; 2 2; 10 10; 11 11; 12 12];
            clusterIdx = [1; 1; 2; 2; 2];
            panel.plotClusters(scores, clusterIdx);
            scatterHandles = findall(panel.getAxes(), 'Type', 'scatter');
            testCase.verifyEqual(numel(scatterHandles), 2);
        end

        function testLegendShowsClusterNames(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            scores = [1 1; 2 2; 10 10];
            clusterIdx = [1; 1; 2];
            panel.plotClusters(scores, clusterIdx);
            lgd = findobj(testCase.Figure, 'Type', 'legend');
            testCase.verifyNotEmpty(lgd);
            testCase.verifyEqual(sort(lgd.String), sort({'Cluster 1', 'Cluster 2'}));
        end

        function testHoverLabelsAppearInDataTip(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            scores = [1 1; 2 2; 10 10];
            clusterIdx = [1; 1; 2];
            hoverLabels = {'CellA', 'CellB', 'CellC'};
            panel.plotClusters(scores, clusterIdx, hoverLabels);
            scatterHandles = findall(panel.getAxes(), 'Type', 'scatter');
            for i = 1:numel(scatterHandles)
                dtt = scatterHandles(i).DataTipTemplate;
                testCase.verifyTrue(any(strcmp({dtt.DataTipRows.Label}, 'ID')));
                testCase.verifyTrue(any(strcmp({dtt.DataTipRows.Label}, 'Cluster')));
            end
        end

        function testClickResolvesToNearestOriginalPointIndex(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            scores = [1 1; 2 2; 10 10; 11 11; 12 12];
            clusterIdx = [1; 1; 2; 2; 2];
            panel.plotClusters(scores, clusterIdx);

            panel.setSelectionChangedFcn(@(evtData) assignin('base', 'clickedIndex', evtData.PointIndex));
            scatterHandles = findall(panel.getAxes(), 'Type', 'scatter');
            % Cluster 2's series holds original rows [3 4 5] (1-based) -
            % click near (11,11), the middle point (original row 4).
            cluster2Handle = scatterHandles(arrayfun(@(h) isequal(sort(h.XData), [10 11 12]), scatterHandles));
            fakeEvt = struct('IntersectionPoint', [11.1, 10.9, 0]);
            cluster2Handle.ButtonDownFcn(cluster2Handle, fakeEvt);
            testCase.verifyEqual(evalin('base', 'clickedIndex'), 4);
        end

        function testClearRemovesAllSeriesAndLegend(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            scores = [1 1; 2 2; 10 10];
            clusterIdx = [1; 1; 2];
            panel.plotClusters(scores, clusterIdx);
            panel.clear();
            testCase.verifyEmpty(findall(panel.getAxes(), 'Type', 'scatter'));
        end

        function testAllClusterColorsContrastWithDarkAxes(testCase)
            background = flimgui.view.AppTheme.Color.InsetBackground;
            palette = flimgui.view.AppTheme.ClusterPalette;
            for idx = 1:size(palette, 1)
                color = flimgui.view.AppTheme.clusterColor(idx);
                contrast = testCase.contrastRatio(color, background);
                testCase.verifyGreaterThanOrEqual(contrast, 3, ...
                    sprintf('Cluster palette color %d lacks 3:1 contrast on dark axes.', idx));
            end
        end

        function testUsesDarkAxesAndLiteralScientificAxisLabels(testCase)
            panel = flimgui.view.widgets.ScatterPlotPanel(testCase.Figure);
            panel.plotClusters([0.1 0.2; 0.3 0.4], [1; 2], {}, ...
                'XLabel', 'NADH_tau_1', 'YLabel', 'FAD_alpha_2');
            ax = panel.getAxes();

            testCase.verifyEqual(ax.Color, flimgui.view.AppTheme.Color.InsetBackground, ...
                'AbsTol', 1e-12);
            testCase.verifyEqual(ax.XLabel.String, 'NADH_tau_1');
            testCase.verifyEqual(ax.XLabel.Interpreter, 'none');
            testCase.verifyEqual(ax.YLabel.String, 'FAD_alpha_2');
            testCase.verifyEqual(ax.YLabel.Interpreter, 'none');
        end
    end

    methods (Static, Access = private)
        function ratio = contrastRatio(foreground, background)
            foregroundLuminance = testScatterPlotPanel.relativeLuminance(foreground);
            backgroundLuminance = testScatterPlotPanel.relativeLuminance(background);
            ratio = (max(foregroundLuminance, backgroundLuminance) + 0.05) / ...
                (min(foregroundLuminance, backgroundLuminance) + 0.05);
        end

        function luminance = relativeLuminance(rgb)
            linear = rgb;
            low = rgb <= 0.04045;
            linear(low) = rgb(low) / 12.92;
            linear(~low) = ((rgb(~low) + 0.055) / 1.055) .^ 2.4;
            luminance = dot(linear, [0.2126, 0.7152, 0.0722]);
        end
    end
end
