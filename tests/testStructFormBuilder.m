classdef testStructFormBuilder < matlab.unittest.TestCase
    %TESTSTRUCTFORMBUILDER Tests for flimgui.view.widgets.StructFormBuilder.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.widgets.StructFormBuilder'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createFigure(testCase)
            testCase.Figure = uifigure('Visible', 'off', 'Position', [0 0 900 700]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testUnknownEnumValueRoundTrips(testCase)
            s = struct('mode', 'future-mode');
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('mode') = struct('kind', 'enum', 'options', {{'auto', 'lowres'}});
            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(flimgui.model.ConfigFormModel.build(s, hints));
            testCase.verifyEqual(builder.getValues(s), s);
        end

        function testInvalidNumericTextRemainsActionable(testCase)
            s = struct('vector', [1 2]);
            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(flimgui.model.ConfigFormModel.build(s));
            edit = findobj(testCase.Figure, 'Type', 'uieditfield');
            edit.Value = 'not a numeric vector';
            testCase.verifyError(@() builder.getValues(s), 'flimgui:ConfigForm:ParseError');
            testCase.verifyEqual(edit.Value, 'not a numeric vector');
        end

        function testFolderHintsRoundTripAndEmptyStructIsVisible(testCase)
            s = struct('datasetRoot', '/data', 'outputRoot', '/output', 'options', struct());
            hints = containers.Map({'datasetRoot', 'outputRoot'}, {struct('kind', 'folder'), struct('kind', 'folder')});
            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(flimgui.model.ConfigFormModel.build(s, hints));
            testCase.verifyEqual(builder.getValues(s), s);
            testCase.verifyNotEmpty(findobj(testCase.Figure, 'Tag', 'ConfigField_options'));
        end

        function testFlatStructRoundTrips(testCase)
            s = struct('name', 'hello', 'count', 5, 'enabled', true, 'ratio', 0.25);
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEqual(out.name, 'hello');
            testCase.verifyEqual(out.count, 5);
            testCase.verifyEqual(out.enabled, true);
            testCase.verifyEqual(out.ratio, 0.25);
        end

        function testNestedStructRoundTrips(testCase)
            s = struct('outer', struct('inner', struct('value', 7)));
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEqual(out.outer.inner.value, 7);
        end

        function testEnumHintRendersDropdownAndRoundTrips(testCase)
            s = struct('mode', 'auto');
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('mode') = struct('kind', 'enum', 'options', {{'auto', 'lowres', 'highres'}});
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEqual(out.mode, 'auto');
        end

        function testCellstrListHintRoundTrips(testCase)
            s = struct('keywords', {{'Ctrl', 'Control'}});
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('keywords') = struct('kind', 'cellstrList');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEqual(out.keywords, {'Ctrl', 'Control'});
        end

        function testNumericVectorRoundTrips(testCase)
            s = struct('tileGrid', [10 10]);
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEqual(out.tileGrid, [10 10]);
        end

        function testNumericEmptyOverrideRoundTrips(testCase)
            s = struct('override', []);
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEmpty(out.override);
        end

        function testUnknownTypeFallsBackToReadOnlyLabelAndRoundTrips(testCase)
            s = struct('weirdField', containers.Map());
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);
            testCase.verifyEqual(nodes(1).valueType, 'unknown');

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes); % should not error
            out = builder.getValues(s);
            testCase.verifyClass(out.weirdField, 'containers.Map');
        end

        function testFunctionHandleFieldRoundTripsViaHint(testCase)
            s = struct('segmentationFcn', []);
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('segmentationFcn') = struct('kind', 'readonlyHandle');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            out = builder.getValues(s);
            testCase.verifyEmpty(out.segmentationFcn); % blank -> [] (built-in)
        end

        function testHighlightPathFindsControlByPathSubstring(testCase)
            s = struct('lowRes', struct('maxCellArea_px', 1000, 'minCellArea_px', 12));
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            nodes = flimgui.model.ConfigFormModel.build(s, hints);

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(nodes);
            found = builder.highlightPath(...
                'config.lowRes.maxCellArea_px (500) must be greater than minCellArea_px (600).');
            testCase.verifyTrue(found);
        end

        function testRebuildClearsPreviousControls(testCase)
            s1 = struct('a', 1);
            s2 = struct('b', 2, 'c', 3);
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');

            builder = flimgui.view.widgets.StructFormBuilder(testCase.Figure);
            builder.build(flimgui.model.ConfigFormModel.build(s1, hints));
            builder.build(flimgui.model.ConfigFormModel.build(s2, hints));
            out = builder.getValues(s2);
            testCase.verifyFalse(isfield(out, 'a'));
            testCase.verifyEqual(out.b, 2);
            testCase.verifyEqual(out.c, 3);
        end
    end
end
