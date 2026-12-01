classdef testManualSegmentationService < matlab.unittest.TestCase
    % Manual scientific mutation stays disabled until the CLI owns it.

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
            testCase.Service = flimgui.controller.ManualSegmentationService( ...
                gateway, flimgui.model.RunSession());
        end
    end

    methods (Test)
        function testCapabilityIsExplicitlyUnavailable(testCase)
            status = testCase.Service.capabilityStatus();
            testCase.verifyFalse(status.available);
            testCase.verifySubstring(status.reason, 'provenance-safe');
            testCase.verifySubstring(status.reason, 'preserved');
        end

        function testEveryScientificOrMutationEntryPointFailsClosed(testCase)
            calls = { ...
                @() testCase.Service.buildLowResSegResult({}, zeros(2), 'A'), ...
                @() testCase.Service.computeLowResManualMetrics([], [], [], []), ...
                @() testCase.Service.buildMaskFromRois({}, [2 2]), ...
                @() testCase.Service.validateHighResCells(false(2), false(2)), ...
                @() testCase.Service.computeHighResManualMetrics([], [], [], [], [], '', 1, []), ...
                @() testCase.Service.importAutomaticSegmentation(false(2)), ...
                @() testCase.Service.saveManualMask(tempdir, 'A', struct()), ...
                @() testCase.Service.loadManualMask(tempdir, 'A'), ...
                @() testCase.Service.buildLowResFallbackSegmentationFcn(tempdir)};
            for idx = 1:numel(calls)
                testCase.verifyError(calls{idx}, 'flimgui:backendCapabilityUnavailable');
            end
        end

        function testExistingMaskDetectionIsReadOnly(testCase)
            scratch = tempname();
            mkdir(scratch);
            testCase.addTeardown(@() rmdir(scratch, 's'));
            maskDir = fullfile(scratch, 'ManualMasks');
            mkdir(maskDir);
            maskPath = fullfile(maskDir, 'SampleA_ManualMask.mat');
            sentinel = 17; %#ok<NASGU>
            save(maskPath, 'sentinel');
            before = dir(maskPath);
            testCase.verifyTrue(testCase.Service.hasManualMask(scratch, 'Sample A'));
            after = dir(maskPath);
            testCase.verifyEqual(after.bytes, before.bytes);
            testCase.verifyEqual(after.datenum, before.datenum);
        end
    end
end
