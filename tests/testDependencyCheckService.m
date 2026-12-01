classdef testDependencyCheckService < matlab.unittest.TestCase
    %TESTDEPENDENCYCHECKSERVICE Tests against the current, verified environment.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Service
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            flimgui.controller.PipelineLocator.addPipelineToPath(pipelineRoot);
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            gateway = flimgui.controller.PipelineGateway(pipelineRoot);
            session = flimgui.model.RunSession();
            testCase.Service = flimgui.controller.DependencyCheckService(gateway, session);
        end
    end

    methods (Test)
        function testToolboxesReportCurrentEnvironmentAccurately(testCase)
            items = testCase.Service.checkToolboxes();
            capabilities = testCase.Service.Gateway.getCapabilities();
            testCase.verifyEqual({items.name}, {capabilities.dependencies.toolboxes.name});
            testCase.verifyEqual([items.ok], [capabilities.dependencies.toolboxes.available]);
            testCase.verifyFalse(ismember('Parallel Computing Toolbox', {items.name}), ...
                'The GUI must not report an unused toolbox as a backend dependency.');
        end

        function testCellposeClassPresenceMatchesKnownEnvironment(testCase)
            info = testCase.Service.checkCellpose();
            capabilities = testCase.Service.Gateway.getCapabilities();
            testCase.verifyEqual(info.classPresent, ...
                capabilities.dependencies.integrations.cellposeClassAvailable);
        end

        function testSegmentationDependencyFolderCorrectlyReportsMissing(testCase)
            missingFolder = fullfile(tempname(), 'intentionally-missing-dependency');
            config = testCase.Service.Gateway.getDefaultConfig();
            config.segmentationDependencyDir = missingFolder;
            testCase.Service.Session.Config = config;
            info = testCase.Service.checkSegmentationDependencyFolder();
            testCase.verifyFalse(info.found);
            testCase.verifyEqual(info.fileCount, 0);
            testCase.verifyEqual(info.folder, missingFolder);
            testCase.verifyEqual(info.source, 'config.segmentationDependencyDir');
        end

        function testDependencyFolderChangeMarksCompletedResultsStale(testCase)
            config = testCase.Service.Gateway.getDefaultConfig();
            testCase.Service.Session.Config = config;
            testCase.Service.Session.RunStatus = "completed";
            testCase.Service.Session.Manifest = struct('status', 'completed');
            testCase.Service.Session.ResultsStale = false;
            selected = fullfile(tempdir, 'new-segmentation-dependency');

            testCase.Service.setSegmentationDependencyDir(selected);

            testCase.verifyEqual( ...
                testCase.Service.Session.Config.segmentationDependencyDir, selected);
            testCase.verifyTrue(testCase.Service.Session.ResultsStale);
        end

        function testDependencyFolderChangeLeavesFreshSessionFresh(testCase)
            config = testCase.Service.Gateway.getDefaultConfig();
            testCase.Service.Session.Config = config;
            selected = fullfile(tempdir, 'new-segmentation-dependency');

            testCase.Service.setSegmentationDependencyDir(selected);

            testCase.verifyFalse(testCase.Service.Session.ResultsStale);
        end
    end
end
