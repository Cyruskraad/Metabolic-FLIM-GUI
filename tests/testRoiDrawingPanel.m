classdef testRoiDrawingPanel < matlab.unittest.TestCase
    %TESTROIDRAWINGPANEL Tests for the Epic 2 RoiDrawingPanel widget -
    %   the confirmed-safe pre-positioned draggable-polygon ROI drawing
    %   surface (never a blocking freehand/polygon-draw call). Covers
    %   construction, class-scoped queries, and both removal paths
    %   (explicit removeRoi() and an externally-triggered delete(), e.g.
    %   what the built-in right-click "Delete" context menu does) since
    %   both must keep this panel's tracking in sync.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.RoiDrawingPanel'))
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
        function testAddRoiCreatesTrackedPolygon(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            testCase.verifyEqual(panel.numRois('cell'), 1);
            testCase.verifyEqual(panel.numRois(), 1);
            roiHandles = findall(panel.getAxes(), 'Type', 'images.roi.polygon');
            testCase.verifyEqual(numel(roiHandles), 1);
        end

        function testAddRoiAtPositionUsesExactVertices(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            explicitPos = [3 3; 12 3; 12 12; 3 12];
            panel.addRoiAtPosition('cell', explicitPos);
            positions = panel.getRoiPositions('cell');
            testCase.verifyEqual(positions{1}, explicitPos);
        end

        function testRepeatedAddsIncrementDisplayLabel(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            panel.addRoi('cell');
            entries = panel.roiListEntries();
            testCase.verifyEqual(entries, {'Cell 1', 'Cell 2'});
        end

        function testGetRoiPositionsFiltersByClassInDrawOrder(testCase)
            classColors = containers.Map({'cell', 'nucleus'}, {[1 0 0], [0 0 1]});
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure, classColors);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            panel.addRoi('nucleus');
            panel.addRoi('cell');

            cellPositions = panel.getRoiPositions('cell');
            nucleusPositions = panel.getRoiPositions('nucleus');
            testCase.verifyEqual(numel(cellPositions), 2);
            testCase.verifyEqual(numel(nucleusPositions), 1);
            testCase.verifyTrue(all(cellfun(@(p) size(p, 2) == 2, cellPositions)));
        end

        function testRemoveRoiUntracksTheCorrectOne(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            panel.addRoi('cell');
            allPositions = panel.getRoiPositions('cell');
            firstPosition = allPositions{1};

            panel.removeRoi(1);
            testCase.verifyEqual(panel.numRois('cell'), 1);
            remaining = panel.getRoiPositions('cell');
            testCase.verifyFalse(isequal(remaining{1}, firstPosition), ...
                'Removing index 1 should leave the SECOND ROI, not re-return the first.');
        end

        function testExternallyTriggeredDeleteAlsoUpdatesTracking(testCase)
            % Simulates what the built-in right-click "Delete" context
            % menu does (calls delete() on the ROI object directly, not
            % through this panel's own removeRoi()) - the
            % ObjectBeingDestroyed listener must catch this too.
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            panel.addRoi('cell');
            testCase.verifyEqual(panel.numRois('cell'), 2);

            roiHandles = findall(panel.getAxes(), 'Type', 'images.roi.polygon');
            delete(roiHandles(1));
            pause(0.05);
            testCase.verifyEqual(panel.numRois('cell'), 1);
        end

        function testClearAllRemovesEveryRoiFromAxes(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            panel.addRoi('cell');
            panel.clearAll();
            testCase.verifyEqual(panel.numRois(), 0);
            testCase.verifyEmpty(findall(panel.getAxes(), 'Type', 'images.roi.polygon'));
        end

        function testBulkFigureTeardownWithManyRoisDoesNotWarn(testCase)
            % Regression test: closing a figure that still holds many
            % ROIs at once (confirmed live to previously throw "Invalid
            % or deleted object" warnings from inside the
            % ObjectBeingDestroyed listener chain - a TOCTOU gap between
            % an isvalid() check and the property read that follows it)
            % must not error or warn, whether or not a caller is also
            % listening via setRoiListChangedFcn.
            localFig = uifigure('Visible', 'off', 'Position', [0 0 400 400]);
            panel = flimgui.view.widgets.RoiDrawingPanel(localFig);
            panel.setRoiListChangedFcn(@() panel.roiListEntries());
            panel.showImage(rand(50, 50));
            for i = 1:20
                panel.addRoi('cell');
            end
            testCase.verifyEqual(panel.numRois(), 20);

            lastwarn(''); % clear
            delete(localFig);
            pause(0.1);
            [msg, id] = lastwarn();
            testCase.verifyEmpty(msg, sprintf('Unexpected warning during bulk teardown: [%s] %s', id, msg));
        end

        function testShowImageResetsRoiTracking(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.addRoi('cell');
            testCase.verifyEqual(panel.numRois(), 1);

            panel.showImage(rand(50, 50)); % fresh image - cla() drops the old ROI
            testCase.verifyEqual(panel.numRois(), 0);
        end

        function testUnknownClassFallsBackWithoutError(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure, containers.Map({'cell'}, {[1 0 0]}));
            panel.showImage(rand(50, 50));
            panel.addRoi('mito'); % not in the supplied ClassColors map
            testCase.verifyEqual(panel.numRois('mito'), 1); % should not error
        end

        function testRoiListChangedFcnFiresOnAddAndRemove(testCase)
            panel = flimgui.view.widgets.RoiDrawingPanel(testCase.Figure);
            panel.showImage(rand(50, 50));
            panel.setRoiListChangedFcn(@() assignin('base', 'roiPanelCallCount', ...
                evalin('base', 'roiPanelCallCount') + 1));
            assignin('base', 'roiPanelCallCount', 0);
            panel.addRoi('cell');
            panel.removeRoi(1);
            pause(0.05);
            testCase.verifyGreaterThanOrEqual(evalin('base', 'roiPanelCallCount'), 2);
        end
    end
end
