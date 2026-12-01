classdef testSpatialMetabolismTab < matlab.uitest.TestCase
    %TESTSPATIALMETABOLISMTAB Drives a small real high-res batch run
    %   through real UI gestures, then verifies the Spatial Metabolism
    %   tab's three modes (Zonal Metabolism, Mitochondrial Network,
    %   Colocalization) all populate the per-cell table and scatter
    %   without error, and that a Large_FOV dataset correctly shows no data
    %   (this tab's analyses only exist in the high-res branch).

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.App'))
                addpath(testCase.GuiRoot);
            end
            addpath(fullfile(testCase.GuiRoot, 'tests', 'helpers'));
        end
    end

    methods (Test)
        function testAllThreeModesPopulateTableAndScatter(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            sourceRoot = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-00h', 'RawData High Res');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real high-res dataset not present - skipping.');
            refSegDir = fullfile(fileparts(testCase.ProjectRoot), 'Original_FLIM_Codes', ...
                'Matlab Segmentation model and functions');
            testCase.assumeTrue(isfolder(refSegDir), 'Reference segmentation dependency not present - skipping.');

            labels = {'HUVEC_Control1', 'HUVEC_Control2'};
            scratchRoot = makeLabeledDatasetSubset(sourceRoot, labels);
            testCase.addTeardown(@() rmdir(scratchRoot, 's'));

            app = launchFlimGui();
            testCase.addTeardown(@() delete(app.Figure));

            datasetTab = testCase.selectWorkspace(app, 'Dataset');
            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), scratchRoot);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Tag', 'DiscoverValidateButton');
            testCase.press(validateBtn);
            app.Session.Config.segmentationDependencyDir = refSegDir;

            batchTab = testCase.selectWorkspace(app, 'Batch Run');
            runBtn = findobj(batchTab, 'Type', 'uibutton', 'Text', 'Run Full Pipeline');
            testCase.press(runBtn);
            testCase.assumeGreaterThan(height(app.Session.CellNetworkTable), 0, 'No cells segmented - cannot test.');

            spatialTab = testCase.selectWorkspace(app, 'Spatial Metabolism');
            pause(0.2);

            modeDropdown = findobj(spatialTab, 'Type', 'uidropdown', ...
                'Tooltip', 'Which already-computed high-res spatial/network analysis to view.');
            plotBtn = findobj(spatialTab, 'Type', 'uibutton', 'Text', 'Plot');

            for mode = {'Zonal Metabolism', 'Mitochondrial Network', 'Colocalization'}
                testCase.choose(modeDropdown, mode{1});
                pause(0.1);
                resultsTable = findobj(spatialTab, 'Type', 'uitable');
                testCase.verifyGreaterThan(size(resultsTable.Data, 1), 0, ...
                    sprintf('%s: expected per-cell rows in the results table.', mode{1}));
                testCase.verifyGreaterThan(size(resultsTable.Data, 2), 2, ...
                    sprintf('%s: expected metric columns beyond the 2 identifier columns.', mode{1}));

                testCase.press(plotBtn);
                pause(0.1);
                scatterHandles = findall(spatialTab, 'Type', 'scatter');
                testCase.verifyEqual(numel(scatterHandles), 1, ...
                    sprintf('%s: expected exactly one plain (non-cluster) scatter series.', mode{1}));
                lgd = findobj(spatialTab, 'Type', 'legend');
                testCase.verifyEqual(lgd.String, {'Cells'}, ...
                    'The single series should be labeled "Cells", not "Cluster 1".');
            end
        end

        function testLowResModeShowsNoHighResDataAvailable(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');

            labels = {'Ctrl-PD1-50%-00h_1', 'Ctrl-PD1-50%-00h_2'};
            scratchRoot = makeLabeledDatasetSubset(sourceRoot, labels);
            testCase.addTeardown(@() rmdir(scratchRoot, 's'));

            app = launchFlimGui();
            testCase.addTeardown(@() delete(app.Figure));

            datasetTab = testCase.selectWorkspace(app, 'Dataset');
            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), scratchRoot);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Tag', 'DiscoverValidateButton');
            testCase.press(validateBtn);
            % This availability test is not an optional AI-dependency test.
            % Keep its Large_FOV fixture on the explicit CLI classical branch.
            config = app.Session.Config;
            config.lowRes.segmentationMethod = 'classical';
            app.Session.Config = config;

            batchTab = testCase.selectWorkspace(app, 'Batch Run');
            runBtn = findobj(batchTab, 'Type', 'uibutton', 'Text', 'Run Full Pipeline');
            testCase.press(runBtn);
            testCase.assertEqual(app.Session.RunStatus, "completed");
            testCase.assertGreaterThan(height(app.Session.MainTable), 0);

            spatialTab = testCase.selectWorkspace(app, 'Spatial Metabolism');
            pause(0.2);

            xDropdown = findobj(spatialTab, 'Type', 'uidropdown', 'Tooltip', 'X-axis metric.');
            testCase.verifyEqual(xDropdown.Items, {'(no high-res data available)'});
        end
    end

    methods (Access = private)
        function panel = selectWorkspace(testCase, app, title)
            panel = selectGuidedWorkspace(testCase, app, title);
        end
    end
end
