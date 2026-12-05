classdef PreviewTab < handle
    %PREVIEWTAB Read-only source and canonical-overlay inspection.
    %   Backend API 1 does not expose a provenance-safe live preview call,
    %   so per-sample segmentation/metric computation is visibly disabled.

    properties (Access = private)
        PreviewService
        Session
        LabelDropdown
        LoadButton
        Status
        RawPanel
        FadPanel
        OverlayPanel
    end

    methods
        function obj = PreviewTab(parentTab, previewService, session)
            obj.PreviewService = previewService;
            obj.Session = session;
            obj.buildUI(parentTab);
            obj.Session.addPresentationListener('StateChanged', @(~, ~) obj.refresh());
            obj.refresh();
        end
    end

    methods (Access = private)
        function buildUI(obj, parentTab)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [3, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, 50, '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 6]);
            toolbar.ColumnWidth = {220, 150, 150, 180, 36, '1x'};
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.LabelDropdown = uidropdown(toolbar, ...
                'Items', {'(no dataset loaded)'}, ...
                'Tooltip', 'Choose a sample from the current dataset or loaded run.', ...
                'ValueChangedFcn', @(~, ~) obj.onLabelChanged());
            obj.LoadButton = uibutton(toolbar, ...
                'Text', 'Load Saved Overlay', ...
                'Tag', 'LoadSavedOverlayButton', ...
                'Tooltip', 'Display the canonical segmentation overlay saved by the CLI backend.', ...
                'ButtonPushedFcn', @(~, ~) obj.onLoadOverlay());
            uibutton(toolbar, 'Text', 'Compute Metrics', ...
                'Enable', 'off', ...
                'Tooltip', ['Unavailable in backend API 1. Run Full Pipeline so the CLI owns ' ...
                    'segmentation, metrics, QC, and provenance.']);
            uidropdown(toolbar, 'Items', {'Hover metrics unavailable'}, ...
                'Enable', 'off', ...
                'Tooltip', ['Cell-level hover requires a canonical label-to-row mapping artifact; ' ...
                    'backend API 1 does not provide one.']);
            uibutton(toolbar, 'Text', theme.Icon.Refresh, ...
                'Tooltip', 'Refresh sample and artifact state', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);

            capability = obj.PreviewService.capabilityStatus();
            note = uilabel(outer, 'Text', capability.reason, ...
                'WordWrap', 'on', 'FontColor', theme.Color.Warning, ...
                'VerticalAlignment', 'top');
            note.Layout.Row = 2;

            images = uigridlayout(outer, [1, 3]);
            images.Layout.Row = 3;
            images.Padding = theme.Spacing.NonePadding;
            rawContainer = uipanel(images, 'Title', 'NAD(P)H lifetime map (tau_Av_Amp, input)');
            fadContainer = uipanel(images, 'Title', 'FAD lifetime map (tau_Av_Amp, input)');
            overlayContainer = uipanel(images, 'Title', 'Canonical CLI Overlay');
            obj.RawPanel = flimgui.view.widgets.ImagePreviewPanel(rawContainer);
            obj.FadPanel = flimgui.view.widgets.ImagePreviewPanel(fadContainer);
            obj.OverlayPanel = flimgui.view.widgets.ImagePreviewPanel(overlayContainer);
        end

        function refresh(obj)
            labels = obj.availableLabels();
            previous = obj.LabelDropdown.Value;
            obj.LabelDropdown.Items = labels;
            if ismember(previous, labels)
                obj.LabelDropdown.Value = previous;
            else
                obj.LabelDropdown.Value = labels{1};
            end
            obj.onLabelChanged();
        end

        function labels = availableLabels(obj)
            labels = {};
            if ~isempty(obj.Session.Dataset) && isfield(obj.Session.Dataset, 'labels')
                labels = obj.Session.Dataset.labels;
            elseif height(obj.Session.GroupAssignments) > 0 && ...
                    ismember('SampleLabel', obj.Session.GroupAssignments.Properties.VariableNames)
                labels = cellstr(string(obj.Session.GroupAssignments.SampleLabel))';
            end
            if isempty(labels)
                labels = {'(no dataset loaded)'};
            end
        end

        function onLabelChanged(obj)
            obj.RawPanel.clear();
            obj.FadPanel.clear();
            obj.OverlayPanel.clear();
            label = obj.LabelDropdown.Value;
            if startsWith(label, '(')
                obj.LoadButton.Enable = 'off';
                obj.Status.setWarning('Discover a dataset or load a completed run first.');
                return;
            end
            if obj.Session.ResultsStale
                obj.LoadButton.Enable = 'off';
                obj.LoadButton.Tooltip = ['Saved canonical overlays are disabled because the displayed ' ...
                    'canonical result is stale. Run the full pipeline again before loading an overlay.'];
            else
                obj.LoadButton.Enable = 'on';
                obj.LoadButton.Tooltip = 'Display the canonical segmentation overlay saved by the CLI backend.';
            end
            if ~isempty(obj.Session.Dataset) && isfield(obj.Session.Dataset, 'labelDirs')
                idx = find(strcmp(obj.Session.Dataset.labels, label), 1);
                if ~isempty(idx)
                    mode = '';
                    if ~isempty(obj.Session.ModeInfo) && isfield(obj.Session.ModeInfo, 'mode')
                        mode = obj.Session.ModeInfo.mode;
                    end
                    try
                        maps = obj.PreviewService.loadLifetimeMaps( ...
                            obj.Session.Dataset.labelDirs(idx), mode);
                        range = obj.lifetimeRange(maps.unit);
                        obj.RawPanel.showImage(maps.nadh, ...
                            sprintf('%s — NAD(P)H tau_Av_Amp (%s)', label, maps.unit), ...
                            'Colormap', 'parula', 'DisplayRange', range, 'ShowColorbar', true);
                        obj.FadPanel.showImage(maps.fad, ...
                            sprintf('%s — FAD tau_Av_Amp (%s)', label, maps.unit), ...
                            'Colormap', 'parula', 'DisplayRange', range, 'ShowColorbar', true);
                    catch ME
                        obj.Status.setWarning(sprintf('Input lifetime maps unavailable: %s', ME.message));
                    end
                end
            end
            if obj.Session.ResultsStale
                obj.Status.setWarning(['Input lifetime maps remain available, but saved canonical overlays are ' ...
                    'disabled because the displayed result is stale. Run the full pipeline again.']);
            else
                obj.Status.setIdle('Ready to load the saved canonical overlay.');
            end
        end

        function range = lifetimeRange(obj, unit)
            % Colour range of the backend configuration (display.lifetimeRange_ns),
            % so preview colours match the saved overlays; automatic when the
            % unit is not nanoseconds or the configuration has no such field.
            range = [];
            config = obj.Session.Config;
            if strcmp(unit, 'ns') && isstruct(config) && isfield(config, 'display') && ...
                    isfield(config.display, 'lifetimeRange_ns')
                range = double(config.display.lifetimeRange_ns);
            end
        end

        function onLoadOverlay(obj)
            label = obj.LabelDropdown.Value;
            if startsWith(label, '(')
                return;
            end
            if obj.Session.ResultsStale
                obj.LoadButton.Enable = 'off';
                obj.LoadButton.Tooltip = ['Saved canonical overlays are disabled because the displayed ' ...
                    'canonical result is stale. Run the full pipeline again before loading an overlay.'];
                obj.Status.setWarning(['Saved canonical overlays are unavailable while the displayed ' ...
                    'result is stale. Run the full pipeline again.']);
                return;
            end
            % The sample's display record puts the lifetime figure first.
            artifacts = obj.Session.orderedOverlayArtifacts(string(label));
            if isempty(artifacts)
                obj.Status.setError(['No canonical saved overlay is available for this sample. ' ...
                    'Run the full pipeline with config.output.saveOverlays=true.']);
                return;
            end
            overlayPath = obj.Session.artifactPath(artifacts(1));
            if isempty(overlayPath) || ~isfile(overlayPath)
                obj.Status.setError(['No canonical saved overlay is available for this sample. ' ...
                    'Run the full pipeline with config.output.saveOverlays=true.']);
                return;
            end
            try
                obj.OverlayPanel.showImage(imread(overlayPath), ...
                    sprintf('%s — saved CLI overlay', label));
                obj.Status.setSuccess(sprintf('Loaded canonical overlay for %s.', label));
                obj.Session.log('info', 'Loaded canonical segmentation overlay: %s', overlayPath);
            catch ME
                obj.Status.setError(sprintf('Could not read saved overlay: %s', ME.message));
            end
        end
    end
end
