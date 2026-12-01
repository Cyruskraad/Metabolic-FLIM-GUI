classdef testImageComparisonGrid < matlab.unittest.TestCase
    %TESTIMAGECOMPARISONGRID Tests for the Epic 1 ImageComparisonGrid
    %   widget - a side-by-side gallery of ImagePreviewPanels replacing
    %   ResultsTab's old single dropdown-driven overlay viewer.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.ImageComparisonGrid'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createFigure(testCase)
            testCase.Figure = uifigure('Visible', 'off', 'Position', [0 0 900 400]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testEmptyStateOnConstruction(testCase)
            flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            lbl = findobj(testCase.Figure, 'Type', 'uilabel');
            testCase.verifyNotEmpty(lbl);
            testCase.verifyTrue(any(contains({lbl.Text}, 'no saved images')));
        end

        function testSetImagesCreatesOnePanelPerImage(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            images = {rand(10, 10), rand(15, 15, 3)};
            titles = {'First', 'Second'};
            grid.setImages(images, titles);

            imgHandles = findall(testCase.Figure, 'Type', 'image');
            testCase.verifyEqual(numel(imgHandles), 2);
            labels = findobj(testCase.Figure, 'Type', 'uilabel');
            titleTexts = {labels.Text};
            testCase.verifyTrue(any(strcmp(titleTexts, 'First')));
            testCase.verifyTrue(any(strcmp(titleTexts, 'Second')));
        end

        function testSetImagesWithEmptyCellShowsEmptyState(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            grid.setImages({rand(5, 5)}, {'Only'});
            grid.setImages({}, {});
            imgHandles = findall(testCase.Figure, 'Type', 'image');
            testCase.verifyEmpty(imgHandles);
            lbl = findobj(testCase.Figure, 'Type', 'uilabel');
            testCase.verifyTrue(any(contains({lbl.Text}, 'no saved images')));
        end

        function testClearResetsToEmptyState(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            grid.setImages({rand(5, 5)}, {'Only'});
            grid.clear();
            imgHandles = findall(testCase.Figure, 'Type', 'image');
            testCase.verifyEmpty(imgHandles);
        end

        function testReplacingImagesRemovesOldPanels(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            grid.setImages({rand(5, 5), rand(5, 5), rand(5, 5)}, {'A', 'B', 'C'});
            testCase.verifyEqual(numel(findall(testCase.Figure, 'Type', 'image')), 3);
            grid.setImages({rand(5, 5)}, {'OnlyOne'});
            testCase.verifyEqual(numel(findall(testCase.Figure, 'Type', 'image')), 1);
        end

        function testMultiplePanelsHaveLinkedZoomPan(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            grid.setImages({rand(20, 20), rand(20, 20)}, {'A', 'B'});
            axesHandles = findall(testCase.Figure, 'Type', 'axes');
            testCase.verifyEqual(numel(axesHandles), 2);
            axesHandles(1).XLim = [3, 12];
            axesHandles(1).YLim = [4, 15];
            testCase.verifyEqual(axesHandles(2).XLim, [3, 12]);
            testCase.verifyEqual(axesHandles(2).YLim, [4, 15]);
        end

        function testSinglePanelDoesNotErrorOnLinkAttempt(testCase)
            grid = flimgui.view.widgets.ImageComparisonGrid(testCase.Figure);
            grid.setImages({rand(5, 5)}, {'Only'}); % should not error with only 1 panel
            testCase.verifyEqual(numel(findall(testCase.Figure, 'Type', 'image')), 1);
        end
    end
end
