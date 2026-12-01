classdef testRobustStatsService < matlab.unittest.TestCase
    % GUI-only inferential statistics are forbidden by the backend boundary.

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
            testCase.Service = flimgui.controller.RobustStatsService( ...
                gateway, flimgui.model.RunSession());
        end
    end

    methods (Test)
        function testCapabilityExplainsWhyInferenceIsDisabled(testCase)
            status = testCase.Service.capabilityStatus();
            testCase.verifyFalse(status.available);
            testCase.verifySubstring(status.reason, 'CLI backend');
            testCase.verifySubstring(status.reason, 'scientific drift');
        end

        function testAllLegacyInferenceEntryPointsFailClosed(testCase)
            testCase.verifyError(@() testCase.Service.compareToNaive(), ...
                'flimgui:backendCapabilityUnavailable');
            testCase.verifyError(@() testCase.Service.runSampleLevelTest(), ...
                'flimgui:backendCapabilityUnavailable');
            testCase.verifyError(@() testCase.Service.runMixedEffectsTest(), ...
                'flimgui:backendCapabilityUnavailable');
        end
    end
end
