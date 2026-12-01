classdef testDynamicTableView < matlab.unittest.TestCase
    %TESTDYNAMICTABLEVIEW Tests for DynamicTableView, including the Epic 0
    %   highlightRow/clearHighlight additions used for linked selection.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.DynamicTableView'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createFigure(testCase)
            testCase.Figure = uifigure('Visible', 'off', 'Position', [0 0 600 400]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testHighlightRowSelectsWithoutFiringCallback(testCase)
            view = flimgui.view.widgets.DynamicTableView(testCase.Figure);
            view.setData({1, 'a'; 2, 'b'; 3, 'c'}, {'Num', 'Letter'});

            view.setRowClickedCallback(@(~) testCase.verifyFail( ...
                'highlightRow must not re-fire the row-clicked callback.'));
            view.highlightRow(2); % if this wrongly re-fires the callback, the test fails above

            tableHandle = findobj(testCase.Figure, 'Type', 'uitable');
            testCase.verifyEqual(tableHandle.SelectionType, 'row');
            testCase.verifyEqual(tableHandle.Selection, 2);
        end

        function testClearHighlight(testCase)
            view = flimgui.view.widgets.DynamicTableView(testCase.Figure);
            view.setData({1; 2; 3}, {'Num'});
            view.highlightRow(1);
            view.clearHighlight();
            tableHandle = findobj(testCase.Figure, 'Type', 'uitable');
            testCase.verifyEmpty(tableHandle.Selection);
        end

        function testHighlightRowOutOfRangeIsNoOp(testCase)
            view = flimgui.view.widgets.DynamicTableView(testCase.Figure);
            view.setData({1; 2}, {'Num'});
            view.highlightRow(0);   % should not error
            view.highlightRow(99);  % should not error
        end

        function testHighlightRowOnEmptyTableIsNoOp(testCase)
            view = flimgui.view.widgets.DynamicTableView(testCase.Figure);
            view.highlightRow(1); % should not error even with no data set yet
        end
    end
end
