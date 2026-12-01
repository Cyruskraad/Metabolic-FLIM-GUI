classdef BatchRunTab < handle
    %BATCHRUNTAB Calm, guarded presentation for authoritative batch execution.
    %   Scientific execution remains BatchRunService -> PipelineGateway. This
    %   view owns only synchronous UI state, never timers or workers.

    properties
        %NAVIGATEFCN Optional shell route used by the secondary Open action.
        NavigateFcn = []
    end

    properties (Access = private)
        Parent
        BatchRunService
        Session
        Activation
        SessionListener = []
        OwnerListener = []

        Outer
        RunButton
        CancelButton
        OpenButton
        LogToggle
        ProgressBar
        StageLabel
        SampleProgressLabel
        Status
        LogContainer
        LogPanel

        RunInProgress (1,1) logical = false
        PresentationState = struct()
        ObservedRunAttemptRevision (1,1) double = -1
        ObservedBoundRunRevision (1,1) double = -1
    end

    methods
        function obj = BatchRunTab(parentTab, batchRunService, session, navigateFcn)
            if nargin >= 4
                obj.NavigateFcn = navigateFcn;
            end
            obj.Parent = parentTab;
            obj.BatchRunService = batchRunService;
            obj.Session = session;
            obj.Activation = flimgui.view.PresentationActivation();
            obj.buildUI();
            obj.PresentationState = obj.idlePresentation();
            obj.SessionListener = obj.Session.addPresentationListener('StateChanged', ...
                @(~,~) obj.onSessionChanged());
            obj.OwnerListener = addlistener(parentTab, 'ObjectBeingDestroyed', ...
                @(~,~) obj.releasePresentation());
            obj.refreshReadiness();
        end

        function activatePresentation(obj)
            %ACTIVATEPRESENTATION Consume one deferred read-only refresh.
            obj.Activation.activate();
            if ~isempty(obj.LogPanel) && isvalid(obj.LogPanel)
                obj.LogPanel.setPresentationActive(true);
            end
            obj.reconcilePresentation();
            obj.refreshReadiness();
        end

        function deactivatePresentation(obj)
            %DEACTIVATEPRESENTATION Leave model logging active, not UI work.
            obj.Activation.deactivate();
            if ~isempty(obj.LogPanel) && isvalid(obj.LogPanel)
                obj.LogPanel.setPresentationActive(false);
            end
        end

        function delete(obj)
            obj.releasePresentation();
            obj.deleteListener(obj.SessionListener);
            obj.deleteListener(obj.OwnerListener);
            obj.SessionListener = [];
            obj.OwnerListener = [];
        end
    end

    methods (Access = private)
        function buildUI(obj)
            theme = flimgui.view.AppTheme;
            obj.Outer = uigridlayout(obj.Parent, [6, 1]);
            obj.Outer.RowHeight = {40, 22, 22, 30, 34, 0};
            theme.applyPageDefaults(obj.Outer);

            toolbar = uigridlayout(obj.Outer, [1, 5]);
            toolbar.ColumnWidth = {170, 88, 212, 104, '1x'};
            toolbar.Layout.Row = 1;
            toolbar.Padding = theme.Spacing.NonePadding;
            toolbar.ColumnSpacing = theme.Spacing.ColTight;
            obj.RunButton = uibutton(toolbar, 'Text', 'Run Full Pipeline', ...
                'Tag', 'RunStartButton', 'FontWeight', 'bold', ...
                'Tooltip', 'Run the authoritative CLI with the current applied, reviewed Config.', ...
                'ButtonPushedFcn', @(~, ~) obj.onRun());
            obj.CancelButton = uibutton(toolbar, 'Text', 'Cancel', ...
                'Tag', 'RunCancelButton', 'Enable', 'off', ...
                'Tooltip', 'Requests cooperative cancellation after the current sample checkpoint.', ...
                'ButtonPushedFcn', @(~, ~) obj.onCancel());
            obj.OpenButton = uibutton(toolbar, 'Text', 'Open completed run', ...
                'Tag', 'RunOpenCompletedButton', ...
                'Tooltip', 'Go to Overview, which owns guarded completed-run loading.', ...
                'ButtonPushedFcn', @(~, ~) obj.onOpenCompletedRun());
            obj.LogToggle = uibutton(toolbar, 'Text', 'Show log', ...
                'Tag', 'RunLogToggle', ...
                'Tooltip', 'Show or hide the bounded session log.', ...
                'ButtonPushedFcn', @(~, ~) obj.onToggleLog());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);
            statusHandle = obj.Status.handle();
            statusHandle.Tag = 'RunStatusChip';
            statusHandle.HorizontalAlignment = 'right';
            statusHandle.FontSize = theme.Font.SizeCaption;
            obj.Status.setIdle('Ready after Review.');

            obj.StageLabel = uilabel(obj.Outer, 'Tag', 'RunStageLabel', ...
                'Text', 'Stage: Waiting for a reviewed run', ...
                'FontWeight', 'bold', 'FontColor', theme.Color.TextPrimary);
            obj.StageLabel.Layout.Row = 2;
            obj.SampleProgressLabel = uilabel(obj.Outer, 'Tag', 'RunSampleProgressLabel', ...
                'Text', 'Sample: no samples started', ...
                'FontColor', theme.Color.TextSecondary);
            obj.SampleProgressLabel.Layout.Row = 3;

            obj.ProgressBar = uigauge(obj.Outer, 'linear', 'Limits', [0 1], 'Value', 0, ...
                'MajorTicks', [0 0.25 0.5 0.75 1], ...
                'MajorTickLabels', {'0%', '25%', '50%', '75%', '100%'}, ...
                'MinorTicks', [], ...
                'Tooltip', 'Current sample index out of total samples.');
            obj.ProgressBar.Layout.Row = 4;

            noteLabel = uilabel(obj.Outer, 'Text', ...
                'Cancellation is cooperative: it takes effect after the current sample checkpoint, not mid-sample.', ...
                'FontAngle', 'italic', 'FontColor', theme.Color.TextSecondary, 'WordWrap', 'on');
            noteLabel.Layout.Row = 5;

            obj.LogContainer = uipanel(obj.Outer, 'Title', 'Run log', ...
                'Tag', 'RunLogContainer', 'Visible', 'off');
            obj.LogContainer.Layout.Row = 6;
            obj.LogPanel = flimgui.view.widgets.LogPanel(obj.LogContainer, obj.Session);
            obj.LogPanel.setExpanded(false);
        end

        function onRun(obj)
            % Guard the callback itself; disabled controls are not enough for
            % re-entrant UIAutomation/native callback invocation.
            if ~obj.uiAlive() || obj.RunInProgress || obj.Session.RunStatus == "running"
                return;
            end
            if ~obj.Session.isPreflightCurrent()
                obj.Status.setWarning('Apply settings and complete a current Review before Run.');
                return;
            end
            if isempty(obj.Session.Config)
                obj.Status.setError('Set a configuration in Essential or Advanced settings first.');
                return;
            end
            config = obj.Session.Config;
            datasetRoot = char(string(config.datasetRoot));
            if isempty(datasetRoot) || ~isfolder(datasetRoot)
                obj.Status.setError('No valid reviewed dataset root is available. Return to Dataset and Review.');
                return;
            end

            obj.RunInProgress = true;
            finishRun = onCleanup(@() obj.finishRun());
            reviewSnapshot = obj.Session.ReviewSnapshot;
            obj.Session.beginRunAttempt();
            obj.setStartingPresentation();
            obj.refreshReadiness();
            obj.Session.log('info', 'Batch run starting: %s', datasetRoot);

            try
                results = obj.BatchRunService.run(datasetRoot, config, @(info) obj.onProgress(info));
                if ~obj.isCompletedResult(results) && ~obj.isCancelledResult(results)
                    error('flimgui:BatchRunTab:UnexpectedTerminalStatus', ...
                        ['The authoritative CLI returned an unexpected terminal status "%s". ' ...
                         'Existing canonical results remain displayed.'], ...
                        obj.resultStatus(results));
                end
                obj.applyResultsToSession(results, reviewSnapshot);
                if obj.isCancelledResult(results)
                    obj.setCancelledPresentation(results);
                else
                    obj.setCompletedPresentation(results);
                end
                obj.renderPresentation();
            catch ME
                obj.Session.RunStatus = "failed";
                obj.Session.notifyStateChanged();
                obj.Session.log('error', 'Batch run failed: %s', ME.message);
                obj.setFailurePresentation(ME.message);
                obj.renderPresentation();
            end
        end

        function applyResultsToSession(obj, results, reviewSnapshot)
            % A completed or cancelled same-config attempt may be repeated
            % from its still-current Review. Opened runs never receive that
            % shortcut. Every invocation still revalidates in the CLI.
            obj.Session.bindLoadedRun(results);
            if (obj.isCompletedResult(results) || obj.isCancelledResult(results)) && ...
                    obj.reviewSnapshotMatchesCurrent(reviewSnapshot)
                obj.Session.bindPreflight(reviewSnapshot.result, ...
                    reviewSnapshot.datasetRoot, reviewSnapshot.config);
            end
        end

        function onOpenCompletedRun(obj)
            % Overview owns the only chooser/loader path and its close/busy
            % guards. Keeping this secondary action as navigation prevents a
            % second native chooser from being queued on the Run page.
            if ~obj.uiAlive() || obj.RunInProgress || obj.Session.RunStatus == "running"
                return;
            end
            if isempty(obj.NavigateFcn)
                obj.Session.log('warning', ...
                    'Open completed run is available from Overview in the guided workspace.');
                return;
            end
            obj.NavigateFcn('Overview');
        end

        function onCancel(obj)
            if ~obj.uiAlive() || ~obj.RunInProgress || obj.Session.RunStatus ~= "running" || ...
                    obj.Session.CancelRequested
                return;
            end
            obj.Session.requestCancel();
            obj.setCancellationPresentation();
            obj.refreshReadiness();
            obj.Session.log('warning', 'Cancel requested; finishing the current sample checkpoint.');
        end

        function onToggleLog(obj)
            if ~obj.uiAlive()
                return;
            end
            expanded = ~strcmp(obj.LogContainer.Visible, 'on');
            obj.LogContainer.Visible = obj.onOff(expanded);
            if expanded
                obj.Outer.RowHeight = {40, 22, 22, 30, 34, '1x'};
                obj.LogToggle.Text = 'Hide log';
            else
                obj.Outer.RowHeight = {40, 22, 22, 30, 34, 0};
                obj.LogToggle.Text = 'Show log';
            end
            obj.LogPanel.setExpanded(expanded);
        end

        function onProgress(obj, info)
            % Keep the bounded model log current even when presentation has
            % been centrally detached during a close.
            [stageText, sampleText, message] = obj.progressText(info);
            if ~isempty(message)
                obj.Session.log('info', '%s', message);
            end
            if ~obj.uiAlive()
                return;
            end
            obj.setProgressPresentation(info, stageText, sampleText, message);
            obj.renderPresentation();
            drawnow limitrate;
        end

        function onSessionChanged(obj)
            obj.reconcilePresentation();
            if obj.Activation.requestRefresh()
                obj.refreshReadiness();
            end
        end

        function finishRun(obj)
            obj.RunInProgress = false;
            obj.refreshReadiness();
        end

        function refreshReadiness(obj)
            if ~obj.canRender()
                return;
            end
            obj.renderPresentation();
            running = obj.RunInProgress || obj.Session.RunStatus == "running";
            obj.RunButton.Enable = obj.onOff(~running && obj.Session.isPreflightCurrent());
            obj.CancelButton.Enable = obj.onOff(running && ~obj.Session.CancelRequested);
            obj.OpenButton.Enable = obj.onOff(~running);
        end

        function releasePresentation(obj)
            % Parent destruction can occur while a synchronous backend call is
            % unwinding. Detach the log's listener before class/figure teardown.
            if ~isempty(obj.Activation) && isvalid(obj.Activation)
                obj.Activation.deactivate();
            end
            if ~isempty(obj.LogPanel) && isvalid(obj.LogPanel)
                obj.LogPanel.release();
            end
        end

        function tf = uiAlive(obj)
            tf = ~isempty(obj.Parent) && isvalid(obj.Parent) && ...
                ~isempty(obj.RunButton) && isvalid(obj.RunButton) && ...
                obj.Session.PresentationNotificationsActive;
        end

        function tf = canRender(obj)
            %CANRENDER The page must be alive and the active workspace.
            % Progress may keep updating the cached presentation while this
            % is false, but it must not touch hidden controls.
            tf = obj.uiAlive() && ~isempty(obj.Activation) && ...
                isvalid(obj.Activation) && obj.Activation.isActive();
        end

        function reconcilePresentation(obj)
            %RECONCILEPRESENTATION Consume semantic session boundaries.
            % The Session revisions distinguish a new Run attempt from an
            % atomically bound result/New analysis without modifying science.
            if obj.ObservedRunAttemptRevision ~= obj.Session.RunAttemptRevision
                obj.ObservedRunAttemptRevision = obj.Session.RunAttemptRevision;
                obj.setStartingPresentation();
            end
            if obj.ObservedBoundRunRevision ~= obj.Session.BoundRunRevision
                obj.ObservedBoundRunRevision = obj.Session.BoundRunRevision;
                obj.setBoundPresentation();
            end
        end

        function setBoundPresentation(obj)
            switch obj.Session.RunStatus
                case "completed"
                    obj.setCompletedPresentation(obj.Session.LoadedRun);
                case "cancelled"
                    obj.setCancelledPresentation(obj.Session.LoadedRun);
                case "failed"
                    obj.setFailurePresentation('The authoritative CLI reported a failed run.');
                otherwise
                    obj.PresentationState = obj.idlePresentation();
            end
        end

        function setStartingPresentation(obj)
            obj.PresentationState = struct( ...
                'StageText', 'Stage: Starting authoritative CLI', ...
                'SampleText', 'Sample: waiting for CLI progress', ...
                'ProgressLimits', [0 1], ...
                'ProgressValue', 0, ...
                'StatusLevel', "busy", ...
                'StatusMessage', 'Starting authoritative CLI...');
        end

        function setProgressPresentation(obj, info, stageText, sampleText, message)
            presentation = obj.PresentationState;
            if isempty(fieldnames(presentation))
                presentation = obj.idlePresentation();
            end
            if isfield(info, 'total') && info.total > 0
                index = obj.fieldOr(info, 'index', 0);
                presentation.ProgressLimits = [0 info.total];
                presentation.ProgressValue = min(max(index, 0), info.total);
            end
            presentation.SampleText = sampleText;
            if obj.Session.CancelRequested
                presentation.StageText = 'Stage: Cancellation requested';
                presentation.StatusLevel = "warning";
                presentation.StatusMessage = ...
                    'Cancel requested — finishing the current sample checkpoint...';
            else
                presentation.StageText = stageText;
                if ~isempty(message)
                    presentation.StatusLevel = "busy";
                    presentation.StatusMessage = message;
                end
            end
            obj.PresentationState = presentation;
        end

        function setCancellationPresentation(obj)
            presentation = obj.PresentationState;
            if isempty(fieldnames(presentation))
                presentation = obj.idlePresentation();
            end
            presentation.StageText = 'Stage: Cancellation requested';
            presentation.StatusLevel = "warning";
            presentation.StatusMessage = ...
                'Cancel requested — finishing the current sample checkpoint...';
            obj.PresentationState = presentation;
        end

        function setCompletedPresentation(obj, results)
            outputRoot = obj.resultOutputRoot(results);
            if isempty(outputRoot)
                message = 'Completed canonical run loaded.';
            else
                message = sprintf('Done. Output: %s', outputRoot);
            end
            obj.PresentationState = struct( ...
                'StageText', 'Stage: Completed', ...
                'SampleText', 'Sample: completed run loaded', ...
                'ProgressLimits', [0 1], ...
                'ProgressValue', 1, ...
                'StatusLevel', "success", ...
                'StatusMessage', message);
        end

        function setCancelledPresentation(obj, results)
            outputRoot = obj.resultOutputRoot(results);
            if isempty(outputRoot)
                message = 'Cancelled. Partial output was saved.';
            else
                message = sprintf('Cancelled. Partial output saved to: %s', outputRoot);
            end
            if obj.RunInProgress
                presentation = obj.PresentationState;
                if isempty(fieldnames(presentation))
                    presentation = obj.idlePresentation();
                end
                presentation.SampleText = 'Sample: cancelled at last reported progress';
            else
                presentation = obj.idlePresentation();
                presentation.SampleText = 'Sample: progress unavailable for cancelled run';
            end
            presentation.StageText = 'Stage: Cancelled at a safe checkpoint';
            presentation.StatusLevel = "warning";
            presentation.StatusMessage = message;
            obj.PresentationState = presentation;
        end

        function setFailurePresentation(obj, message)
            presentation = obj.PresentationState;
            if isempty(fieldnames(presentation))
                presentation = obj.idlePresentation();
            end
            presentation.StageText = 'Stage: Failed';
            presentation.StatusLevel = "error";
            presentation.StatusMessage = sprintf('Error: %s', message);
            obj.PresentationState = presentation;
        end

        function renderPresentation(obj)
            if ~obj.canRender()
                return;
            end
            presentation = obj.PresentationState;
            if isempty(fieldnames(presentation))
                return;
            end
            obj.StageLabel.Text = presentation.StageText;
            obj.SampleProgressLabel.Text = presentation.SampleText;
            obj.renderProgressGauge(presentation.ProgressLimits, presentation.ProgressValue);
            switch presentation.StatusLevel
                case "success"
                    obj.Status.setSuccess(presentation.StatusMessage);
                case "warning"
                    obj.Status.setWarning(presentation.StatusMessage);
                case "error"
                    obj.Status.setError(presentation.StatusMessage);
                case "busy"
                    obj.Status.setBusy(presentation.StatusMessage);
                otherwise
                    obj.Status.setIdle(presentation.StatusMessage);
            end
        end

        function presentation = idlePresentation(~)
            presentation = struct( ...
                'StageText', 'Stage: Waiting for a reviewed run', ...
                'SampleText', 'Sample: no samples started', ...
                'ProgressLimits', [0 1], ...
                'ProgressValue', 0, ...
                'StatusLevel', "idle", ...
                'StatusMessage', 'Ready after Review.');
        end

        function renderProgressGauge(obj, limits, value)
            % Keep a compact five-label percentage scale as sample totals change.
            limits = double(limits);
            majorTicks = linspace(limits(1), limits(2), 5);
            labels = {'0%', '25%', '50%', '75%', '100%'};
            oldLimits = obj.ProgressBar.Limits;
            shrinksRange = limits(1) >= oldLimits(1) && limits(2) <= oldLimits(2);
            if shrinksRange
                obj.ProgressBar.MajorTicks = majorTicks;
                obj.ProgressBar.MajorTickLabels = labels;
                obj.ProgressBar.MinorTicks = [];
                obj.ProgressBar.Limits = limits;
            else
                obj.ProgressBar.Limits = limits;
                obj.ProgressBar.MajorTicks = majorTicks;
                obj.ProgressBar.MajorTickLabels = labels;
                obj.ProgressBar.MinorTicks = [];
            end
            obj.ProgressBar.Value = min(max(value, limits(1)), limits(2));
        end

        function tf = reviewSnapshotMatchesCurrent(obj, snapshot)
            tf = isstruct(snapshot) && isfield(snapshot, 'result') && ...
                isfield(snapshot, 'datasetRoot') && isfield(snapshot, 'config') && ...
                isfield(snapshot.result, 'ok') && snapshot.result.ok && ...
                ~obj.Session.ConfigDraftDirty && ~obj.Session.DatasetSelectionDirty && ...
                ~isempty(obj.Session.Config) && ...
                strcmp(snapshot.datasetRoot, obj.Session.Config.datasetRoot) && ...
                isequaln(snapshot.config, obj.Session.Config);
        end

        function tf = isCompletedResult(~, results)
            tf = isfield(results, 'status') && strcmp(char(string(results.status)), 'completed');
        end

        function tf = isCancelledResult(obj, results)
            tf = (isfield(results, 'cancelled') && logical(results.cancelled)) || ...
                (isfield(results, 'status') && strcmp(char(string(results.status)), 'cancelled')) || ...
                obj.Session.RunStatus == "cancelled";
        end

        function outputRoot = resultOutputRoot(~, results)
            outputRoot = '';
            if isfield(results, 'outputRoot')
                outputRoot = char(string(results.outputRoot));
            elseif isfield(results, 'config') && isfield(results.config, 'outputRoot')
                outputRoot = char(string(results.config.outputRoot));
            end
        end

        function status = resultStatus(~, results)
            if isfield(results, 'status')
                status = char(string(results.status));
            else
                status = 'unknown';
            end
        end

        function [stageText, sampleText, message] = progressText(obj, info)
            stage = char(string(obj.fieldOr(info, 'stage', 'running')));
            stageText = sprintf('Stage: %s', strrep(stage, '_', ' '));
            index = obj.fieldOr(info, 'index', 0);
            total = obj.fieldOr(info, 'total', 0);
            if total > 0
                sampleText = sprintf('Sample: %d of %d', index, total);
            else
                sampleText = 'Sample: CLI progress update';
            end
            if isfield(info, 'label') && ~isempty(info.label)
                message = sprintf('[%d/%d] %s', index, total, char(string(info.label)));
                sampleText = sprintf('%s — %s', sampleText, char(string(info.label)));
            elseif isfield(info, 'message') && ~isempty(info.message)
                message = char(string(info.message));
            else
                message = '';
            end
        end

        function value = fieldOr(~, source, fieldName, fallback)
            if isfield(source, fieldName)
                value = source.(fieldName);
            else
                value = fallback;
            end
        end
    end

    methods (Static, Access = private)
        function deleteListener(listener)
            if ~isempty(listener) && isvalid(listener)
                delete(listener);
            end
        end

        function value = onOff(tf)
            if tf
                value = 'on';
            else
                value = 'off';
            end
        end
    end
end
