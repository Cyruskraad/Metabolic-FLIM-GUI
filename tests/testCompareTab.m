classdef testCompareTab < matlab.uitest.TestCase
    %TESTCOMPARETAB Drives a small real batch run through real UI
    %   gestures, then verifies the Compare tab's two modes (Control vs
    %   Treatment, Custom Selection) both resolve real samples and render
    %   the expected number of side-by-side panels.
    %
    %   The one exception to "real gestures only": selecting multiple
    %   items in the Custom Selection listbox has no robust pixel-free
    %   matlab.uitest gesture, so that step sets .Value directly and
    %   invokes ValueChangedFcn (same documented exception
    %   testResultsStatsPublicationUi.m already takes for its drill-down
    %   test).

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        App
        ScratchRoot
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.App'))
                addpath(testCase.GuiRoot);
            end
            addpath(fullfile(testCase.GuiRoot, 'tests', 'helpers'));
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');

            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');

            labels = {'Ctrl-PD1-50%-00h_1', 'Ctrl-PD1-50%-00h_2', ...
                'PBM-PD3-50%-00h_1', 'PBM-PD3-50%-00h_2', 'PBM-PD3-50%-00h_3'};
            testCase.ScratchRoot = makeLabeledDatasetSubset(sourceRoot, labels);
            scratchRootToDelete = testCase.ScratchRoot;
            testCase.addTeardown(@() rmdir(scratchRootToDelete, 's'));

            testCase.App = launchFlimGui();
            % These tests exercise comparison behavior, not the optional
            % Cellpose integration.  Keep the backend configuration
            % explicit so a clean MATLAB installation executes the same
            % deterministic classical branch instead of inheriting the
            % CLI's fail-closed AI publication default.
            config = testCase.App.Gateway.getDefaultConfig();
            config.lowRes.segmentationMethod = 'classical';
            testCase.App.Session.Config = config;
            testCase.addTeardown(@() delete(testCase.App.Figure));
        end
    end

    methods (Test)
        function testControlVsTreatmentModeShowsBothSamples(testCase)
            app = testCase.App;

            datasetTab = testCase.selectWorkspace(app, 'Dataset');
            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), testCase.ScratchRoot);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Tag', 'DiscoverValidateButton');
            testCase.press(validateBtn);
            testCase.verifyEqual(numel(app.Session.Dataset.labels), 5);

            batchTab = testCase.selectWorkspace(app, 'Batch Run');
            runBtn = findobj(batchTab, 'Type', 'uibutton', 'Text', 'Run Full Pipeline');
            testCase.press(runBtn);
            testCase.verifyTrue(isfield(app.Session.StatsResults, 'meta'));

            compareTab = testCase.selectWorkspace(app, 'Compare');
            pause(0.2); %#ok<*NASGU> % matches the flake-stabilizing pause established for uitest gestures

            pairDropdown = findobj(compareTab, 'Type', 'uidropdown', 'Tooltip', ...
                'Condition pair, from the last Statistics run.');
            testCase.verifyFalse(startsWith(pairDropdown.Value, '('));

            controlDropdown = findobj(compareTab, 'Type', 'uidropdown', 'Tooltip', 'Control-group sample to show.');
            treatmentDropdown = findobj(compareTab, 'Type', 'uidropdown', 'Tooltip', 'Treatment-group sample to show.');
            testCase.verifyTrue(startsWith(controlDropdown.Value, 'Ctrl'));
            testCase.verifyTrue(startsWith(treatmentDropdown.Value, 'PBM'));

            compareBtn = findobj(compareTab, 'Type', 'uibutton', 'Text', 'Compare');
            testCase.press(compareBtn);
            imgHandles = findall(compareTab, 'Type', 'image');
            testCase.verifyEqual(numel(imgHandles), 2);
        end

        function testCustomSelectionModeShowsSelectedSamples(testCase)
            app = testCase.App;

            datasetTab = testCase.selectWorkspace(app, 'Dataset');
            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), testCase.ScratchRoot);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Tag', 'DiscoverValidateButton');
            testCase.press(validateBtn);

            batchTab = testCase.selectWorkspace(app, 'Batch Run');
            runBtn = findobj(batchTab, 'Type', 'uibutton', 'Text', 'Run Full Pipeline');
            testCase.press(runBtn);

            compareTab = testCase.selectWorkspace(app, 'Compare');
            pause(0.2);

            modeDropdown = findobj(compareTab, 'Type', 'uidropdown', ...
                'Tooltip', 'Choose how to pick the samples to compare.');
            testCase.choose(modeDropdown, 'Custom Selection');

            listbox = findobj(compareTab, 'Type', 'uilistbox');
            testCase.verifyEqual(sort(listbox.Items), sort(app.Session.Dataset.labels));

            % No robust pixel-free multi-select gesture (see class header).
            listbox.Value = listbox.Items(1:3);
            listbox.ValueChangedFcn(listbox, []);

            compareBtn = findobj(compareTab, 'Type', 'uibutton', 'Text', 'Compare');
            testCase.press(compareBtn);
            imgHandles = findall(compareTab, 'Type', 'image');
            testCase.verifyEqual(numel(imgHandles), 3);
        end
    end

    methods (Access = private)
        function panel = selectWorkspace(testCase, app, title)
            panel = selectGuidedWorkspace(testCase, app, title);
        end
    end
end
