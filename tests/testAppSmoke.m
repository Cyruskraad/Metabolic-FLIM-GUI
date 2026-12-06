classdef testAppSmoke < matlab.uitest.TestCase
    %TESTAPPSMOKE Click-through smoke test: launches the real App, drives
    %   its UI through real gestures (choose/type/press, not direct
    %   callback calls) - confirms wiring end-to-end, not just isolated
    %   logic.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        App
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.App'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function launchApp(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            testCase.App = launchFlimGui();
            testCase.addTeardown(@() delete(testCase.App.Figure));
        end
    end

    methods (Test)
        function testAllNamedWorkspacesNavigateWithoutError(testCase)
            titles = {'Dataset', 'Config', 'Preview', 'Manual Segmentation', ...
                'Dependencies', 'Batch Run', 'Results', 'Statistics', ...
                'Compare', 'Clustering', 'Spatial Metabolism', 'Phasor', ...
                'Publication Figure'};
            for i = 1:numel(titles)
                testCase.App.navigateTo(titles{i});
                panel = testCase.App.getTab(titles{i});
                testCase.verifyTrue(isa(panel, 'matlab.ui.container.Panel'));
                testCase.verifyEqual(char(panel.Visible), 'on');
                testCase.verifyTrue(testCase.App.isWorkspaceBuilt(titles{i}), ...
                    sprintf('%s must build its controller rather than leave a visible error placeholder.', ...
                    titles{i}));
                testCase.verifyNotEmpty(testCase.App.workspaceController(titles{i}));
            end
        end

        function testLazyShellInitializesExactCliDefaultsWithoutBuildingConfig(testCase)
            % Break caught: lazy Config construction used to leave Config empty,
            % allowing a prior run's lossy manifest configuration to become the
            % editable draft during bindLoadedRun.
            expected = testCase.App.Gateway.getDefaultConfig();

            testCase.verifyEqual(testCase.App.Session.Config, expected);
            testCase.verifyFalse(testCase.App.isWorkspaceBuilt('Config'), ...
                'Default initialization must not eagerly construct Config controls.');
        end

        function testLazyShellPreservesAnExistingEditableDraft(testCase)
            % Break caught: initializing defaults must never overwrite a draft
            % that was deliberately preserved across a reopened session.
            draft = testCase.App.Gateway.getDefaultConfig();
            draft.datasetRoot = '/preserved-editable-draft';
            session = flimgui.model.RunSession();
            session.Config = draft;
            reopened = flimgui.App(testCase.App.Gateway, session);
            testCase.addTeardown(@() testAppSmoke.deleteIfValid(reopened.Figure));

            testCase.verifyEqual(reopened.Session.Config, draft);
            testCase.verifyFalse(reopened.isWorkspaceBuilt('Config'));
        end

        function testDatasetTabDiscoversRealDatasetViaRealUiInteraction(testCase)
            root = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(root), 'Real Large_FOV dataset not present - skipping.');

            datasetTab = testCase.App.getTab('Dataset');

            editFields = findobj(datasetTab, 'Type', 'uieditfield');
            testCase.type(editFields(1), root);
            validateBtn = findobj(datasetTab, 'Type', 'uibutton', 'Text', 'Discover & Validate');
            testCase.press(validateBtn);

            testCase.verifyEqual(numel(testCase.App.Session.Dataset.labels), 48);
            testCase.verifyEqual(testCase.App.Session.ModeInfo.mode, 'lowres');
        end

        function testCloseDuringRunRequestsCancellation(testCase)
            testCase.App.Session.RunStatus = "running";
            fig = testCase.App.Figure;
            closeCallback = fig.CloseRequestFcn;

            closeCallback(fig, []);

            testCase.verifyTrue(testCase.App.Session.CancelRequested);
            testCase.verifyFalse(isvalid(fig));
        end

        function testStaleCanonicalResultsAreVisiblyFlagged(testCase)
            testCase.App.Session.MainTable = table({1}, ...
                'VariableNames', {'Metric'}, 'RowNames', {'Sample_A'});
            testCase.App.Session.ResultsStale = true;
            testCase.App.Session.notifyStateChanged();

            allLabels = findobj(testCase.App.Figure, 'Type', 'uilabel');
            labelText = string({allLabels.Text});
            testCase.verifyTrue(any(contains(lower(labelText), 'results stale')), ...
                'The compact shell status must visibly flag stale canonical results.');

            testCase.App.getTab('Results');
            actionsMenu = findobj(testCase.App.Figure, 'Tag', 'ExploreActionsMenu');
            copyAction = findobj(testCase.App.Figure, 'Tag', 'ExploreCopyCanonicalArtifact');
            testCase.verifyNumElements(actionsMenu, 1);
            testCase.verifyNumElements(copyAction, 1);
            if isempty(actionsMenu) || isempty(copyAction)
                return;
            end
            testCase.verifyEqual(copyAction.Parent, actionsMenu);
            testCase.verifyEqual(char(copyAction.Enable), 'off');
            singleCellAction = findobj(testCase.App.Figure, 'Tag', 'ExploreExportSingleCellTable');
            testCase.verifyNumElements(singleCellAction, 1);
            if ~isempty(singleCellAction)
                testCase.verifyEqual(singleCellAction.Parent, actionsMenu);
                testCase.verifyEqual(char(singleCellAction.Enable), 'off');
            end

            publicationTab = testCase.App.getTab('Publication Figure');
            generateButton = findobj(publicationTab, 'Type', 'uibutton', ...
                'Text', 'Generate Figure');
            testCase.verifyEqual(char(generateButton.Enable), 'off');
            testCase.verifySubstring(generateButton.Tooltip, 'configuration has changed');
        end
    end

    methods (Static, Access = private)
        function deleteIfValid(figureHandle)
            if ~isempty(figureHandle) && isvalid(figureHandle)
                delete(figureHandle);
            end
        end
    end
end
