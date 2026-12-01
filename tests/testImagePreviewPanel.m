classdef testImagePreviewPanel < matlab.unittest.TestCase
    %TESTIMAGEPREVIEWPANEL Tests for the Epic 0 ImagePreviewPanel additions
    %   (getAxes, configurable showImage options, SelectionChangedFcn,
    %   highlightRegion/clearOverlay, addHoverMetric). Verifies every
    %   existing caller's call pattern still works unchanged (backward
    %   compatibility is a hard requirement per the design).

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.ImagePreviewPanel'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createFigure(testCase)
            testCase.Figure = uifigure('Visible', 'off', 'Position', [0 0 400 400]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testBackwardCompatibleShowImageCalls(testCase)
            % Exact call patterns used today by PreviewTab.m/ResultsTab.m.
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure, 'Test');
            panel.showImage(rand(20, 20));
            panel.showImage(rand(20, 20), 'A title');
            panel.showImage(logical(rand(20, 20) > 0.5), 'Logical image');
            panel.showImage(uint8(255 * rand(20, 20, 3)), 'RGB image');
            panel.showImage([], 'Empty');
            % No error thrown for any of these -> backward compatibility confirmed.
        end

        function testGetAxesReturnsUnderlyingAxes(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            ax = panel.getAxes();
            testCase.verifyClass(ax, 'matlab.ui.control.UIAxes');
        end

        function testConfigurableColormapDisplayRangeAndColorbar(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(magic(10), 'Scalar', 'Colormap', 'jet', ...
                'DisplayRange', [0 100], 'ShowColorbar', true);
            ax = panel.getAxes();
            testCase.verifyEqual(ax.CLim, [0 100]);
            testCase.verifyNotEmpty(findobj(ax.Parent, 'Type', 'colorbar'));
        end

        function testRepeatedColorbarCallsDoNotStack(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            for i = 1:3
                panel.showImage(magic(5), '', 'ShowColorbar', true);
            end
            ax = panel.getAxes();
            testCase.verifyEqual(numel(findobj(ax.Parent, 'Type', 'colorbar')), 1);
        end

        function testSelectionChangedFcnFires(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(rand(20, 20));
            imgHandle = findobj(panel.getAxes(), 'Type', 'image');
            testCase.verifyNotEmpty(imgHandle);
            testCase.verifyClass(imgHandle.ButtonDownFcn, 'function_handle');

            % Simulate a click (no real mouse gesture available headlessly) by
            % invoking the wired callback directly with a synthetic
            % IntersectionPoint (the real, documented field MATLAB
            % populates for image/surface/patch ButtonDownFcn events - not
            % simulatable via a real mouse click headlessly, but directly
            % testable this way), and confirm it reaches
            % SelectionChangedFcn with the expected struct shape/values.
            panel.setSelectionChangedFcn(@(evtData) testCase.verifyEqual( ...
                [evtData.PixelX, evtData.PixelY], [7, 3]));
            fakeEvt = struct('IntersectionPoint', [7, 3, 0]);
            imgHandle.ButtonDownFcn(imgHandle, fakeEvt);
        end

        function testHighlightRegionAndClearOverlay(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(rand(20, 20));
            mask = false(20, 20);
            mask(5:10, 5:10) = true;
            panel.highlightRegion(mask);
            lines = findobj(panel.getAxes(), 'Tag', 'ImagePreviewPanelHighlight');
            testCase.verifyNotEmpty(lines);
            panel.clearOverlay();
            lines = findobj(panel.getAxes(), 'Tag', 'ImagePreviewPanelHighlight');
            testCase.verifyEmpty(lines);
        end

        function testHighlightRegionWithEmptyMaskIsNoOp(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(rand(20, 20));
            panel.highlightRegion(false(20, 20)); % should not error
            lines = findobj(panel.getAxes(), 'Tag', 'ImagePreviewPanelHighlight');
            testCase.verifyEmpty(lines);
        end

        function testAddHoverMetricDoesNotError(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(magic(10));
            panel.addHoverMetric('ORR', rand(10, 10)); % should not error
        end

        function testAddHoverMetricReplacesRatherThanAccumulates(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(magic(10));
            imgHandle = findobj(panel.getAxes(), 'Type', 'image');

            panel.addHoverMetric('MetricA', rand(10, 10));
            countAfterFirst = numel(imgHandle.DataTipTemplate.DataTipRows);

            panel.addHoverMetric('MetricB', rand(10, 10));
            rowsAfterSecond = imgHandle.DataTipTemplate.DataTipRows;
            testCase.verifyEqual(numel(rowsAfterSecond), countAfterFirst);
            testCase.verifyTrue(any(strcmp({rowsAfterSecond.Label}, 'MetricB')));
            testCase.verifyFalse(any(strcmp({rowsAfterSecond.Label}, 'MetricA')));

            % A fresh showImage() must reset tracking, not carry over a
            % stale row index from the destroyed prior image object.
            panel.showImage(magic(10));
            freshImgHandle = findobj(panel.getAxes(), 'Type', 'image');
            panel.addHoverMetric('MetricC', rand(10, 10));
            rowsAfterFresh = freshImgHandle.DataTipTemplate.DataTipRows;
            testCase.verifyEqual(numel(rowsAfterFresh), countAfterFirst);
            testCase.verifyTrue(any(strcmp({rowsAfterFresh.Label}, 'MetricC')));
        end

        function testClearResetsColorbarAndImageHandle(testCase)
            panel = flimgui.view.widgets.ImagePreviewPanel(testCase.Figure);
            panel.showImage(magic(10), '', 'ShowColorbar', true);
            panel.clear();
            ax = panel.getAxes();
            testCase.verifyEmpty(findobj(ax.Parent, 'Type', 'colorbar'));
        end
    end
end
