classdef testSetupFlimGui < matlab.unittest.TestCase
    %TESTSETUPFLIMGUI Reproducible GUI-only installation/configuration.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addGuiPath(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (Test)
        function testSetupPersistsCompatibleBackendWithoutPathPollution(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            testCase.preservePreference();
            pathBefore = path;

            report = setupFlimGui(pipelineRoot);

            testCase.verifyEqual(report.guiVersion, '1.1.0-rc2');
            testCase.verifyEqual(report.backendApiMajor, 1);
            testCase.verifyEqual(char(java.io.File(getpref('FLIM_GUI', 'pipelineRoot')).getCanonicalPath()), ...
                char(java.io.File(pipelineRoot).getCanonicalPath()));
            testCase.verifyEqual(path, pathBefore, ...
                'Setup must not add the backend or otherwise pollute an existing MATLAB path.');
        end
    end

    methods (Access = private)
        function preservePreference(testCase)
            hadPreference = ispref('FLIM_GUI', 'pipelineRoot');
            if hadPreference
                oldValue = getpref('FLIM_GUI', 'pipelineRoot');
            else
                oldValue = '';
            end
            testCase.addTeardown(@() restorePreference(hadPreference, oldValue));
        end
    end
end

function restorePreference(hadPreference, oldValue)
if hadPreference
    setpref('FLIM_GUI', 'pipelineRoot', oldValue);
elseif ispref('FLIM_GUI', 'pipelineRoot')
    rmpref('FLIM_GUI', 'pipelineRoot');
end
end
