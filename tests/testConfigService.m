classdef testConfigService < matlab.unittest.TestCase
    %TESTCONFIGSERVICE Tests for flimgui.controller.ConfigService.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        ConfigService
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
            testCase.ConfigService = flimgui.controller.ConfigService(gateway, session);
        end
    end

    methods (Test)
        function testGetDefaultConfigReturnsStruct(testCase)
            config = testCase.ConfigService.getDefaultConfig();
            testCase.verifyClass(config, 'struct');
            testCase.verifyTrue(isfield(config, 'lowRes'));
            testCase.verifyTrue(isfield(config, 'highRes'));
        end

        function testValidateAcceptsDefaultWithDatasetRoot(testCase)
            config = testCase.ConfigService.getDefaultConfig();
            config.datasetRoot = pwd;
            testCase.ConfigService.validate(config); % should not throw
        end

        function testValidateRejectsBrokenMaxLessThanMin(testCase)
            config = testCase.ConfigService.getDefaultConfig();
            config.datasetRoot = pwd;
            config.lowRes.maxCellArea_px = config.lowRes.minCellArea_px - 1;
            testCase.verifyError(@() testCase.ConfigService.validate(config), ?MException);
        end

        function testFieldHintsCoverKnownSpecialCases(testCase)
            hints = testCase.ConfigService.fieldHints();
            testCase.verifyTrue(isKey(hints, 'datasetRoot'));
            testCase.verifyTrue(isKey(hints, 'lowRes.segmentationMethod'));
            testCase.verifyEqual(hints('lowRes.segmentationMethod').kind, 'enum');
        end

        function testConfigFormModelClassifiesEveryDefaultField(testCase)
            config = testCase.ConfigService.getDefaultConfig();
            hints = testCase.ConfigService.fieldHints();
            nodes = flimgui.model.ConfigFormModel.build(config, hints);
            allTypes = testCase.collectValueTypes(nodes);
            testCase.verifyTrue(all(~cellfun(@isempty, allTypes)));
            testCase.verifyTrue(any(strcmp(allTypes, 'struct')));
            testCase.verifyFalse(any(strcmp(allTypes, 'unknown')), ...
                'Every current getDefaultConfig() field should classify to a known type.');
        end
    end

    methods (Access = private)
        function types = collectValueTypes(testCase, nodes)
            types = {};
            for i = 1:numel(nodes)
                types{end+1} = nodes(i).valueType; %#ok<AGROW>
                if strcmp(nodes(i).valueType, 'struct')
                    types = [types, testCase.collectValueTypes(nodes(i).children)]; %#ok<AGROW>
                end
            end
        end
    end
end
