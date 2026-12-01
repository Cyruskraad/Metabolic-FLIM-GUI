classdef testManualSegmentationTab < matlab.unittest.TestCase
    % Unavailable manual editing is visible, explicit, and fail-closed.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testScientificActionsAreDisabledWithExplanation(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            session = flimgui.model.RunSession();
            service = flimgui.controller.ManualSegmentationService(gateway, session);
            preview = flimgui.controller.SegmentationPreviewService(gateway, session);
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            flimgui.view.tabs.ManualSegmentationTab(fig, service, preview, session);

            names = {'Add ROI', 'Import', 'Load Mask', 'Save Mask', 'Compute Metrics'};
            for idx = 1:numel(names)
                button = findobj(fig, 'Type', 'uibutton', 'Text', names{idx});
                testCase.verifyNotEmpty(button);
                testCase.verifyEqual(char(button.Enable), 'off');
                testCase.verifySubstring(button.Tooltip, 'backend API 1');
            end
            labels = findobj(fig, 'Type', 'uilabel');
            testCase.verifyTrue(any(contains(string({labels.Text}), 'provenance-safe')));
        end
    end
end
