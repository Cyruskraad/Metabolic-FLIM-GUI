classdef testResultsStatsPublicationUi < matlab.uitest.TestCase
    %TESTRESULTSSTATSPUBLICATIONUI Drives a small real batch run through
    %   real UI gestures (choose/type/press), then verifies the Results,
    %   Statistics, and Publication Figure tabs actually render/behave
    %   correctly - testAppSmoke.m only covers tab selection and Dataset
    %   discovery, not these three tabs' real content.
    %
    %   The one exception to "real gestures only": clicking a specific
    %   uitable ROW to trigger drill-down has no robust pixel-free
    %   matlab.uitest gesture, so that one step calls the table's
    %   CellSelectionCallback directly (documented here, not hidden).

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
            scratchRootToDelete = testCase.ScratchRoot; % capture by value, not via path arithmetic
            testCase.addTeardown(@() rmdir(scratchRootToDelete, 's'));

            testCase.App = launchFlimGui();
            % This end-to-end UI test covers result exploration,
            % statistics, and figure generation.  Exercise those workflows
            % with the CLI's explicit classical segmentation branch; the
            % missing-Cellpose/fail-closed path has separate coverage.
            config = testCase.App.Gateway.getDefaultConfig();
            config.lowRes.segmentationMethod = 'classical';
            testCase.App.Session.Config = config;
            testCase.addTeardown(@() delete(testCase.App.Figure));
        end
    end

    methods (Test)
        function testFullUiFlowThroughResultsStatsAndFigure(testCase)
            app = testCase.App;

            % --- Dataset ---
            datasetTab = testCase.selectWorkspace(app, 'Dataset');
            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), testCase.ScratchRoot);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Tag', 'DiscoverValidateButton');
            testCase.press(validateBtn);
            testCase.verifyEqual(numel(app.Session.Dataset.labels), 5);

            % --- Batch Run ---
            batchTab = testCase.selectWorkspace(app, 'Batch Run');
            runBtn = findobj(batchTab, 'Type', 'uibutton', 'Text', 'Run Full Pipeline');
            testCase.press(runBtn);
            testCase.verifyGreaterThanOrEqual(height(app.Session.GroupedTable), 2);
            testCase.verifyTrue(isfield(app.Session.StatsResults, 'meta'));

            % --- Results: linked canonical studio renders and navigates ---
            resultsTab = testCase.selectWorkspace(app, 'Results');
            sampleList = findobj(resultsTab, 'Tag', 'ExploreSampleList');
            testCase.verifyNumElements(sampleList.Items, 5);
            detailsToggle = findobj(resultsTab, 'Tag', 'ExploreDetailsToggle');
            testCase.press(detailsToggle);
            identityTable = findobj(resultsTab, 'Tag', 'ExploreIdentityTable');
            metricTable = findobj(resultsTab, 'Tag', 'ExploreMetricTable');
            testCase.verifyGreaterThan(size(identityTable.Data, 1), 0);
            testCase.verifyGreaterThan(size(metricTable.Data, 1), 0);
            actionsMenu = findobj(app.Figure, 'Tag', 'ExploreActionsMenu');
            copyAction = findobj(app.Figure, 'Tag', 'ExploreCopyCanonicalArtifact');
            testCase.verifyNumElements(actionsMenu, 1);
            testCase.verifyNumElements(copyAction, 1);
            if ~isempty(actionsMenu) && ~isempty(copyAction)
                testCase.verifyEqual(copyAction.Parent, actionsMenu);
                testCase.verifyEqual(char(copyAction.Enable), 'on');
            end
            testCase.verifyEmpty(findobj(resultsTab, 'Type', 'uibutton', ...
                'Text', 'Export to Excel...'));

            nextButton = findobj(resultsTab, 'Tag', 'ExploreNextObject');
            if strcmp(nextButton.Enable, 'on')
                before = identityTable.Data;
                testCase.press(nextButton);
                testCase.verifyNotEqual(identityTable.Data, before);
            end

            % --- Statistics: summary table has real rows ---
            statsTab = testCase.selectWorkspace(app, 'Statistics');
            summaryTables = findobj(statsTab, 'Type', 'uitable');
            testCase.verifyGreaterThan(size(summaryTables(1).Data, 1), 0);

            % --- Publication Figure: real button press opens a real figure ---
            pubTab = testCase.selectWorkspace(app, 'Publication Figure');
            genBtn = findobj(pubTab, 'Type', 'uibutton', 'Text', 'Generate Figure');
            testCase.press(genBtn);
            allFigs = findall(groot, 'Type', 'figure');
            pubFigs = allFigs(~arrayfun(@(f) strcmp(f.Name, 'FLIM Analysis Workbench'), allFigs));
            testCase.verifyNotEmpty(pubFigs);
            close(pubFigs);
        end

        function testStatsTabDisablesGuiOnlyInference(testCase)
            app = testCase.App;
            statsTab = testCase.selectWorkspace(app, 'Statistics');
            robustBtn = findobj(statsTab, 'Type', 'uibutton', 'Text', 'Compute Robust Comparison');
            rerunBtn = findobj(statsTab, 'Type', 'uibutton', 'Text', 'Re-run Statistics');
            testCase.verifyEqual(char(robustBtn.Enable), 'off');
            testCase.verifySubstring(robustBtn.Tooltip, 'scientific drift');
            testCase.verifyEqual(char(rerunBtn.Enable), 'off');
            testCase.verifySubstring(rerunBtn.Tooltip, 'CLI backend');
        end
    end

    methods (Access = private)
        function panel = selectWorkspace(testCase, app, title)
            panel = selectGuidedWorkspace(testCase, app, title);
        end
    end
end
