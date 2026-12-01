classdef testPipelineLocator < matlab.unittest.TestCase
    %TESTPIPELINELOCATOR Tests for flimgui.controller.PipelineLocator.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (Test)
        function testLocatesRealPipeline(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.verifyNotEmpty(root, ...
                'Expected to locate the real, sibling FLIM_Pipeline folder.');
            testCase.verifyTrue(flimgui.controller.PipelineLocator.isValidPipelineRoot(root));
        end

        function testRejectsBogusFolder(testCase)
            bogus = tempname();
            mkdir(bogus);
            testCase.addTeardown(@() rmdir(bogus, 's'));
            testCase.verifyFalse(flimgui.controller.PipelineLocator.isValidPipelineRoot(bogus));
        end

        function testRejectsEmptyAndNonexistentFolder(testCase)
            testCase.verifyFalse(flimgui.controller.PipelineLocator.isValidPipelineRoot(''));
            testCase.verifyFalse(flimgui.controller.PipelineLocator.isValidPipelineRoot('/no/such/path/at/all'));
        end

        function testAddPipelineToPathExposesGetDefaultConfig(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(root, 'Real pipeline not found - skipping.');
            flimgui.controller.PipelineLocator.addPipelineToPath(root);
            testCase.verifyEqual(exist('getDefaultConfig', 'file'), 2);
        end
    end
end
