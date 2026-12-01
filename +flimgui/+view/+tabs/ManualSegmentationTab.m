classdef ManualSegmentationTab < handle
    %MANUALSEGMENTATIONTAB Read-only status view for an unavailable feature.
    %   Backend API 1 has no provenance-safe manual-mask contract. The tab
    %   may display raw source data but cannot create, modify, load into a
    %   run, or compute from manual masks.

    properties (Access = private)
        Session
        ManualService
        LabelDropdown
        Status
        Explanation
        ImagePanel
    end

    methods
        function obj = ManualSegmentationTab(parentTab, manualService, ~, session)
            obj.Session = session;
            obj.ManualService = manualService;
            obj.buildUI(parentTab);
            obj.Session.addPresentationListener('StateChanged', @(~, ~) obj.refresh());
            obj.refresh();
        end
    end

    methods (Access = private)
        function buildUI(obj, parentTab)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [3, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, 64, '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 8]);
            toolbar.ColumnWidth = {220, 88, 88, 88, 112, 150, 36, '1x'};
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.LabelDropdown = uidropdown(toolbar, ...
                'Items', {'(no dataset loaded)'}, ...
                'Tooltip', 'Choose a validated sample to inspect its raw NADH Events image.', ...
                'ValueChangedFcn', @(~, ~) obj.onLabelChanged());
            disabledTip = ['Unavailable in backend API 1: a versioned, provenance-safe ' ...
                'manual-mask input contract is required.'];
            uibutton(toolbar, 'Text', 'Add ROI', 'Enable', 'off', 'Tooltip', disabledTip);
            uibutton(toolbar, 'Text', 'Import', 'Enable', 'off', 'Tooltip', disabledTip);
            uibutton(toolbar, 'Text', 'Load Mask', 'Enable', 'off', 'Tooltip', disabledTip);
            uibutton(toolbar, 'Text', 'Save Mask', 'Enable', 'off', 'Tooltip', disabledTip);
            uibutton(toolbar, 'Text', 'Compute Metrics', 'Enable', 'off', 'Tooltip', disabledTip);
            uibutton(toolbar, 'Text', theme.Icon.Refresh, ...
                'Tooltip', 'Refresh validated sample labels', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);

            capability = obj.ManualService.capabilityStatus();
            obj.Explanation = uilabel(outer, ...
                'Text', capability.reason, ...
                'WordWrap', 'on', ...
                'FontColor', theme.Color.Warning, ...
                'VerticalAlignment', 'top');
            obj.Explanation.Layout.Row = 2;

            previewContainer = uipanel(outer, 'Title', ...
                'Read-only raw NADH Events context (not a segmentation result)');
            previewContainer.Layout.Row = 3;
            obj.ImagePanel = flimgui.view.widgets.ImagePreviewPanel(previewContainer);
        end

        function refresh(obj)
            capability = obj.ManualService.capabilityStatus();
            obj.Explanation.Text = capability.reason;
            if isempty(obj.Session.Dataset) || ~isfield(obj.Session.Dataset, 'labels') || ...
                    isempty(obj.Session.Dataset.labels)
                obj.LabelDropdown.Items = {'(no dataset loaded)'};
                obj.ImagePanel.clear();
                obj.Status.setWarning(capability.reason);
                return;
            end
            previous = obj.LabelDropdown.Value;
            obj.LabelDropdown.Items = obj.Session.Dataset.labels;
            if ismember(previous, obj.LabelDropdown.Items)
                obj.LabelDropdown.Value = previous;
            else
                obj.LabelDropdown.Value = obj.LabelDropdown.Items{1};
            end
            obj.onLabelChanged();
        end

        function onLabelChanged(obj)
            if isempty(obj.Session.Dataset) || startsWith(obj.LabelDropdown.Value, '(')
                return;
            end
            label = obj.LabelDropdown.Value;
            idx = find(strcmp(obj.Session.Dataset.labels, label), 1);
            if isempty(idx)
                return;
            end
            mode = '';
            if ~isempty(obj.Session.ModeInfo) && isfield(obj.Session.ModeInfo, 'mode')
                mode = obj.Session.ModeInfo.mode;
            end
            try
                nadh = obj.ManualService.loadChannels(obj.Session.Dataset.labelDirs(idx), mode);
                obj.ImagePanel.showImage(nadh.events, ...
                    sprintf('%s — raw NADH Events', label), 'Colormap', 'gray');
                if obj.ManualService.hasManualMask(obj.Session.DatasetRoot, label)
                    obj.Status.setWarning('An existing manual-mask file was detected and preserved; it is not applied.');
                else
                    obj.Status.setWarning('Read-only source preview. Manual segmentation is unavailable.');
                end
            catch ME
                obj.ImagePanel.clear();
                obj.Status.setError(sprintf('Could not load raw source image: %s', ME.message));
            end
        end
    end
end
