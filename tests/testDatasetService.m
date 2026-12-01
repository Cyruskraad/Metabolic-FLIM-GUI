classdef testDatasetService < matlab.unittest.TestCase
    %TESTDATASETSERVICE Tests for flimgui.controller.DatasetService, against
    %   the project's real, checked-in sample datasets (skipped if absent).

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Service
        ConfigSvc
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
            testCase.Service = flimgui.controller.DatasetService(gateway, session);
            testCase.ConfigSvc = flimgui.controller.ConfigService(gateway, session);
        end
    end

    methods (Test)
        function testLowResDataset(testCase)
            root = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(root), 'Real Large_FOV dataset not present - skipping.');

            config = testCase.ConfigSvc.getDefaultConfig();
            result = testCase.Service.discoverAndValidate(root, config);

            testCase.verifyEqual(numel(result.dataset.labels), 48);
            testCase.verifyEqual(result.scaleInfo.pixelSize_um, 10/3, 'AbsTol', 1e-2);
            testCase.verifyEqual(result.modeInfo.mode, 'lowres');
        end

        function testHighResDataset(testCase)
            root = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-18h', 'RawData High Res');
            testCase.assumeTrue(isfolder(root), 'Real high-res dataset not present - skipping.');

            config = testCase.ConfigSvc.getDefaultConfig();
            result = testCase.Service.discoverAndValidate(root, config);

            testCase.verifyGreaterThan(numel(result.dataset.labels), 0);
            testCase.verifyEqual(result.scaleInfo.pixelSize_um, 0.4, 'AbsTol', 1e-6);
            testCase.verifyEqual(result.modeInfo.mode, 'highres');
        end

        function testNonexistentDatasetRootRaisesClearError(testCase)
            config = testCase.ConfigSvc.getDefaultConfig();
            testCase.verifyError(...
                @() testCase.Service.discoverAndValidate(fullfile(tempdir, 'no_such_flim_dataset'), config), ...
                ?MException);
        end
    end
end
