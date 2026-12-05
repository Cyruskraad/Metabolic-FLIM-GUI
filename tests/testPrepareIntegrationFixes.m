classdef testPrepareIntegrationFixes < matlab.uitest.TestCase
    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end
    properties
        App
        FocusedOwners = {}
        BusyCapabilityVisitTriggered (1,1) logical = false
        BusyGatewayRejectedCapabilityProbe (1,1) logical = false
        CapabilityControllerBuiltDuringBusyRun (1,1) logical = false
        DeferredCapabilityRows = {}
        DeferredCapabilityDetail (1,1) string = ""
        DeferredCapabilityActionStates (1,:) string = strings(1, 0)
        BusyCapabilityVisitError (1,1) string = ""
    end
    methods (TestMethodSetup)
        function setup(testCase)
            addpath(testCase.GuiRoot, fullfile(testCase.GuiRoot, 'tests', 'helpers'));
            testCase.App = launchFlimGui();
            testCase.addTeardown(@() testPrepareIntegrationFixes.closeFigure(testCase.App.Figure));
        end
    end
    methods (Test)
        function testExternalDependencyAndUnrelatedDraftBothSurviveApply(testCase)
            c = testCase.App.Session.Config; c.datasetRoot = testCase.GuiRoot;
            c.future = struct('mode', 'future-v9', 'empty', [], 'options', struct(), 'callback', @(x) x);
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Essential settings');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'), '/retained-draft-output');
            testCase.App.navigateTo('Capabilities');
            service = flimgui.controller.DependencyCheckService(testCase.App.Gateway, testCase.App.Session);
            service.setSegmentationDependencyDir(testCase.GuiRoot);
            testCase.App.navigateTo('Essential settings');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            expected = c; expected.outputRoot = '/retained-draft-output';
            expected.segmentationDependencyDir = testCase.GuiRoot;
            testCase.verifyEqual(testCase.App.Session.Config, expected);
            testCase.verifyFalse(testCase.App.Session.ConfigDraftDirty);
        end
        function testConflictingDependencyEditsBlockApplyWithoutLosingEither(testCase)
            c = testCase.App.Session.Config; c.datasetRoot = testCase.GuiRoot;
            c.future = struct('options', struct(), 'callback', @(x) x);
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Advanced settings');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_segmentationDependencyDir'), fullfile(testCase.GuiRoot, 'tests'));
            service = flimgui.controller.DependencyCheckService(testCase.App.Gateway, testCase.App.Session);
            service.setSegmentationDependencyDir(testCase.GuiRoot);
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            testCase.verifyEqual(testCase.App.Session.Config.segmentationDependencyDir, testCase.GuiRoot);
            controller = testCase.App.workspaceController('Config');
            testCase.verifyEqual(controller.draftConfig().segmentationDependencyDir, fullfile(testCase.GuiRoot, 'tests'));
            testCase.verifyEqual(controller.draftConfig().future, c.future);
            message = strjoin(string(findobj(testCase.App.Figure, 'Tag', 'ConfigMessage').Value));
            testCase.verifySubstring(lower(message), 'conflict');
            testCase.verifySubstring(message, 'segmentationDependencyDir');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_segmentationDependencyDir'), testCase.GuiRoot);
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            testCase.verifyFalse(testCase.App.Session.ConfigDraftDirty);
            testCase.verifyEqual(testCase.App.Session.Config.segmentationDependencyDir, testCase.GuiRoot);
            testCase.verifyEqual(testCase.App.Session.Config.future, c.future);
        end
        function testAdvancedSearchSurvivesPhaseNavigation(testCase)
            selector = findobj(testCase.App.Figure, 'Tag', 'PrepareContextDropdown');
            testCase.choose(selector, 'Advanced settings');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigSearch'), 'maximum nucleus');
            for phase = {'PhaseExplore', 'PhaseRun'}
                testCase.press(findobj(testCase.App.Figure, 'Tag', phase{1}));
                testCase.press(findobj(testCase.App.Figure, 'Tag', 'PhasePrepare'));
                testCase.verifyEqual(selector.Value, 'Advanced settings');
                testCase.verifyEqual(findobj(testCase.App.Figure, 'Tag', 'ConfigSearch').Value, 'maximum nucleus');
                testCase.verifyNotEmpty(findobj(testCase.App.Figure, 'Tag', 'ConfigField_highRes_maxNucleusArea_px'));
                testCase.verifyEmpty(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'));
            end
        end
        function testFailedProfileSwitchKeepsSelectorAndInvalidText(testCase)
            selector = findobj(testCase.App.Figure, 'Tag', 'PrepareContextDropdown');
            testCase.choose(selector, 'Advanced settings');
            field = findobj(testCase.App.Figure, 'Tag', 'ConfigField_lowRes_claheTileGridSize');
            testCase.type(field, 'invalid vector');
            testCase.choose(selector, 'Essential settings');
            testCase.verifyEqual(selector.Value, 'Advanced settings');
            testCase.verifyTrue(isvalid(field));
            testCase.verifyEqual(field.Value, 'invalid vector');
        end
        function testEssentialRootReplacesDatasetPresentationAndNewRemainsBlank(testCase)
            a = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            b = testCase.highRoot();
            testCase.assumeTrue(isfolder(a) && isfolder(b), ...
                'Real Large_FOV and high-resolution datasets not present - skipping.');
            testCase.App.navigateTo('Dataset');
            field = findobj(testCase.App.Figure, 'Tag', 'PrepareDatasetRoot');
            testCase.type(field, a);
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'DiscoverValidateButton'));
            testCase.App.navigateTo('Essential settings');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_datasetRoot'), b);
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            panel = testCase.App.getTab('Dataset');
            testCase.verifyEqual(field.Value, b);
            report = findobj(panel, 'Type', 'uitextarea');
            testCase.verifyFalse(contains(strjoin(string(report.Value)), a));
            testCase.verifyEmpty(testCase.App.Session.Dataset);
            testCase.App.navigateTo('Review');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton'));
            testCase.verifyTrue(testCase.App.Session.isPreflightCurrent());
            testCase.verifyEqual(testCase.App.Session.ReviewSnapshot.datasetRoot, b);
            testCase.App.navigateTo('Overview');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'NewAnalysisButton'));
            testCase.verifyEqual(field.Value, '');
            testCase.App.navigateTo('Essential settings');
            testCase.App.navigateTo('Dataset');
            testCase.verifyEqual(field.Value, '');
        end
        function testCapabilitiesRefreshesReviewedHighRootOnlyWhenActive(testCase)
            testCase.assumeTrue(isfolder(fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV')) && ...
                isfolder(testCase.highRoot()), ...
                'Real Large_FOV and high-resolution datasets not present - skipping.');
            testCase.App.Session.Config.datasetRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.App.navigateTo('Review');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton'));
            testCase.assertTrue(testCase.App.Session.isPreflightCurrent());
            panel = testCase.App.getTab('Capabilities');
            before = strjoin(string({findobj(panel, 'Type', 'uilabel').Text}));
            testCase.verifySubstring(before, 'No high-resolution dependency is required');
            testCase.App.navigateTo('Essential settings');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_datasetRoot'), testCase.highRoot());
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            testCase.App.navigateTo('Review');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton'));
            testCase.assertTrue(testCase.App.Session.isPreflightCurrent());
            resolved = testCase.App.Session.ReviewSnapshot.result.preflight.segmentationDependencyDir;
            testCase.assertNotEmpty(resolved);
            hidden = strjoin(string({findobj(panel, 'Type', 'uilabel').Text}));
            testCase.verifyEqual(hidden, before);
            testCase.App.navigateTo('Capabilities');
            visible = strjoin(string({findobj(panel, 'Type', 'uilabel').Text}));
            testCase.verifySubstring(visible, resolved);
            testCase.verifySubstring(visible, 'FOUND');
        end
        function testFirstCapabilitiesVisitDuringBusyGatewayProgressDefersAndRecovers(testCase)
            % Break caught: a lazy first Capabilities visit used to call the
            % real gateway from its own busy progress callback, then cache an
            % App placeholder forever instead of preserving a usable page.
            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');
            scratch = makeLabeledDatasetSubset(sourceRoot, {'Ctrl-PD1-50%-00h_1'});
            testCase.addTeardown(@() rmdir(scratch, 's'));

            app = testCase.App;
            config = app.Session.Config;
            config.lowRes.segmentationMethod = 'classical';
            config.output.saveFigures = false;
            config.output.saveOverlays = false;
            app.Session.Config = config;

            datasetTab = selectGuidedWorkspace(testCase, app, 'Dataset');
            testCase.type(findobj(datasetTab, 'Type', 'uieditfield'), scratch);
            testCase.press(findobj(datasetTab, 'Tag', 'DiscoverValidateButton'));
            batchTab = selectGuidedWorkspace(testCase, app, 'Batch Run');
            testCase.assertFalse(app.isWorkspaceBuilt('Dependencies'));

            app.Session.addPresentationListener('LogAppended', ...
                @(~, event) testCase.visitCapabilitiesAtBusyProgress(event));
            testCase.press(findobj(batchTab, 'Tag', 'RunStartButton'));

            testCase.verifyTrue(testCase.BusyCapabilityVisitTriggered);
            testCase.verifyTrue(testCase.BusyGatewayRejectedCapabilityProbe);
            testCase.verifyEqual(testCase.BusyCapabilityVisitError, "");
            testCase.verifyEqual(app.Session.RunStatus, "cancelled");
            testCase.verifyTrue(testCase.CapabilityControllerBuiltDuringBusyRun);
            testCase.verifyEqual(testCase.DeferredCapabilityRows, ...
                {'Environment checks', 'DEFERRED', 'Checks deferred until run finishes.'});
            testCase.verifyEqual(testCase.DeferredCapabilityDetail, "Checks deferred until run finishes.");
            testCase.verifyEqual(testCase.DeferredCapabilityActionStates, ["off" "off" "off"]);

            panel = app.getTab('Capabilities');
            statusTable = findobj(panel, 'Tag', 'DependenciesStatusTable');
            refreshButton = findobj(panel, 'Tag', 'DependenciesRefreshButton');
            cellposeButton = findobj(panel, 'Tag', 'DependenciesTestCellposeButton');
            browseButton = findobj(panel, 'Tag', 'DependenciesBrowseSegDepButton');
            testCase.assertNotEmpty(app.workspaceController('Dependencies'));
            testCase.assertNumElements(statusTable, 1);
            testCase.verifyTrue(any(strcmp(statusTable.Data(:, 1), 'Cellpose (class)')));
            testCase.verifyEqual(string({refreshButton.Enable, cellposeButton.Enable, browseButton.Enable}), ...
                ["on" "on" "on"]);
        end
        function testOverviewHasTerminalMessageAfterOpenAndNew(testCase)
            testCase.assumeTrue(isfolder(fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV')), ...
                'Real Large_FOV dataset not present - skipping.');
            scratch = makeLabeledDatasetSubset(fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV'), {'Ctrl-PD1-50%-00h_1'});
            testCase.addTeardown(@() rmdir(scratch, 's'));
            c = testCase.App.Session.Config; c.datasetRoot = scratch;
            c.outputRoot = fullfile(scratch, 'completed-output');
            c.lowRes.segmentationMethod = 'classical';
            c.output.saveFigures = false; c.output.saveOverlays = false;
            service = flimgui.controller.BatchRunService(testCase.App.Gateway, testCase.App.Session);
            result = service.run(scratch, c);
            testCase.assertEqual(result.status, 'completed');
            controller = testCase.App.workspaceController('Overview');
            testCase.FocusedOwners = {};
            controller.RestoreOwnerFocusFcn = @(owner) testCase.recordOwnerFocus(owner);
            controller.ChooseRunFolderFcn = @() c.outputRoot;
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'OpenCompletedRunButton'));
            testCase.verifyEqual(testCase.App.activePhase(), 'Explore');
            testCase.verifyNumElements(testCase.FocusedOwners, 1);
            testCase.verifyEqual(testCase.FocusedOwners{1}, testCase.App.Figure);
            testCase.App.navigateTo('Overview');
            summary = findobj(testCase.App.Figure, 'Tag', 'PrepareOverviewSummary');
            testCase.verifyFalse(contains(strjoin(string(summary.Value)), 'Opening completed run'));
            testCase.verifySubstring(strjoin(string(summary.Value)), c.outputRoot);
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'NewAnalysisButton'));
            testCase.App.navigateTo('Overview');
            testCase.verifyFalse(contains(strjoin(string(summary.Value)), c.outputRoot));
            testCase.verifyFalse(contains(strjoin(string(summary.Value)), 'Opening completed run'));
        end
    end
    methods (Access = private)
        function recordOwnerFocus(testCase, owner)
            testCase.FocusedOwners{end + 1} = owner;
        end

        function root = highRoot(testCase)
            root = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', 'HUVEC-P6-50P-18h', 'RawData High Res');
        end

        function visitCapabilitiesAtBusyProgress(testCase, event)
            if testCase.BusyCapabilityVisitTriggered || string(event.Entry.message) ~= "Run initialized."
                return;
            end
            testCase.BusyCapabilityVisitTriggered = true;
            app = testCase.App;
            try
                app.Gateway.getCapabilities();
            catch ME
                testCase.BusyGatewayRejectedCapabilityProbe = ...
                    strcmp(ME.identifier, 'flimgui:pipelineBusy');
            end
            try
                app.navigateTo('Capabilities');
                testCase.CapabilityControllerBuiltDuringBusyRun = app.isWorkspaceBuilt('Dependencies');
                panel = findobj(app.Figure, 'Tag', 'WorkspaceDependencies');
                statusTable = findobj(panel, 'Tag', 'DependenciesStatusTable');
                detail = findobj(panel, 'Tag', 'DependenciesSegmentationDetail');
                refreshButton = findobj(panel, 'Tag', 'DependenciesRefreshButton');
                cellposeButton = findobj(panel, 'Tag', 'DependenciesTestCellposeButton');
                browseButton = findobj(panel, 'Tag', 'DependenciesBrowseSegDepButton');
                if numel(statusTable) == 1
                    testCase.DeferredCapabilityRows = statusTable.Data;
                end
                if numel(detail) == 1
                    testCase.DeferredCapabilityDetail = string(detail.Text);
                end
                if numel(refreshButton) == 1 && numel(cellposeButton) == 1 && numel(browseButton) == 1
                    testCase.DeferredCapabilityActionStates = ...
                        string({refreshButton.Enable, cellposeButton.Enable, browseButton.Enable});
                end
            catch ME
                testCase.BusyCapabilityVisitError = string(ME.message);
            end
            app.Session.requestCancel();
        end
    end
    methods (Static, Access = private)
        function closeFigure(f)
            if isvalid(f), close(f); end
        end
    end
end
