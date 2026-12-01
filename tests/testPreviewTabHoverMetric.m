classdef testPreviewTabHoverMetric < matlab.unittest.TestCase
    % Hover metrics are disabled until a canonical label-row map exists.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testHoverAndLiveMetricsAreExplicitlyDisabled(testCase)
            [fig, session, service] = testCase.makeContext();
            flimgui.view.tabs.PreviewTab(fig, service, session);
            metricControl = findobj(fig, 'Type', 'uidropdown', ...
                'Items', {'Hover metrics unavailable'});
            testCase.verifyEqual(char(metricControl.Enable), 'off');
            testCase.verifySubstring(metricControl.Tooltip, 'canonical label-to-row');
            compute = findobj(fig, 'Type', 'uibutton', 'Text', 'Compute Metrics');
            testCase.verifyEqual(char(compute.Enable), 'off');
            testCase.verifySubstring(compute.Tooltip, 'CLI owns');
        end
    end

    methods (Access = private)
        function [fig, session, service] = makeContext(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            session = flimgui.model.RunSession();
            service = flimgui.controller.SegmentationPreviewService(gateway, session);
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
        end
    end
end
