classdef testGuidedRun < matlab.uitest.TestCase
    %TESTGUIDEDRUN Run-page presentation and deterministic GUI-boundary tests.
    %   Tests that use ControlledBatchRunService are explicitly simulated
    %   GUI interleavings; real CLI cancellation and manifest tests remain
    %   in testBatchRunServiceConsistency.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
        Parent
        Session
        Service
        DatasetRoot
        Tab
        HiddenPresentationBefore
        HiddenPresentationAfterProgress
        CancellationPresentationWhileRunning
        DependencyFolderChooserInvoked (1,1) logical = false
    end

    methods (TestClassSetup)
        function addGuiPaths(testCase)
            addpath(testCase.GuiRoot, fullfile(testCase.GuiRoot, 'tests', 'helpers'));
        end
    end

    methods (TestMethodSetup)
        function createRunHarness(testCase)
            testCase.Figure = uifigure('Visible', 'on', 'Position', [0 0 900 640]);
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(testCase.Figure));
            % Direct-controller harnesses do not receive App's layout-managed
            % workspace panel, so give the calm toolbar its real visible width
            % for matlab.uitest gestures (including the fourth log control).
            testCase.Parent = uipanel(testCase.Figure, 'BorderType', 'none', ...
                'Position', [1 1 900 640]);
            testCase.DatasetRoot = tempname;
            mkdir(testCase.DatasetRoot);
            rootToDelete = testCase.DatasetRoot;
            testCase.addTeardown(@() rmdir(rootToDelete, 's'));

            config = struct('datasetRoot', testCase.DatasetRoot, ...
                'outputRoot', fullfile(testCase.DatasetRoot, 'output'));
            testCase.Session = flimgui.model.RunSession();
            testCase.Session.Config = config;
            testCase.Session.bindPreflight(struct('ok', true), testCase.DatasetRoot, config);
            testCase.Service = ControlledBatchRunService(testCase.Session);
            testCase.Tab = flimgui.view.tabs.BatchRunTab( ...
                testCase.Parent, testCase.Service, testCase.Session);
        end
    end

    methods (Test)
        function testRunControlsExposeStableTagsAndLogStartsCollapsed(testCase)
            % Break caught: the dense legacy Run page made the log permanently
            % visible and exposed no stable controls for the actual Run journey.
            startButton = findobj(testCase.Figure, 'Tag', 'RunStartButton');
            cancelButton = findobj(testCase.Figure, 'Tag', 'RunCancelButton');
            logToggle = findobj(testCase.Figure, 'Tag', 'RunLogToggle');

            testCase.assertNumElements(startButton, 1);
            testCase.assertNumElements(cancelButton, 1);
            testCase.assertNumElements(logToggle, 1);
            testCase.verifyEqual(char(cancelButton.Enable), 'off');
            testCase.verifySubstring(lower(logToggle.Text), 'show');
            logContainer = findobj(testCase.Figure, 'Tag', 'RunLogContainer');
            testCase.assertNumElements(logContainer, 1);
            testCase.verifyEqual(char(logContainer.Visible), 'off');
            testCase.assertNumElements(findobj(testCase.Figure, 'Tag', 'RunStageLabel'), 1);
            testCase.assertNumElements(findobj(testCase.Figure, 'Tag', 'RunSampleProgressLabel'), 1);
            testCase.assertNumElements(findobj(testCase.Figure, 'Tag', 'RunStatusChip'), 1);
        end

        function testRunGaugeUsesFiveWholePercentageTicks(testCase)
            % Break caught: auto-generated labels crowd the compact Run page
            % and obscure the percentage meaning of the count-based gauge.
            gauge = findobj(testCase.Figure, 'Type', 'uilineargauge');

            testCase.assertNumElements(gauge, 1);
            testCase.verifyEqual(gauge.Limits, [0 1]);
            testCase.verifyEqual(gauge.MajorTicks, [0 0.25 0.5 0.75 1]);
            testCase.verifyEqual(string(gauge.MajorTickLabels), ...
                ["0%" "25%" "50%" "75%" "100%"]);
            testCase.verifyEmpty(gauge.MinorTicks);
        end

        function testRunLogToggleGestureExpandsAndCollapses(testCase)
            % A real UI gesture (not just the callback) must expose the
            % bounded log and return the calm page to its collapsed default.
            logToggle = testCase.runLogToggle();
            logContainer = findobj(testCase.Figure, 'Tag', 'RunLogContainer');

            testCase.press(logToggle);
            drawnow;
            testCase.verifyEqual(char(logContainer.Visible), 'on');
            testCase.verifySubstring(lower(logToggle.Text), 'hide');

            testCase.press(logToggle);
            drawnow;
            testCase.verifyEqual(char(logContainer.Visible), 'off');
            testCase.verifySubstring(lower(logToggle.Text), 'show');
        end

        function testSimulatedDuplicateStartInvokesBackendOnlyOnce(testCase)
            % Simulation boundary: a synchronous service callback attempts a
            % second real Run-control callback while the first is active.
            startButton = testCase.runStartButton();
            cancelButton = testCase.runCancelButton();
            testCase.Service.DuringRunFcn = @() testGuidedRun.invokeButton(startButton);

            testCase.press(startButton);

            testCase.verifyEqual(testCase.Service.RunCount, 1);
            testCase.verifyEqual(testCase.Session.RunStatus, "completed");
            testCase.verifyEqual(char(startButton.Enable), 'on');
            testCase.verifyEqual(char(cancelButton.Enable), 'off');
        end

        function testRunPresentationDefersReadinessRefreshUntilReactivated(testCase)
            % Break caught: a hidden Run page used to keep writing controls
            % for every session change instead of consuming one active-only
            % refresh when the workspace becomes visible again.
            startButton = testCase.runStartButton();
            testCase.verifyEqual(char(startButton.Enable), 'on');

            testCase.Tab.deactivatePresentation();
            testCase.Session.ConfigDraftDirty = true;
            testCase.Session.notifyStateChanged();
            testCase.verifyEqual(char(startButton.Enable), 'on');

            testCase.Tab.activatePresentation();
            testCase.verifyEqual(char(startButton.Enable), 'off');
        end

        function testRunPresentationResetsForNewAndLoadedRunBoundaries(testCase)
            % Overview's New/Open paths call these session boundaries while
            % Run is hidden. A previous local failure must not survive into a
            % new analysis or a newly bound completed run.
            startButton = testCase.runStartButton();
            testCase.Service.FailureIdentifier = 'testGuidedRun:SimulatedAdapterFailure';
            testCase.Service.FailureMessage = 'Synthetic stale failure.';
            testCase.press(startButton);
            testCase.verifySubstring(testCase.runPresentation().Stage, 'Failed');

            testCase.Tab.deactivatePresentation();
            testCase.Session.beginNewAnalysis();
            testCase.Tab.activatePresentation();
            reset = testCase.runPresentation();
            testCase.verifyEqual(reset.Stage, "Stage: Waiting for a reviewed run");
            testCase.verifyEqual(reset.Sample, "Sample: no samples started");
            testCase.verifyEqual(reset.GaugeValue, 0);
            testCase.verifySubstring(reset.Status, 'Ready after Review.');

            outputRoot = fullfile(testCase.DatasetRoot, 'opened-run-C');
            testCase.Tab.deactivatePresentation();
            testCase.Session.bindLoadedRun(struct('status', 'completed', ...
                'outputRoot', outputRoot, ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table()));
            testCase.Tab.activatePresentation();
            opened = testCase.runPresentation();
            testCase.verifyEqual(opened.Stage, "Stage: Completed");
            testCase.verifySubstring(opened.Sample, 'completed run loaded');
            testCase.verifyEqual(opened.GaugeValue, 1);
            testCase.verifySubstring(opened.Status, outputRoot);
        end

        function testSimulatedHiddenRunDefersProgressAndTerminalUntilActivation(testCase)
            % Simulation boundary: the service keeps emitting progress and
            % completes after Run is hidden. Model logging and the service
            % continue, but hidden controls must remain unchanged.
            startButton = testCase.runStartButton();
            testCase.Service.EmitPostCallbackProgress = true;
            testCase.Service.DuringRunFcn = @() testCase.captureThenHideRunPresentation();
            testCase.Service.AfterPostCallbackProgressFcn = @() testCase.captureHiddenProgress();

            testCase.press(startButton);

            testCase.verifyEqual(testCase.HiddenPresentationAfterProgress, ...
                testCase.HiddenPresentationBefore);
            testCase.verifyEqual(testCase.runPresentation(), testCase.HiddenPresentationBefore);
            testCase.Tab.activatePresentation();
            completed = testCase.runPresentation();
            testCase.verifyEqual(completed.Stage, "Stage: Completed");
            testCase.verifySubstring(completed.Sample, 'completed run loaded');
            testCase.verifyEqual(completed.GaugeValue, 1);
            testCase.verifySubstring(completed.Status, 'Done. Output:');
        end

        function testSimulatedCancellationPresentationIsStableAndIdempotent(testCase)
            % Simulation boundary: Cancel is invoked twice, then progress
            % arrives while hidden and Run is reactivated before completion.
            % This is UI presentation coverage, not a CLI cancellation claim.
            startButton = testCase.runStartButton();
            cancelButton = testCase.runCancelButton();
            testCase.Service.EmitPostCallbackProgress = true;
            testCase.Service.DuringRunFcn = @() ...
                testCase.requestCancellationThenHide(cancelButton);
            testCase.Service.AfterPostCallbackProgressFcn = @() ...
                testCase.captureReactivatedCancellationPresentation();

            testCase.press(startButton);

            requested = testCase.CancellationPresentationWhileRunning;
            testCase.verifyEqual(requested.Stage, "Stage: Cancellation requested");
            testCase.verifySubstring(requested.Status, 'Cancel requested');
            testCase.verifyEqual(requested.CancelEnable, "off");
            messages = string({testCase.Session.LogEntries.message});
            testCase.verifyEqual(sum(contains(messages, ...
                'Cancel requested; finishing the current sample checkpoint.')), 1);
            testCase.verifyEqual(testCase.Session.RunStatus, "cancelled");
            testCase.verifyEqual(testCase.runPresentation().CancelEnable, "off");
        end

        function testSimulatedCancellationRetainsLastKnownProgressGauge(testCase)
            % Break caught: terminal cancellation used to replace a partial
            % sample count with a misleading full-progress gauge.
            startButton = testCase.runStartButton();
            cancelButton = testCase.runCancelButton();
            testCase.Service.DuringRunFcn = @() testGuidedRun.invokeButton(cancelButton);

            testCase.press(startButton);

            terminal = testCase.runPresentation();
            testCase.verifyEqual(terminal.Stage, "Stage: Cancelled at a safe checkpoint");
            testCase.verifyEqual(terminal.GaugeLimits, [0 2]);
            testCase.verifyEqual(terminal.GaugeValue, 1);
            gauge = findobj(testCase.Figure, 'Type', 'uilineargauge');
            testCase.verifyEqual(gauge.MajorTicks, [0 0.5 1 1.5 2]);
            testCase.verifyEqual(string(gauge.MajorTickLabels), ...
                ["0%" "25%" "50%" "75%" "100%"]);
            testCase.verifyEmpty(gauge.MinorTicks);
        end

        function testOpenedCancelledRunUsesNeutralGauge(testCase)
            % An opened cancelled result has no live progress event to trust;
            % it must not inherit or imply a completed sample count.
            outputRoot = fullfile(testCase.DatasetRoot, 'opened-cancelled-run');
            testCase.Session.bindLoadedRun(struct('status', 'cancelled', ...
                'cancelled', true, 'outputRoot', outputRoot, ...
                'manifest', struct('status', 'cancelled', 'artifacts', struct([])), ...
                'mainTable', table()));

            opened = testCase.runPresentation();
            testCase.verifyEqual(opened.Stage, "Stage: Cancelled at a safe checkpoint");
            testCase.verifyEqual(opened.Sample, "Sample: progress unavailable for cancelled run");
            testCase.verifyEqual(opened.GaugeLimits, [0 1]);
            testCase.verifyEqual(opened.GaugeValue, 0);
        end

        function testSimulatedCancelReachesCooperativeServiceAndRecoversControls(testCase)
            % Simulation boundary: the fake service returns only after the
            % real Cancel control has set RunSession.CancelRequested.
            startButton = testCase.runStartButton();
            cancelButton = testCase.runCancelButton();
            % Invoke the actual Cancel control callback from the synchronous
            % fake interleaving. Nested matlab.uitest gestures are a driver
            % warning, not a user-visible callback path.
            testCase.Service.DuringRunFcn = @() testGuidedRun.invokeButton(cancelButton);

            testCase.press(startButton);

            testCase.verifyTrue(testCase.Service.ObservedCancelRequested);
            testCase.verifyEqual(testCase.Session.RunStatus, "cancelled");
            testCase.verifyEqual(char(startButton.Enable), 'on');
            testCase.verifyEqual(char(cancelButton.Enable), 'off');
            testCase.verifyTrue(testGuidedRun.logContains(testCase.Session, 'Cancel requested'));
        end

        function testSimulatedFailureRemainsVisibleAfterLogExpansionAndLaterRecovery(testCase)
            % Simulation boundary: an adapter failure must leave its error in
            % the bounded log while a later valid Run can recover the page.
            startButton = testCase.runStartButton();
            logToggle = testCase.runLogToggle();
            testCase.Service.FailureIdentifier = 'testGuidedRun:SimulatedAdapterFailure';
            testCase.Service.FailureMessage = 'Synthetic adapter unavailable.';

            testCase.press(startButton);

            testCase.verifyEqual(testCase.Session.RunStatus, "failed");
            testCase.press(logToggle);
            drawnow;
            logContainer = findobj(testCase.Figure, 'Tag', 'RunLogContainer');
            logText = findobj(logContainer, 'Type', 'uitextarea');
            testCase.verifyEqual(char(logContainer.Visible), 'on');
            testCase.verifyTrue(contains(strjoin(string(logText.Value)), ...
                'Synthetic adapter unavailable.'));

            testCase.Service.FailureIdentifier = '';
            testCase.press(startButton);

            testCase.verifyEqual(testCase.Session.RunStatus, "completed");
            testCase.verifyEqual(testCase.Service.RunCount, 2);
            testCase.verifyTrue(contains(strjoin(string(logText.Value)), ...
                'Synthetic adapter unavailable.'));
        end

        function testSimulatedFailedResultDoesNotReplaceOldCanonicalRun(testCase)
            % Simulation boundary: a service must never make a non-completed,
            % non-cancelled result look like a new canonical success.
            oldRoot = fullfile(testCase.DatasetRoot, 'old-canonical-run');
            oldResult = struct('status', 'completed', 'outputRoot', oldRoot, ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table(9, 'VariableNames', {'OldMetric'}));
            testCase.Session.bindLoadedRun(oldResult);
            oldTable = testCase.Session.MainTable;
            testCase.Session.bindPreflight(struct('ok', true), ...
                testCase.Session.Config.datasetRoot, testCase.Session.Config);
            testCase.Service.Outcome = 'failed';

            testCase.press(testCase.runStartButton());

            testCase.verifyEqual(testCase.Session.RunStatus, "failed");
            testCase.verifyEqual(testCase.Session.OutputRoot, string(oldRoot));
            testCase.verifyEqual(testCase.Session.MainTable, oldTable);
            testCase.verifyTrue(testCase.Session.ResultsStale);
            testCase.verifyTrue(testGuidedRun.logContains(testCase.Session, ...
                'unexpected terminal status'));
        end

        function testSimulatedCloseDuringRunUsesTeardownAndRetainsTerminalState(testCase)
            % Simulation boundary: the close request happens while the fake
            % service is active, then its synchronous return reaches model
            % state without touching deleted components.
            testCase.Figure.CloseRequestFcn = @(~,~) testCase.closeDuringRun();
            startButton = testCase.runStartButton();
            testCase.Service.DuringRunFcn = @() close(testCase.Figure);

            lastwarn('');
            testCase.press(startButton);
            [warningText, warningId] = lastwarn;

            testCase.verifyFalse(isvalid(testCase.Figure));
            testCase.verifyFalse(testCase.Session.PresentationNotificationsActive);
            testCase.verifyTrue(testCase.Service.ObservedCancelRequested);
            testCase.verifyEqual(testCase.Session.RunStatus, "cancelled");
            testCase.verifyEmpty(warningText);
            testCase.verifyEmpty(warningId);
        end

        function testRunSecondaryOpenDelegatesToGuardedOverview(testCase)
            % Break caught: the old Batch page independently opened a native
            % folder chooser, so repeated clicks and close-after-chooser could
            % write to deleted Run controls.
            app = launchFlimGui();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            app.navigateTo('Batch Run');
            openButton = findobj(app.Figure, 'Tag', 'RunOpenCompletedButton');
            testCase.assertNumElements(openButton, 1);
            testCase.press(openButton);

            % The callback must request Overview rather than construct a
            % second chooser/loader path in the Run controller.
            testCase.verifyEqual(app.activeWorkspace(), 'Overview');
            testCase.verifyEmpty(findobj(app.Figure, 'Text', 'Load Previous Run...'));
        end

        function testParsedConflictStillAllowsAdvancedSearchAndBlocksApply(testCase)
            % Break caught: a valid hidden draft conflict used to block the
            % only profile/search path by which the researcher could repair it.
            app = launchFlimGui();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            config = app.Session.Config;
            config.datasetRoot = testCase.GuiRoot;
            app.Session.Config = config;
            app.navigateTo('Advanced settings');
            draftField = findobj(app.Figure, 'Tag', 'ConfigField_segmentationDependencyDir');
            testCase.assertNumElements(draftField, 1);
            draftFolder = fullfile(testCase.GuiRoot, 'tests');
            testCase.type(draftField, draftFolder);

            dependencyService = flimgui.controller.DependencyCheckService(app.Gateway, app.Session);
            dependencyService.setSegmentationDependencyDir(testCase.GuiRoot);
            selector = findobj(app.Figure, 'Tag', 'PrepareContextDropdown');
            testCase.choose(selector, 'Essential settings');
            testCase.assertEqual(selector.Value, 'Essential settings');

            testCase.choose(selector, 'Advanced settings');
            search = findobj(app.Figure, 'Tag', 'ConfigSearch');
            testCase.type(search, 'segmentation dependency');
            testCase.assertNumElements(findobj(app.Figure, ...
                'Tag', 'ConfigField_segmentationDependencyDir'), 1);
            testCase.press(findobj(app.Figure, 'Tag', 'ConfigApply'));

            testCase.verifyEqual(app.Session.Config.segmentationDependencyDir, testCase.GuiRoot);
            message = strjoin(string(findobj(app.Figure, 'Tag', 'ConfigMessage').Value));
            testCase.verifySubstring(lower(message), 'conflict');
            testCase.verifyEqual(app.workspaceController('Config').draftConfig().segmentationDependencyDir, ...
                draftFolder);
        end

        function testSyntheticCorruptOpenPreservesOldRunAndRecoversWithValidRun(testCase)
            % Synthetic corrupt-result simulation at the real loader boundary.
            % It does not alter raw inputs or certify storage corruption in a
            % physical installation.
            app = launchFlimGui();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            scratch = tempname;
            mkdir(scratch);
            scratchToDelete = scratch;
            testCase.addTeardown(@() rmdir(scratchToDelete, 's'));
            oldRoot = fullfile(scratch, 'run-A');
            mkdir(oldRoot);
            oldResult = struct('status', 'completed', 'outputRoot', oldRoot, ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table(1, 'VariableNames', {'OldMetric'}));
            app.Session.bindLoadedRun(oldResult);
            oldMainTable = app.Session.MainTable;

            corruptRoot = fullfile(scratch, 'run-B-invalid-json');
            mkdir(corruptRoot);
            testGuidedRun.writeText(fullfile(corruptRoot, 'RunManifest.json'), '{not-json');
            unsupportedRoot = fullfile(scratch, 'run-B-unsupported-schema');
            mkdir(unsupportedRoot);
            testGuidedRun.writeJson(fullfile(unsupportedRoot, 'RunManifest.json'), ...
                struct('schemaVersion', 99, 'status', 'completed', 'artifacts', struct([])));
            missingVariableRoot = fullfile(scratch, 'run-B-missing-variable');
            mkdir(missingVariableRoot);
            DifferentVariable = table(2, 'VariableNames', {'WrongMetric'}); %#ok<NASGU>
            save(fullfile(missingVariableRoot, 'MainTable.mat'), 'DifferentVariable');
            badArtifact = struct('id', 'mainTable', 'file', 'MainTable.mat', ...
                'variable', 'MainTable', 'required', true, 'state', 'completed');
            testGuidedRun.writeJson(fullfile(missingVariableRoot, 'RunManifest.json'), ...
                struct('schemaVersion', 3, 'status', 'completed', 'artifacts', badArtifact));

            overview = app.workspaceController('Overview');
            openButton = findobj(app.Figure, 'Tag', 'OpenCompletedRunButton');
            for outputRoot = {corruptRoot, unsupportedRoot, missingVariableRoot}
                overview.ChooseRunFolderFcn = @() outputRoot{1};
                testCase.press(openButton);
                testCase.verifyEqual(app.Session.OutputRoot, string(oldRoot));
                testCase.verifyEqual(app.Session.MainTable, oldMainTable);
                testCase.verifyEqual(app.Session.RunStatus, "completed");
            end

            validRoot = fullfile(scratch, 'run-C-valid');
            mkdir(validRoot);
            MainTable = table(3, 'VariableNames', {'RecoveredMetric'}); %#ok<NASGU>
            save(fullfile(validRoot, 'MainTable.mat'), 'MainTable');
            validArtifact = struct('id', 'mainTable', 'file', 'MainTable.mat', ...
                'variable', 'MainTable', 'required', true, 'state', 'completed');
            testGuidedRun.writeJson(fullfile(validRoot, 'RunManifest.json'), ...
                struct('schemaVersion', 3, 'status', 'completed', 'artifacts', validArtifact));
            overview.ChooseRunFolderFcn = @() validRoot;
            testCase.press(openButton);

            testCase.verifyEqual(app.Session.OutputRoot, string(validRoot));
            testCase.verifyEqual(app.Session.MainTable, MainTable);
            testCase.verifyEqual(app.Session.RunStatus, "completed");
            testCase.verifyTrue(testGuidedRun.logContains(app.Session, 'Open completed run failed'));
        end

        function testConfiguredMissingModelBoundaryFailsClosedOnRunPage(testCase)
            % Configured-missing-folder simulation at the real gateway/run
            % boundary. This is not missing-installation certification.
            [figureHandle, session, startButton, cancelButton, scratch] = ...
                testCase.realRunHarness();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(figureHandle));
            scratchToDelete = scratch;
            testCase.addTeardown(@() rmdir(scratchToDelete, 's'));
            config = session.Config;
            config.resolutionMode = 'highres';
            config.highRes.segmentationMethod = 'ai';
            config.segmentationDependencyDir = fullfile(scratch, 'missing-model-folder');
            config.outputRoot = fullfile(scratch, 'would-be-output');
            session.Config = config;
            session.bindPreflight(struct('ok', true), config.datasetRoot, config);

            testCase.press(startButton);

            testCase.verifyEqual(session.RunStatus, "failed");
            testCase.verifyEqual(char(startButton.Enable), 'on');
            testCase.verifyEqual(char(cancelButton.Enable), 'off');
            testCase.verifyTrue(testGuidedRun.logContains(session, ...
                'config.segmentationDependencyDir does not exist'));
            testCase.verifyFalse(isfile(fullfile(config.outputRoot, 'RunManifest.json')));
        end

        function testRegularFileOutputBoundaryFailsWithoutReplacingOldRun(testCase)
            % Regular-file output simulation at the real IO boundary. It does
            % not change OS permissions and is not a permission-denial claim.
            [figureHandle, session, startButton, cancelButton, scratch] = ...
                testCase.realRunHarness();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(figureHandle));
            scratchToDelete = scratch;
            testCase.addTeardown(@() rmdir(scratchToDelete, 's'));
            oldResult = struct('status', 'completed', 'outputRoot', ...
                fullfile(scratch, 'old-canonical-run'), ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table(11, 'VariableNames', {'OldMetric'}));
            session.bindLoadedRun(oldResult);
            oldMainTable = session.MainTable;
            outputFile = fullfile(scratch, 'output-is-a-file');
            testGuidedRun.writeText(outputFile, 'not a folder');
            config = session.Config;
            config.outputRoot = outputFile;
            config.resolutionMode = 'lowres';
            config.lowRes.segmentationMethod = 'classical';
            session.Config = config;
            session.bindPreflight(struct('ok', true), config.datasetRoot, config);

            testCase.press(startButton);

            testCase.verifyEqual(session.RunStatus, "failed");
            testCase.verifyEqual(session.OutputRoot, string(oldResult.outputRoot));
            testCase.verifyEqual(session.MainTable, oldMainTable);
            testCase.verifyTrue(session.ResultsStale);
            testCase.verifyEqual(char(startButton.Enable), 'on');
            testCase.verifyEqual(char(cancelButton.Enable), 'off');
            testCase.verifyTrue(testGuidedRun.logContains(session, ...
                'already exists as a file'));
        end

        function testNewRunAndSuccessfulRecoveryClearOnlyResolvedShellIssue(testCase)
            % Break caught: the compact shell retained an old load/run error
            % forever, even after a genuinely new run or valid loaded result.
            app = launchFlimGui();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            shellStatus = findobj(app.Figure, 'Tag', 'GuidedWorkspaceStatus');
            testCase.assertNumElements(shellStatus, 1);
            testCase.assertTrue(ismethod(app.Session, 'beginRunAttempt'));

            app.Session.log('error', 'Synthetic old load rejection.');
            testCase.verifySubstring(shellStatus.Text, 'Latest presentation error');
            testCase.verifySubstring(shellStatus.Tooltip, 'Synthetic old load rejection.');

            app.Session.beginRunAttempt();
            testCase.verifySubstring(shellStatus.Text, 'CLI running');
            testCase.verifyFalse(contains(shellStatus.Tooltip, 'Synthetic old load rejection.'));

            app.Session.bindLoadedRun(struct('status', 'completed', ...
                'outputRoot', fullfile(testCase.DatasetRoot, 'recovered-run'), ...
                'manifest', struct('status', 'completed', 'artifacts', struct([])), ...
                'mainTable', table()));
            testCase.verifySubstring(shellStatus.Text, 'CLI result loaded');
            testCase.verifyFalse(contains(shellStatus.Tooltip, 'Synthetic old load rejection.'));
        end

        function testLaterInfoDoesNotClearCurrentRunErrorFromShell(testCase)
            app = launchFlimGui();
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(app.Figure));
            app.Figure.Visible = 'off';
            shellStatus = findobj(app.Figure, 'Tag', 'GuidedWorkspaceStatus');
            testCase.assertNumElements(shellStatus, 1);

            app.Session.RunStatus = "failed";
            app.Session.log('error', 'Synthetic current run failure.');
            app.Session.log('info', 'Later informational progress message.');

            testCase.verifySubstring(shellStatus.Text, 'Latest presentation error');
            testCase.verifySubstring(shellStatus.Tooltip, 'Synthetic current run failure.');
        end

        function testSimulatedCellposeProbeAfterCloseDoesNotTouchDeletedUi(testCase)
            % Simulation only: this does not certify an absent Cellpose
            % installation. It checks the post-close UI boundary.
            service = ControlledDependencyCheckService();
            parent = uipanel(testCase.Figure, 'BorderType', 'none');
            flimgui.view.tabs.DependenciesTab(parent, service, testCase.Session); %#ok<NASGU>
            probeButton = findobj(parent, 'Tag', 'DependenciesTestCellposeButton');
            testCase.assertNumElements(probeButton, 1);
            service.DuringCellposeFcn = @() testCase.closeDependencyHarness();

            lastwarn('');
            probeButton.ButtonPushedFcn(probeButton, []);
            [warningText, warningId] = lastwarn;

            testCase.verifyFalse(isvalid(testCase.Figure));
            testCase.verifyEqual(service.TestCellposeCount, 1);
            testCase.verifyEmpty(warningText);
            testCase.verifyEmpty(warningId);
        end

        function testSimulatedSegmentationChooserAfterCloseDoesNotApplyFolder(testCase)
            % Simulation only: the chooser return is controlled; no OS
            % permission or installed-model state is changed.
            service = ControlledDependencyCheckService();
            parent = uipanel(testCase.Figure, 'BorderType', 'none');
            tab = flimgui.view.tabs.DependenciesTab(parent, service, testCase.Session);
            testCase.assertTrue(isprop(tab, 'ChooseSegmentationFolderFcn'));
            tab.ChooseSegmentationFolderFcn = @() testCase.closeThenReturnFolder();
            browseButton = findobj(parent, 'Tag', 'DependenciesBrowseSegDepButton');
            testCase.assertNumElements(browseButton, 1);

            lastwarn('');
            browseButton.ButtonPushedFcn(browseButton, []);
            [warningText, warningId] = lastwarn;

            testCase.verifyFalse(isvalid(testCase.Figure));
            testCase.verifyEqual(service.SetFolderCount, 0);
            testCase.verifyEmpty(warningText);
            testCase.verifyEmpty(warningId);
        end

        function testSimulatedActiveRunDefersDependencyActionsAndDirectCallbacks(testCase)
            % Simulation only: the real busy-gateway boundary is covered by
            % testPrepareIntegrationFixes. This test ensures a direct callback
            % cannot bypass the visible active-run action lock.
            testCase.Session.RunStatus = "running";
            service = ControlledDependencyCheckService();
            parent = uipanel(testCase.Figure, 'BorderType', 'none');
            tab = flimgui.view.tabs.DependenciesTab(parent, service, testCase.Session);
            tab.ChooseSegmentationFolderFcn = @() testCase.recordDependencyFolderChoice();

            refreshButton = findobj(parent, 'Tag', 'DependenciesRefreshButton');
            cellposeButton = findobj(parent, 'Tag', 'DependenciesTestCellposeButton');
            browseButton = findobj(parent, 'Tag', 'DependenciesBrowseSegDepButton');
            statusTable = findobj(parent, 'Tag', 'DependenciesStatusTable');
            detail = findobj(parent, 'Tag', 'DependenciesSegmentationDetail');
            testCase.assertNumElements(refreshButton, 1);
            testCase.assertNumElements(cellposeButton, 1);
            testCase.assertNumElements(browseButton, 1);
            testCase.assertNumElements(statusTable, 1);
            testCase.assertNumElements(detail, 1);

            testCase.verifyEqual(service.CheckAllCount, 0);
            testCase.verifyEqual(statusTable.Data, ...
                {'Environment checks', 'DEFERRED', 'Checks deferred until run finishes.'});
            testCase.verifyEqual(detail.Text, 'Checks deferred until run finishes.');
            testCase.verifyEqual(string({refreshButton.Enable, cellposeButton.Enable, browseButton.Enable}), ...
                ["off" "off" "off"]);

            refreshButton.ButtonPushedFcn(refreshButton, []);
            cellposeButton.ButtonPushedFcn(cellposeButton, []);
            browseButton.ButtonPushedFcn(browseButton, []);
            testCase.verifyEqual(service.CheckAllCount, 0);
            testCase.verifyEqual(service.TestCellposeCount, 0);
            testCase.verifyEqual(service.SetFolderCount, 0);
            testCase.verifyFalse(testCase.DependencyFolderChooserInvoked);

            testCase.Session.RunStatus = "cancelled";
            testCase.Session.notifyStateChanged();
            testCase.verifyEqual(service.CheckAllCount, 1);
            testCase.verifyEqual(string({refreshButton.Enable, cellposeButton.Enable, browseButton.Enable}), ...
                ["on" "on" "on"]);
            testCase.verifyEqual(statusTable.Data{1, 1}, 'Synthetic Toolbox');
        end

        function testSimulatedUnavailableCapabilitiesShowActionableDetails(testCase)
            % Simulation only: the test overrides a capability record at the
            % GUI gateway boundary; it does not prove an installation is absent.
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'A compatible real backend is required for this boundary simulation.');
            baselineGateway = flimgui.controller.PipelineGateway(pipelineRoot);
            capabilities = baselineGateway.getCapabilities();
            capabilities.dependencies.toolboxes(1).available = false;
            capabilities.dependencies.integrations.cellposeClassAvailable = false;
            gateway = SimulatedCapabilityGateway(pipelineRoot, capabilities);
            session = flimgui.model.RunSession();
            config = gateway.getDefaultConfig();
            missingFolder = fullfile(tempname, 'simulated-missing-model-folder');
            config.segmentationDependencyDir = missingFolder;
            session.Config = config;

            figureHandle = uifigure('Visible', 'on');
            testCase.addTeardown(@() testGuidedRun.deleteIfValid(figureHandle));
            tab = flimgui.view.tabs.DependenciesTab(figureHandle, ...
                flimgui.controller.DependencyCheckService(gateway, session), session); %#ok<NASGU>
            statusTable = findobj(figureHandle, 'Tag', 'DependenciesStatusTable');
            dependencyDetail = findobj(figureHandle, 'Tag', 'DependenciesSegmentationDetail');
            testCase.assertNumElements(statusTable, 1);
            testCase.assertNumElements(dependencyDetail, 1);

            toolboxRows = statusTable.Data(strcmp(statusTable.Data(:, 1), ...
                capabilities.dependencies.toolboxes(1).name), :);
            cellposeRows = statusTable.Data(strcmp(statusTable.Data(:, 1), 'Cellpose (class)'), :);
            testCase.verifyEqual(toolboxRows{1, 2}, 'MISSING');
            testCase.verifySubstring(lower(toolboxRows{1, 3}), 'required');
            testCase.verifyEqual(cellposeRows{1, 2}, 'MISSING');
            testCase.verifySubstring(lower(cellposeRows{1, 3}), 'class');
            testCase.verifySubstring(dependencyDetail.Text, missingFolder);
            testCase.verifySubstring(lower(dependencyDetail.Text), 'classical');
            testCase.verifyEqual(session.Config, config);
        end
    end

    methods (Access = private)
        function button = runStartButton(testCase)
            button = findobj(testCase.Figure, 'Tag', 'RunStartButton');
            testCase.assertNumElements(button, 1);
        end

        function button = runCancelButton(testCase)
            button = findobj(testCase.Figure, 'Tag', 'RunCancelButton');
            testCase.assertNumElements(button, 1);
        end

        function button = runLogToggle(testCase)
            button = findobj(testCase.Figure, 'Tag', 'RunLogToggle');
            testCase.assertNumElements(button, 1);
        end

        function captureThenHideRunPresentation(testCase)
            testCase.HiddenPresentationBefore = testCase.runPresentation();
            testCase.Tab.deactivatePresentation();
        end

        function captureHiddenProgress(testCase)
            testCase.HiddenPresentationAfterProgress = testCase.runPresentation();
        end

        function requestCancellationThenHide(testCase, cancelButton)
            testGuidedRun.invokeButton(cancelButton);
            testGuidedRun.invokeButton(cancelButton);
            testCase.Tab.deactivatePresentation();
        end

        function captureReactivatedCancellationPresentation(testCase)
            testCase.Tab.activatePresentation();
            testCase.CancellationPresentationWhileRunning = testCase.runPresentation();
        end

        function snapshot = runPresentation(testCase)
            stage = findobj(testCase.Figure, 'Tag', 'RunStageLabel');
            sample = findobj(testCase.Figure, 'Tag', 'RunSampleProgressLabel');
            gauge = findobj(testCase.Figure, 'Type', 'uilineargauge');
            status = findobj(testCase.Figure, 'Tag', 'RunStatusChip');
            cancel = testCase.runCancelButton();
            testCase.assertNumElements(stage, 1);
            testCase.assertNumElements(sample, 1);
            testCase.assertNumElements(gauge, 1);
            testCase.assertNumElements(status, 1);
            snapshot = struct('Stage', string(stage.Text), 'Sample', string(sample.Text), ...
                'GaugeLimits', gauge.Limits, 'GaugeValue', gauge.Value, ...
                'Status', string(status.Text), 'CancelEnable', string(cancel.Enable));
        end

        function closeDuringRun(testCase)
            % Mirrors App.onClose ordering: detach listeners before deleting
            % UI, request cooperative cancellation while the backend unwinds.
            testCase.Session.deactivatePresentation();
            if testCase.Session.RunStatus == "running"
                testCase.Session.requestCancel();
                testCase.Session.log('warning', ...
                    'Window closed during a simulated active run.');
            end
            if isvalid(testCase.Figure)
                delete(testCase.Figure);
            end
        end

        function closeDependencyHarness(testCase)
            testCase.Session.deactivatePresentation();
            if isvalid(testCase.Figure)
                delete(testCase.Figure);
            end
        end

        function folder = closeThenReturnFolder(testCase)
            testCase.closeDependencyHarness();
            folder = testCase.DatasetRoot;
        end

        function folder = recordDependencyFolderChoice(testCase)
            testCase.DependencyFolderChooserInvoked = true;
            folder = 0;
        end

        function [figureHandle, session, startButton, cancelButton, scratch] = realRunHarness(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'A compatible real backend is required for this boundary test.');
            gateway = flimgui.controller.PipelineGateway(pipelineRoot);
            scratch = tempname;
            mkdir(scratch);
            config = gateway.getDefaultConfig();
            config.datasetRoot = scratch;
            session = flimgui.model.RunSession();
            session.Config = config;
            session.bindPreflight(struct('ok', true), scratch, config);
            figureHandle = uifigure('Visible', 'on', 'Position', [0 0 900 640]);
            panel = uipanel(figureHandle, 'BorderType', 'none', ...
                'Position', [1 1 900 640]);
            flimgui.view.tabs.BatchRunTab(panel, ...
                flimgui.controller.BatchRunService(gateway, session), session); %#ok<NASGU>
            startButton = findobj(figureHandle, 'Tag', 'RunStartButton');
            cancelButton = findobj(figureHandle, 'Tag', 'RunCancelButton');
            testCase.assertNumElements(startButton, 1);
            testCase.assertNumElements(cancelButton, 1);
        end
    end

    methods (Static, Access = private)
        function invokeButton(button)
            button.ButtonPushedFcn(button, []);
        end

        function found = logContains(session, text)
            found = any(contains(string({session.LogEntries.message}), text));
        end

        function writeJson(filePath, value)
            testGuidedRun.writeText(filePath, jsonencode(value));
        end

        function writeText(filePath, textValue)
            fileId = fopen(filePath, 'w');
            cleaner = onCleanup(@() fclose(fileId)); %#ok<NASGU>
            fwrite(fileId, textValue, 'char');
        end

        function deleteIfValid(component)
            if ~isempty(component) && isvalid(component)
                delete(component);
            end
        end
    end
end
