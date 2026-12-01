classdef testAuthoritativeBackendBoundary < matlab.unittest.TestCase
    %TESTAUTHORITATIVEBACKENDBOUNDARY GUI-to-CLI facade and path ownership.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        PipelineRoot
        Gateway
    end

    methods (TestClassSetup)
        function addGuiPath(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (TestMethodSetup)
        function createGateway(testCase)
            testCase.PipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(testCase.PipelineRoot, ...
                'Run setupFlimGui with the pinned backend before running contract tests.');
            testCase.Gateway = flimgui.controller.PipelineGateway(testCase.PipelineRoot);
        end
    end

    methods (Test)
        function testLocatorFindsCompatibleBackend(testCase)
            testCase.verifyTrue(flimgui.controller.PipelineLocator.isValidPipelineRoot( ...
                testCase.PipelineRoot));
            if ispref('FLIM_GUI', 'pipelineRoot')
                configured = getpref('FLIM_GUI', 'pipelineRoot');
                if flimgui.controller.PipelineLocator.isValidPipelineRoot(configured)
                    testCase.verifyEqual(testCase.PipelineRoot, configured);
                end
            end
        end

        function testGatewayOwnsBootstrapCapabilityProbe(testCase)
            gatewayMethods = string(methods('flimgui.controller.PipelineGateway'));
            testCase.verifyTrue(ismember("isCompatibleRoot", gatewayMethods));
        end

        function testGatewayNegotiatesFacadeAndRestoresExactPath(testCase)
            pathBefore = path;

            capabilities = testCase.Gateway.getCapabilities();
            config = testCase.Gateway.getDefaultConfig();

            testCase.verifyEqual(path, pathBefore);
            testCase.verifyEqual(capabilities.apiMajor, 1);
            testCase.verifyTrue(capabilities.features.authoritativeBatchRun);
            testCase.verifyTrue(isfield(config, 'phasor'));
            testCase.verifyEmpty(testCase.Gateway.missingFunctions());
        end

        function testGatewayPreservesBackendErrorAndPathOnFailure(testCase)
            pathBefore = path;
            missingRoot = fullfile(tempdir, ['missing-flim-', char(java.util.UUID.randomUUID())]);

            testCase.verifyError(@() testCase.Gateway.preflightFlimAnalysis( ...
                missingRoot, testCase.Gateway.getDefaultConfig()), ...
                'validateConfiguration:DatasetRootNotFound');
            testCase.verifyEqual(path, pathBefore);
        end

        function testConfigServiceReturnsExactCliConfig(testCase)
            service = flimgui.controller.ConfigService(testCase.Gateway, flimgui.model.RunSession());
            guiConfig = service.getDefaultConfig();
            cliConfig = testCase.Gateway.getDefaultConfig();

            testCase.verifyEqual(guiConfig, cliConfig);
            testCase.verifyFalse(isfield(guiConfig, 'acquisition'), ...
                'The GUI must not fabricate a second laser repetition-rate field.');
        end

        function testGatewayDoesNotExposeUnusedScientificSubpipeline(testCase)
            publicMethods = string(methods(testCase.Gateway));
            requiredFacade = ["getCapabilities", "getDefaultConfig", ...
                "validateConfiguration", "preflightFlimAnalysis", ...
                "runFlimAnalysis", "loadFlimRun"];
            testCase.verifyTrue(all(ismember(requiredFacade, publicMethods)));
            obsoleteSubpipeline = ["discoverDataset", "segmentLowResCells", ...
                "segmentHighResCells", "computeLowResMetrics", ...
                "computeHighResMetrics", "groupSamplesByCondition", ...
                "runStatisticalAnalysis", "runGroupComparison", ...
                "removeOutliersIQR"];
            testCase.verifyFalse(any(ismember(obsoleteSubpipeline, publicMethods)), ...
                ['The GUI gateway must not expose an independently composable scientific ' ...
                 'subpipeline after migration to the authoritative facade.']);
        end

        function testPreviousRunLoaderRejectsMissingManifest(testCase)
            outputRoot = tempname();
            mkdir(outputRoot);
            testCase.addTeardown(@() rmdir(outputRoot, 's'));
            MainTable = table(1, 'VariableNames', {'Metric'}); %#ok<NASGU>
            save(fullfile(outputRoot, 'MainTable.mat'), 'MainTable');
            service = flimgui.controller.BatchRunService(testCase.Gateway, flimgui.model.RunSession());

            testCase.verifyError(@() service.loadPreviousRun(outputRoot), ...
                'loadFlimRun:MissingManifest');
        end
    end
end
