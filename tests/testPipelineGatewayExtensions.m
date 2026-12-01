classdef testPipelineGatewayExtensions < matlab.unittest.TestCase
    %TESTPIPELINEGATEWAYEXTENSIONS Narrow presentation-facing gateway surface.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Gateway
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            testCase.Gateway = flimgui.controller.PipelineGateway(pipelineRoot);
        end
    end

    methods (Test)
        function testNoMissingNegotiatedFunctions(testCase)
            testCase.verifyEmpty(testCase.Gateway.missingFunctions());
        end

        function testReadOnlyChannelLoadUsesAuthoritativePreflightContext(testCase)
            root = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(root), 'Real Large_FOV dataset not present - skipping.');
            preflight = testCase.Gateway.preflightFlimAnalysis( ...
                root, testCase.Gateway.getDefaultConfig());
            pathBefore = path;

            channel = testCase.Gateway.loadChannelImages( ...
                preflight.dataset.labelDirs(1).nadhPath, preflight.mode);

            testCase.verifyEqual(path, pathBefore);
            testCase.verifyTrue(isfield(channel, 'events'));
            testCase.verifyNotEmpty(channel.events);
        end

        function testGenericInvokeRejectsUnadvertisedScientificFunction(testCase)
            testCase.verifyError( ...
                @() testCase.Gateway.invoke('computeLowResMetrics', 1), ...
                'flimgui:pipelineFunctionMissing');
        end
    end
end
