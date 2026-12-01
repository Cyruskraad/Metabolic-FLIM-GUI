classdef testSegmentationPreviewService < matlab.unittest.TestCase
    % Live scientific preview must fail closed until the CLI exposes it.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Service
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            testCase.Service = flimgui.controller.SegmentationPreviewService( ...
                gateway, flimgui.model.RunSession());
        end
    end

    methods (Test)
        function testCapabilityExplainsCanonicalOverlayWorkflow(testCase)
            status = testCase.Service.capabilityStatus();
            testCase.verifyFalse(status.available);
            testCase.verifySubstring(status.reason, 'saved canonical overlays');
        end

        function testLiveSegmentationAndMetricsFailClosed(testCase)
            testCase.verifyError(@() testCase.Service.segmentOnly('sample'), ...
                'flimgui:backendCapabilityUnavailable');
            testCase.verifyError(@() testCase.Service.computeMetrics('sample'), ...
                'flimgui:backendCapabilityUnavailable');
        end
    end
end
