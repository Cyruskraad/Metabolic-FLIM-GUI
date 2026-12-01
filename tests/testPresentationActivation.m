classdef testPresentationActivation < matlab.unittest.TestCase
    %TESTPRESENTATIONACTIVATION Lifecycle contract for GUI-only refresh gates.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testInactiveGateDefersAndConsumesOnePendingRefresh(testCase)
            % Break caught: inactive views either refresh immediately or keep
            % replaying stale notifications after they become active.
            classAvailable = exist('flimgui.view.PresentationActivation', 'class') == 8;
            testCase.verifyTrue(classAvailable);
            if ~classAvailable
                return;
            end
            gate = flimgui.view.PresentationActivation();
            testCase.verifyTrue(gate.isActive());
            testCase.verifyTrue(gate.requestRefresh());

            gate.deactivate();
            testCase.verifyFalse(gate.isActive());
            testCase.verifyFalse(gate.requestRefresh());
            testCase.verifyFalse(gate.requestRefresh());
            testCase.verifyTrue(gate.activate());
            testCase.verifyFalse(gate.activate());
        end
    end
end
