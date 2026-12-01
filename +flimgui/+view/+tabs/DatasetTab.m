classdef DatasetTab < handle
    %DATASETTAB Dataset root picker + discovery/validation report.

    properties (Access = private)
        Parent
        DatasetService
        ConfigService
        Session
        RootField
        ResultsTextArea
        Status
    end

    methods
        function obj = DatasetTab(parentTab, datasetService, configService, session)
            obj.Parent = parentTab;
            obj.DatasetService = datasetService;
            obj.ConfigService = configService;
            obj.Session = session;
            obj.buildUI();
            obj.Session.addPresentationListener('StateChanged', @(~,~) obj.refreshPresentation());
        end
    end

    methods (Access = private)
        function buildUI(obj)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(obj.Parent, [4, 1]);
            outer.RowHeight = {36, theme.Spacing.StatusRowHeight, 32, '1x'};
            theme.applyPageDefaults(outer);

            pickerRow = uigridlayout(outer, [1, 3]);
            pickerRow.ColumnWidth = {'1x', 100, 160};
            pickerRow.Layout.Row = 1;
            pickerRow.Padding = theme.Spacing.NonePadding;
            pickerRow.ColumnSpacing = theme.Spacing.ColStandard;
            obj.RootField = uieditfield(pickerRow, 'text', 'Value', char(obj.Session.DatasetRoot), ...
                'Tag', 'PrepareDatasetRoot', 'ValueChangedFcn', @(~,~) obj.onRootEdited(), ...
                'Placeholder', 'Path to the NADH/FAD dataset root folder', ...
                'Tooltip', 'Absolute path to the folder containing the NADH/FAD dataset root.');
            uibutton(pickerRow, 'Text', 'Browse...', 'Tooltip', 'Open a folder picker.', ...
                'ButtonPushedFcn', @(~, ~) obj.onBrowse());
            uibutton(pickerRow, 'Text', 'Discover && Validate', 'FontWeight', 'bold', ...
                'Tag', 'DiscoverValidateButton', ...
                'Tooltip', ['Scan the folder, detect pixel scale/resolution branch, ' ...
                    'and validate every sample against the current Config.'], ...
                'ButtonPushedFcn', @(~, ~) obj.onValidate());

            obj.Status = flimgui.view.widgets.StatusChip(outer);
            obj.Status.handle().Layout.Row = 2;
            obj.Status.setIdle('No dataset validated yet.');

            obj.ResultsTextArea = uitextarea(outer, 'Editable', 'off', ...
                'Value', {'Choose a dataset root and click "Discover && Validate".'});
            obj.ResultsTextArea.Layout.Row = 4;
            preview = uibutton(outer, 'Text', 'Preview raw data', 'Tag', 'PrepareRawPreview', ...
                'ButtonPushedFcn', @(~,~) obj.onPreview());
            preview.Layout.Row = 3;
        end

        function onBrowse(obj)
            startDir = obj.RootField.Value;
            if isempty(startDir) || ~isfolder(startDir)
                startDir = pwd;
            end
            selected = uigetdir(startDir);
            if isvalid(obj.RootField) && ~isequal(selected, 0)
                obj.RootField.Value = selected;
                obj.onRootEdited();
            end
        end

        function onValidate(obj)
            if obj.Session.RunStatus == "running", return; end
            if obj.Session.ConfigDraftDirty
                obj.Status.setWarning('Apply or reload your settings draft before validating a different dataset.');
                return;
            end
            root = strtrim(obj.RootField.Value);
            if isempty(root) || ~isfolder(root)
                obj.Status.setError('Please choose a valid dataset folder first.');
                return;
            end
            if isempty(obj.Session.Config)
                obj.Session.Config = obj.ConfigService.getDefaultConfig();
            end

            try
                result = obj.DatasetService.discoverAndValidate(root, obj.Session.Config);
            catch ME
                obj.Status.setError(sprintf('Error: %s', ME.message));
                obj.Session.log('error', 'Dataset validation raised: %s', ME.message);
                return;
            end

            obj.Session.bindValidatedDataset(result, root);

            if result.ok
                obj.Status.setSuccess(result.message);
            else
                obj.Status.setWarning(result.message);
            end
            obj.ResultsTextArea.Value = obj.formatReport(result);
            obj.Session.log('info', 'Dataset validation: %s', result.message);
        end

        function onRootEdited(obj)
            obj.Session.DatasetSelectionDirty = true;
            obj.Session.clearPreflight(); obj.Session.notifyStateChanged();
        end

        function refreshPresentation(obj)
            if ~isvalid(obj.Parent) || obj.Session.DatasetSelectionDirty, return; end
            obj.RootField.Value = char(obj.Session.DatasetRoot);
            if isempty(obj.Session.Dataset)
                obj.ResultsTextArea.Value = {'Choose a dataset root and click "Discover && Validate".'};
                obj.Status.setIdle('No dataset validated yet.');
            end
        end

        function onPreview(obj)
            app = getappdata(ancestor(obj.Parent, 'figure'), 'FlimguiApp');
            if ~isempty(app), app.navigateTo('Preview'); end
        end

        function lines = formatReport(~, result)
            lines = {};
            if ~isempty(result.dataset)
                lines{end + 1} = sprintf('Dataset root: %s', result.dataset.root);
                lines{end + 1} = sprintf('Samples found: %d', numel(result.dataset.labels));
            end
            if ~isempty(result.scaleInfo)
                lines{end + 1} = sprintf('Pixel size: %.4g um/px (source: %s)', ...
                    result.scaleInfo.pixelSize_um, result.scaleInfo.sourceDetail);
                lines{end + 1} = sprintf('Field of view: %.1f x %.1f um (%d x %d px)', ...
                    result.scaleInfo.fov_um(2), result.scaleInfo.fov_um(1), ...
                    result.scaleInfo.imageSize_px(2), result.scaleInfo.imageSize_px(1));
            end
            if ~isempty(result.modeInfo)
                lines{end + 1} = sprintf('Resolution branch: %s (source: %s)', ...
                    result.modeInfo.mode, result.modeInfo.source);
            end
            if ~isempty(result.report)
                if result.report.ok
                    lines{end + 1} = sprintf('Validation: OK (%d samples)', result.report.nSamples);
                else
                    lines{end + 1} = sprintf('Validation: %d issue(s):', numel(result.report.issues));
                    for i = 1:numel(result.report.issues)
                        iss = result.report.issues(i);
                        lines{end + 1} = sprintf('  [%s / %s] %s', iss.label, iss.channel, iss.problem);
                    end
                end
            end
            if isempty(lines)
                lines = {result.message};
            end
        end
    end
end
