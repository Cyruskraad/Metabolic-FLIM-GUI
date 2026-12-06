classdef PrepareTab < handle
    % Guided landing and review. Scientific operations remain in CLI services.
    properties
        ChooseRunFolderFcn = []
        %RESTOREOWNERFOCUSFCN Deterministic test seam for native chooser return.
        %   Production uses figure(owner) to return desktop focus to FLIM_GUI.
        RestoreOwnerFocusFcn = []
    end
    properties (Access = private)
        Parent
        Session
        Gateway
        NavigateFcn
        DatasetService
        BatchService
        Summary
        RunButton
        OpenButton
        NewButton
        Busy = false
        IsReview = false
        ReviewView
        SummaryLines = {}
        DetailLines = {}
    end
    methods
        function obj = PrepareTab(parent, gateway, session, navigateFcn, isReview)
            obj.Parent = parent; obj.Gateway = gateway; obj.Session = session;
            obj.NavigateFcn = navigateFcn; obj.IsReview = isReview;
            obj.DatasetService = flimgui.controller.DatasetService(gateway, session);
            obj.BatchService = flimgui.controller.BatchRunService(gateway, session);
            obj.buildUI();
            session.addPresentationListener('StateChanged', @(~,~) obj.refresh());
            obj.refresh();
        end
        function activatePresentation(obj)
            obj.refresh();
        end
        function newAnalysis(obj)
            if ~obj.uiAlive() || obj.Busy || obj.Session.RunStatus == "running", return; end
            obj.Session.beginNewAnalysis();
            obj.Summary.Value = {'New analysis started. Choose a dataset, apply settings, then Review.', ...
                'Your applied settings and any unapplied settings draft are retained.'};
            obj.NavigateFcn('Dataset');
        end
        function openCompletedRun(obj)
            if ~obj.uiAlive() || obj.Busy || obj.Session.RunStatus == "running", return; end
            obj.Busy = true;
            cleanup = onCleanup(@() obj.finishOpen());
            obj.refresh();
            try
                if isempty(obj.ChooseRunFolderFcn)
                    folder = uigetdir(pwd, 'Open a completed FLIM run');
                else
                    folder = obj.ChooseRunFolderFcn();
                end
                if ~obj.uiAlive() || obj.Session.RunStatus == "running" || isequal(folder, 0) || isempty(folder), return; end
                obj.Summary.Value = {'Opening completed run...'};
                result = obj.BatchService.loadPreviousRun(char(folder));
                if ~obj.uiAlive() || obj.Session.RunStatus == "running", return; end
                obj.Session.bindLoadedRun(result);
                obj.Summary.Value = {['Completed run opened: ' char(folder)], ...
                    'Canonical results are available in Explore. Your editable settings are retained.'};
                obj.NavigateFcn('Results');
            catch ME
                if obj.uiAlive()
                    obj.Summary.Value = {['Open failed: ' ME.message], 'Choose a completed CLI output folder containing its manifest and required artifacts.'};
                    obj.Session.log('warning', 'Open completed run failed: %s', ME.message);
                end
            end
        end
        function review(obj)
            if ~obj.uiAlive() || obj.Session.RunStatus == "running", return; end
            obj.Session.clearPreflight(); obj.Session.notifyStateChanged(); obj.refresh();
            if obj.Session.ConfigDraftDirty
                obj.Summary.Value = {'Apply settings first. Review uses the complete applied configuration that Run will execute.'};
                return;
            end
            if obj.Session.DatasetSelectionDirty
                obj.Summary.Value = {'Validate the selected Dataset first. Its unapplied folder selection cannot be replaced by the previous applied root during Review.'};
                return;
            end
            config = obj.Session.Config;
            try
                obj.Summary.Value = {'Running authoritative CLI preflight...'};
                result = obj.DatasetService.discoverAndValidate(config.datasetRoot, config);
                if ~obj.uiAlive(), return; end
                if ~isequaln(config, obj.Session.Config) || obj.Session.ConfigDraftDirty || obj.Session.DatasetSelectionDirty
                    obj.Summary.Value = {'Settings changed during review. Apply settings and review again.'}; return;
                end
                obj.Session.bindPreflight(result, config.datasetRoot, config);
                [obj.SummaryLines, obj.DetailLines] = obj.formatReview(result);
                obj.ReviewView.Value = 'Summary';
                obj.showReview();
            catch ME
                if obj.uiAlive()
                    obj.Summary.Value = {['Review failed: ' ME.message], ...
                        'Check Dataset, Essential settings or Advanced settings, then Apply and review again.', ...
                        'For unavailable AI dependencies, open Capabilities or explicitly choose a supported segmentation method.'};
                    obj.Session.log('warning', 'Prepare review failed: %s', ME.message);
                end
            end
            obj.refresh();
        end
    end
    methods (Access = private)
        function buildUI(obj)
            outer = uigridlayout(obj.Parent, [4 1]);
            outer.RowHeight = {44, 44, 60, '1x'};
            flimgui.view.AppTheme.applyPageDefaults(outer);
            if obj.IsReview
                heading = 'Review this analysis';
            else
                heading = 'Prepare a FLIM analysis'; obj.Parent.Tag = 'PrepareLanding';
            end
            uilabel(outer, 'Text', heading, 'FontSize', 24, 'FontWeight', 'bold');
            actions = uigridlayout(outer, [1 4]);
            actions.ColumnWidth = {190, 190, 190, '1x'}; actions.Padding = [0 0 0 0];
            if obj.IsReview
                uibutton(actions, 'Text', 'Review applied settings', 'Tag', 'PrepareReviewButton', ...
                    'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) obj.review());
                obj.RunButton = uibutton(actions, 'Text', 'Continue to Run', 'Tag', 'PrepareRunButton', ...
                    'Enable', 'off', 'ButtonPushedFcn', @(~,~) obj.continueToRun());
                obj.ReviewView = uidropdown(actions, 'Items', {'Summary', 'Validation details'}, ...
                    'Tag', 'PrepareReviewView', 'Enable', 'off', ...
                    'Tooltip', 'Inspect the full authoritative preflight evidence.', ...
                    'ValueChangedFcn', @(~,~) obj.showReview());
            else
                obj.NewButton = uibutton(actions, 'Text', 'New analysis', 'Tag', 'NewAnalysisButton', ...
                    'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) obj.newAnalysis());
                obj.OpenButton = uibutton(actions, 'Text', 'Open completed run', 'Tag', 'OpenCompletedRunButton', ...
                    'ButtonPushedFcn', @(~,~) obj.openCompletedRun());
            end
            uilabel(outer, 'Text', ['Legacy comparisons use cells or images. For treatment assigned by dish, ' ...
                'check the dish identifiers and the dish-level results.'], ...
                'WordWrap', 'on', 'Tag', 'PrepareIndependenceWarning');
            obj.Summary = uitextarea(outer, 'Editable', 'off');
            if obj.IsReview
                obj.Summary.Tag = 'PrepareReviewSummary';
                obj.Summary.Value = {'Apply your settings, then review samples, scale, segmentation and validation before Run.'};
            else
                obj.Summary.Tag = 'PrepareOverviewSummary';
                obj.Summary.Value = {'Start with a dataset, apply Essential settings, then Review.', ...
                    'Advanced settings contains the full CLI configuration. Capabilities explains available tools and unsupported editing.', ...
                    'Open completed run inspects canonical saved results. Your editable settings are retained.'};
            end
        end
        function refresh(obj)
            if ~obj.uiAlive(), return; end
            if obj.IsReview
                obj.RunButton.Enable = obj.onOff(obj.Session.isPreflightCurrent());
                obj.ReviewView.Enable = obj.RunButton.Enable;
                obj.RunButton.Tooltip = 'Requires a current successful review with all edits applied. The CLI validates again when Run starts.';
                if ~obj.Session.isPreflightCurrent() && ~isempty(obj.SummaryLines)
                    obj.SummaryLines = {}; obj.DetailLines = {};
                    obj.Summary.Value = {'Review is out of date. Apply any settings edits, validate any new Dataset selection, then review again.'};
                end
            else
                enabled = obj.onOff(~obj.Busy && obj.Session.RunStatus ~= "running");
                obj.NewButton.Enable = enabled; obj.OpenButton.Enable = enabled;
            end
        end
        function showReview(obj)
            if strcmp(obj.ReviewView.Value, 'Validation details')
                obj.Summary.Value = obj.DetailLines;
            else
                obj.Summary.Value = obj.SummaryLines;
            end
        end
        function continueToRun(obj)
            if obj.Session.isPreflightCurrent(), obj.NavigateFcn('Batch Run'); end
        end
        function finishOpen(obj)
            obj.Busy = false;
            if ~obj.uiAlive()
                return;
            end
            obj.refresh();
            obj.restoreOwnerFocus();
        end
        function restoreOwnerFocus(obj)
            %RESTOREOWNERFOCUS Return focus after native chooser completion.
            % The owner can disappear while uigetdir is open, so never ask
            % MATLAB to focus a deleted figure after a close.
            if ~obj.uiAlive()
                return;
            end
            owner = ancestor(obj.Parent, 'figure');
            if isempty(owner) || ~isvalid(owner)
                return;
            end
            if isempty(obj.RestoreOwnerFocusFcn)
                figure(owner);
            else
                obj.RestoreOwnerFocusFcn(owner);
            end
        end
        function tf = uiAlive(obj)
            tf = isvalid(obj.Parent) && obj.Session.PresentationNotificationsActive;
        end
        function [lines, details] = formatReview(obj, result)
            p = result.preflight; c = p.effectiveConfig;
            if strcmp(p.mode, 'lowres'), branch = c.lowRes; else, branch = c.highRes; end
            destination = c.outputRoot;
            if isempty(destination), destination = 'Automatic; CLI resolves the timestamped folder at execution. Final output is shown after Run.'; end
            design = 'Field and dish settings are unavailable in this backend.';
            if isfield(c.stats,'acquisitionAware') && isstruct(c.stats.acquisitionAware)
                aware = c.stats.acquisitionAware;
                if isfield(aware,'enabled') && ~aware.enabled
                    design = 'Field-aware analysis is off. Dish contrasts are disabled.';
                elseif isfield(aware,'enabled') && isfield(aware,'dishPattern')
                    if strlength(string(aware.dishPattern)) == 0
                        design = 'No dish pattern supplied. Field-aware analysis is enabled.';
                    else
                        design = sprintf('Dish pattern %s. Check dish assignments and eligibility after Run.', ...
                            char(aware.dishPattern));
                    end
                end
            end
            lines = {sprintf('Samples: %d', p.nSamples), ...
                sprintf('Scale: %.6g um/px (%s)', p.scaleInfo.pixelSize_um, p.scaleInfo.sourceDetail), ...
                sprintf('Field of view: %s um; image: %s px', mat2str(p.scaleInfo.fov_um), mat2str(p.scaleInfo.imageSize_px)), ...
                sprintf('Mode: %s (%s)', p.modeInfo.mode, p.modeInfo.source), ...
                sprintf('Segmentation requested: %s', branch.segmentationMethod), ...
                sprintf('Lifetime: %s input, %d files checked', p.lifetimeUnitValidation.resolvedInputUnit, p.lifetimeUnitValidation.nFilesChecked), ...
                sprintf('Validation: %s (%d samples)', obj.validationText(p.inputReport.ok), p.inputReport.nSamples), ...
                sprintf('Legacy comparison unit: %s', c.stats.statisticalUnit), ...
                design, ...
                'Cells and images alone cannot establish donor or animal independence.', ...
                sprintf('Dependency folder: %s', p.segmentationDependencyDir), ...
                sprintf('Output: %s', destination)};
            if strcmp(branch.segmentationMethod, 'auto')
                lines{end+1} = 'Auto segmentation: the final method or fallback is recorded during execution.';
            end
            fields = {'segmentationModel', 'lifetimeUnitValidation', 'spatialScaleValidation'};
            labels = {'Segmentation model', 'Lifetime validation', 'Spatial scale validation'};
            details = {['Samples: ' strjoin(cellstr(string(p.dataset.labels)), ', ')]};
            for i = 1:numel(fields)
                if isfield(p, fields{i})
                    details{end+1} = [labels{i} ': ' jsonencode(p.(fields{i}))]; %#ok<AGROW>
                end
            end
            details{end+1} = ['Validation details: ' jsonencode(p.inputReport)];
            caps = obj.Gateway.getCapabilities();
            details{end+1} = ['Dependency capabilities: ' jsonencode(caps.dependencies)];
        end
    end
    methods (Static, Access = private)
        function text = validationText(ok)
            if ok, text = 'passed'; else, text = 'failed'; end
        end
        function value = onOff(tf)
            if tf, value = 'on'; else, value = 'off'; end
        end
    end
end
