classdef testGuidedPrepare < matlab.uitest.TestCase
    % Guard complete scientific drafts, authoritative review and atomic Open.
    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end
    properties
        App
        FocusedOwners = {}
    end
    methods (TestMethodSetup)
        function setup(testCase)
            addpath(testCase.GuiRoot);
            testCase.App = launchFlimGui();
            testCase.addTeardown(@() testGuidedPrepare.closeFigure(testCase.App.Figure));
        end
    end
    methods (Test)
        function testPendingDatasetSelectionCannotReviewOldAppliedRoot(testCase)
            c = testCase.App.Session.Config;
            c.datasetRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            c.lowRes.segmentationMethod = 'classical';
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Dataset');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'PrepareDatasetRoot'), '/unvalidated-selection');
            testCase.App.navigateTo('Review');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton'));
            testCase.verifyFalse(testCase.App.Session.isPreflightCurrent());
            testCase.verifyEqual(char(findobj(testCase.App.Figure, 'Tag', 'PrepareRunButton').Enable), 'off');
        end
        function testNewAlsoClearsExistingDatasetControls(testCase)
            testCase.App.navigateTo('Dataset');
            field = findobj(testCase.App.Figure, 'Tag', 'PrepareDatasetRoot');
            testCase.type(field, '/old-dataset-selection');
            testCase.App.navigateTo('Overview');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'NewAnalysisButton'));
            testCase.verifyEqual(field.Value, '');
        end
        function testHighResolutionReviewPreservesExactAppliedConfig(testCase)
            root = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-18h', 'RawData High Res');
            testCase.assumeTrue(isfolder(root), 'Original high-resolution fixture is unavailable.');
            c = testCase.App.Session.Config; c.datasetRoot = root;
            c.highRes.segmentationMethod = 'classical';
            c.outputRoot = tempname;
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Review');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton'));
            testCase.verifyTrue(testCase.App.Session.isPreflightCurrent());
            testCase.verifyEqual(testCase.App.Session.Config, c);
            testCase.verifyFalse(isfolder(c.outputRoot));
            text = strjoin(string(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewSummary').Value));
            for term = ["highres", "0.4", "classical", "Lifetime", "Output", "Scale"]
                testCase.verifySubstring(text, term);
            end
            selector = findobj(testCase.App.Figure, 'Tag', 'PrepareReviewView');
            testCase.assertNotEmpty(selector);
            testCase.choose(selector, 'Validation details');
            detail = strjoin(string(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewSummary').Value));
            testCase.verifySubstring(detail, 'nFilesChecked');
            testCase.verifySubstring(detail, 'Dependency capabilities');
            testCase.choose(selector, 'Summary');
            testCase.verifyEqual(strjoin(string(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewSummary').Value)), text);
            testCase.App.Session.Config.stats.statisticalUnit = 'sample';
            testCase.App.Session.notifyStateChanged();
            testCase.verifyFalse(testCase.App.Session.isPreflightCurrent());
            testCase.verifyEqual(char(findobj(testCase.App.Figure, 'Tag', 'PrepareRunButton').Enable), 'off');
        end
        function testBatchCannotBypassReviewOrStartWhileRunning(testCase)
            testCase.App.navigateTo('Batch Run');
            button = findobj(testCase.App.Figure, 'Text', 'Run Full Pipeline');
            testCase.verifyEqual(char(button.Enable), 'off');
            testCase.App.Session.Config.datasetRoot = fullfile(testCase.GuiRoot, 'missing-data');
            testCase.App.Session.RunStatus = "running";
            button.ButtonPushedFcn(button, []);
            testCase.verifyEqual(testCase.App.Session.RunStatus, "running");
            labels = string({findobj(testCase.App.Figure, 'Type', 'uilabel').Text});
            testCase.verifyFalse(any(contains(labels, 'No valid dataset root')));
        end
        function testCapabilitiesContainsUnsupportedEditingAndDatasetPreview(testCase)
            testCase.App.navigateTo('Capabilities');
            labels = string({findobj(testCase.App.Figure, 'Type', 'uilabel').Text});
            testCase.verifyTrue(any(contains(lower(labels), 'manual segmentation')));
            testCase.App.navigateTo('Dataset');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'PrepareRawPreview'));
            testCase.verifyEqual(testCase.App.activeWorkspace(), 'Preview');
        end
        function testLandingAndSettingsShareOneController(testCase)
            testCase.verifyEqual(testCase.App.activeWorkspace(), 'Overview');
            selector = findobj(testCase.App.Figure, 'Tag', 'PrepareContextDropdown');
            testCase.assertNotEmpty(selector);
            testCase.choose(selector, 'Essential settings');
            config = testCase.App.workspaceController('Config');
            testCase.assertNotEmpty(config);
            testCase.verifyNumElements(findobj(testCase.App.Figure, '-regexp', 'Tag', '^ConfigField_'), 13);
            testCase.choose(selector, 'Advanced settings');
            testCase.verifyEqual(testCase.App.workspaceController('Config'), config);
            testCase.verifyGreaterThan(numel(findobj(testCase.App.Figure, '-regexp', 'Tag', '^ConfigField_')), 89);
        end
        function testExactDefaultsAndFutureValuesSurviveFiltering(testCase)
            c = testCase.App.Session.Config;
            c.highRes.segmentationFcn = @(x) x;
            c.future = struct('emptyStruct', struct(), 'list', {{}}, 'mode', 'future-v9');
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Config');
            controller = testCase.App.workspaceController('Config');
            testCase.assertTrue(ismethod(controller, 'draftConfig'));
            testCase.verifyEqual(controller.draftConfig(), c);
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'), '/unapplied-output');
            controller.setProfile('advanced');
            search = findobj(testCase.App.Figure, 'Tag', 'ConfigSearch');
            testCase.type(search, 'maximum nucleus');
            testCase.verifyNotEmpty(findobj(testCase.App.Figure, 'Tag', 'ConfigField_highRes_maxNucleusArea_px'));
            testCase.verifyEmpty(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'));
            expected = c; expected.outputRoot = '/unapplied-output';
            testCase.verifyEqual(controller.draftConfig(), expected);
            testCase.App.navigateTo('Overview');
            testCase.App.navigateTo('Config');
            testCase.verifyEqual(controller.draftConfig(), expected);
            testCase.verifyEqual(testCase.App.Session.Config, c);
        end
        function testHiddenInvalidDraftCannotApply(testCase)
            c = testCase.App.Session.Config; c.datasetRoot = testCase.GuiRoot;
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Config');
            controller = testCase.App.workspaceController('Config');
            testCase.assertTrue(ismethod(controller, 'setProfile'));
            controller.setProfile('advanced');
            field = findobj(testCase.App.Figure, 'Tag', 'ConfigField_lowRes_maxCellArea_px');
            field.Value = 1; field.ValueChangedFcn(field, []);
            controller.setProfile('essential');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigApply'));
            testCase.verifyEqual(testCase.App.Session.Config, c);
            testCase.verifyEqual(controller.draftConfig().lowRes.maxCellArea_px, 1);
            detail = findobj(testCase.App.Figure, 'Tag', 'ConfigMessage');
            testCase.verifySubstring(strjoin(string(detail.Value)), 'maxCellArea_px');
        end
        function testResetReloadConfirmationRetainsOrReplacesDraft(testCase)
            testCase.App.navigateTo('Config');
            controller = testCase.App.workspaceController('Config');
            testCase.assertTrue(isprop(controller, 'ConfirmDiscardFcn'));
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'), '/draft');
            controller.ConfirmDiscardFcn = @(~, ~) false;
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigReset'));
            testCase.verifyEqual(controller.draftConfig().outputRoot, '/draft');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigReload'));
            testCase.verifyEqual(controller.draftConfig().outputRoot, '/draft');
            controller.ConfirmDiscardFcn = @(~, ~) true;
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'ConfigReset'));
            testCase.verifyEqual(controller.draftConfig(), testCase.App.Gateway.getDefaultConfig());
        end
        function testNewClearsAllPresentationAndPreservesDraft(testCase)
            s = testCase.App.Session;
            original = s.Config;
            s.bindLoadedRun(struct('status', 'completed', 'outputRoot', '/old-run', ...
                'config', original, 'mainTable', table(7), 'dataset', struct('root', '/old-data')));
            s.StatsResults = struct('old', 1); s.CancelRequested = true;
            testCase.App.navigateTo('Config');
            controller = testCase.App.workspaceController('Config');
            testCase.assertTrue(ismethod(controller, 'draftConfig'));
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'), '/unapplied');
            testCase.App.navigateTo('Overview');
            testCase.press(findobj(testCase.App.Figure, 'Tag', 'NewAnalysisButton'));
            testCase.verifyEqual(s.Config, original);
            testCase.verifyEqual(controller.draftConfig().outputRoot, '/unapplied');
            testCase.verifyEmpty(s.MainTable); testCase.verifyEmpty(s.Dataset);
            testCase.verifyEmpty(fieldnames(s.LoadedRun)); testCase.verifyEmpty(fieldnames(s.StatsResults));
            testCase.verifyEqual(s.OutputRoot, ""); testCase.verifyEqual(s.DatasetRoot, "");
            testCase.verifyEqual(s.RunStatus, "idle"); testCase.verifyFalse(s.CancelRequested);
        end
        function testCancelledFailedAndRunningOpenRemainAtomic(testCase)
            controller = testCase.App.workspaceController('Overview');
            testCase.assertNotEmpty(controller);
            testCase.FocusedOwners = {};
            controller.RestoreOwnerFocusFcn = @(owner) testCase.recordOwnerFocus(owner);
            s = testCase.App.Session;
            old = struct('status', 'completed', 'outputRoot', '/old', 'mainTable', table(9));
            s.bindLoadedRun(old);
            controller.ChooseRunFolderFcn = @() 0;
            controller.openCompletedRun();
            testCase.verifyEqual(s.LoadedRun, old);
            testCase.verifyNumElements(testCase.FocusedOwners, 1);
            testCase.verifyEqual(testCase.FocusedOwners{1}, testCase.App.Figure);
            controller.ChooseRunFolderFcn = @() fullfile(testCase.GuiRoot, 'missing-output');
            controller.openCompletedRun();
            testCase.verifyEqual(s.LoadedRun, old);
            testCase.verifyNumElements(testCase.FocusedOwners, 2);
            testCase.verifyEqual(testCase.FocusedOwners{2}, testCase.App.Figure);
            s.RunStatus = "running";
            controller.ChooseRunFolderFcn = @() error('test:UnexpectedChooser', 'Must not open');
            controller.openCompletedRun(); controller.newAnalysis();
            testCase.verifyEqual(s.LoadedRun, old); testCase.verifyEqual(s.RunStatus, "running");
            testCase.verifyNumElements(testCase.FocusedOwners, 2);
        end
        function testCloseDuringNativeChooserDoesNotTouchDeletedUi(testCase)
            controller = testCase.App.workspaceController('Overview');
            testCase.assertNotEmpty(controller);
            controller.RestoreOwnerFocusFcn = @(~) error( ...
                'testGuidedPrepare:UnexpectedClosedOwnerFocus', ...
                'Focus must not be restored after the owner is closed.');
            controller.ChooseRunFolderFcn = @() testCase.closeDuringChooser(controller);
            controller.openCompletedRun();
            testCase.verifyFalse(isvalid(testCase.App.Figure));
            testCase.verifyEmpty(fieldnames(testCase.App.Session.LoadedRun));
        end
        function testAuthoritativeReviewAndStaleDraftBlockRun(testCase)
            root = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(root), 'Original low-resolution fixture is unavailable.');
            c = testCase.App.Session.Config; c.datasetRoot = root;
            c.lowRes.segmentationMethod = 'classical';
            testCase.App.Session.Config = c;
            testCase.App.navigateTo('Review');
            button = findobj(testCase.App.Figure, 'Tag', 'PrepareReviewButton');
            testCase.assertNotEmpty(button); testCase.press(button);
            runButton = findobj(testCase.App.Figure, 'Tag', 'PrepareRunButton');
            testCase.verifyEqual(char(runButton.Enable), 'on');
            text = strjoin(string(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewSummary').Value));
            for term = ["48", "lowres", "classical", "cell", "donor", "animal", "Lifetime", "Output", "Scale"]
                testCase.verifySubstring(text, term);
            end
            testCase.verifyEqual(testCase.App.Session.Config, c);
            testCase.App.navigateTo('Config');
            testCase.type(findobj(testCase.App.Figure, 'Tag', 'ConfigField_outputRoot'), '/changed');
            testCase.App.navigateTo('Review');
            testCase.verifyEqual(char(runButton.Enable), 'off');
            testCase.press(button);
            testCase.verifyEqual(char(runButton.Enable), 'off');
            testCase.verifySubstring(strjoin(string(findobj(testCase.App.Figure, 'Tag', 'PrepareReviewSummary').Value)), 'Apply');
        end
    end
    methods (Access = private)
        function recordOwnerFocus(testCase, owner)
            testCase.FocusedOwners{end + 1} = owner;
        end

        function result = closeDuringChooser(testCase, controller)
            controller.openCompletedRun(); % reentrant click must be ignored
            close(testCase.App.Figure);
            result = testCase.GuiRoot;
        end
    end
    methods (Static, Access = private)
        function closeFigure(f)
            if isvalid(f), close(f); end
        end
    end
end
