classdef CompareTab < handle
    %COMPARETAB Side-by-side sample comparison: a control-vs-treatment
    %   pair (resolved via ComparisonService exactly the way Batch Run/
    %   Statistics already group samples and find pairs) or a free
    %   multi-sample selection - both rendered through
    %   ImageComparisonGrid, which synchronizes zoom/pan across every
    %   panel shown.

    properties (Access = private)
        Session
        ComparisonService
        ModeDropdown
        ImageTypeDropdown
        Status
        PairModePanel
        CustomModePanel
        PairDropdown
        ControlSampleDropdown
        TreatmentSampleDropdown
        SampleListbox
        ImageGrid
        Presentation
    end

    methods
        function obj = CompareTab(parentTab, comparisonService, session)
            obj.Session = session;
            obj.ComparisonService = comparisonService;
            obj.Presentation = flimgui.view.PresentationActivation();
            obj.buildUI(parentTab);
            obj.Session.addPresentationListener('StateChanged', @(~, ~) obj.requestPresentationRefresh());
            obj.refresh();
        end

        function activatePresentation(obj)
            if obj.Presentation.activate()
                obj.refresh();
            end
        end

        function deactivatePresentation(obj)
            obj.Presentation.deactivate();
        end

        function value = isPresentationActive(obj)
            value = obj.Presentation.isActive();
        end
    end

    methods (Access = private)
        function requestPresentationRefresh(obj)
            if obj.Presentation.requestRefresh()
                obj.refresh();
            end
        end

        function buildUI(obj, parentTab)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [3, 1]);
            outer.RowHeight = {36, 90, '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 5]);
            toolbar.ColumnWidth = {180, 200, 110, 36, '1x'};
            toolbar.Layout.Row = 1;
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.ModeDropdown = uidropdown(toolbar, ...
                'Items', {'Control vs Treatment', 'Custom Selection'}, ...
                'Tooltip', 'Choose how to pick the samples to compare.', ...
                'ValueChangedFcn', @(~, ~) obj.onModeChanged());
            obj.ImageTypeDropdown = uidropdown(toolbar, 'Items', {'(none)'}, ...
                'Tooltip', 'Which saved overlay type to compare (discovered from the output folder).');
            uibutton(toolbar, 'Text', 'Compare', 'FontWeight', 'bold', ...
                'Tooltip', 'Load the saved overlays for the current selection.', ...
                'ButtonPushedFcn', @(~, ~) obj.onCompare());
            uibutton(toolbar, 'Text', theme.Icon.Refresh, 'Tooltip', 'Refresh available pairs/samples', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);

            selectionRow = uigridlayout(outer, [1, 1]);
            selectionRow.Layout.Row = 2;
            selectionRow.Padding = theme.Spacing.NonePadding;

            obj.PairModePanel = uipanel(selectionRow, 'BorderType', 'none');
            obj.PairModePanel.Layout.Row = 1;
            obj.PairModePanel.Layout.Column = 1;
            pairLayout = uigridlayout(obj.PairModePanel, [1, 3]);
            pairLayout.ColumnWidth = {240, 240, 240};
            pairLayout.Padding = theme.Spacing.NonePadding;
            obj.PairDropdown = uidropdown(pairLayout, 'Items', {'(no pairs found)'}, ...
                'Tooltip', 'Condition pair, from the last Statistics run.', ...
                'ValueChangedFcn', @(~, ~) obj.onPairChanged());
            obj.ControlSampleDropdown = uidropdown(pairLayout, 'Items', {'(none)'}, ...
                'Tooltip', 'Control-group sample to show.', ...
                'ValueChangedFcn', @(~, ~) obj.refreshImageTypesForPairSelection());
            obj.TreatmentSampleDropdown = uidropdown(pairLayout, 'Items', {'(none)'}, ...
                'Tooltip', 'Treatment-group sample to show.', ...
                'ValueChangedFcn', @(~, ~) obj.refreshImageTypesForPairSelection());

            obj.CustomModePanel = uipanel(selectionRow, 'BorderType', 'none', 'Visible', 'off');
            obj.CustomModePanel.Layout.Row = 1;
            obj.CustomModePanel.Layout.Column = 1;
            customLayout = uigridlayout(obj.CustomModePanel, [1, 1]);
            customLayout.Padding = theme.Spacing.NonePadding;
            obj.SampleListbox = uilistbox(customLayout, 'Multiselect', 'on', 'Items', {}, ...
                'Tooltip', 'Select any samples to compare side by side.', ...
                'ValueChangedFcn', @(~, ~) obj.refreshImageTypesForCustomSelection());

            gridContainer = uipanel(outer, 'BorderType', 'none');
            gridContainer.Layout.Row = 3;
            obj.ImageGrid = flimgui.view.widgets.ImageComparisonGrid(gridContainer);
        end

        function onModeChanged(obj)
            isPairMode = strcmp(obj.ModeDropdown.Value, 'Control vs Treatment');
            obj.PairModePanel.Visible = isPairMode;
            obj.CustomModePanel.Visible = ~isPairMode;
            if isPairMode
                obj.refreshImageTypesForPairSelection();
            else
                obj.refreshImageTypesForCustomSelection();
            end
        end

        function refresh(obj)
            % A StateChanged event may bind another completed run with
            % valid overlays. Do not leave the prior run's images visible
            % while this tab offers selections from the new run.
            obj.ImageGrid.clear();
            pairs = obj.ComparisonService.availablePairs(obj.Session.StatsResults);
            if isempty(pairs)
                obj.PairDropdown.Items = {'(no pairs found)'};
            else
                obj.PairDropdown.Items = pairs;
            end
            obj.onPairChanged(); % also sets ImageTypeDropdown for pair mode

            allLabels = obj.ComparisonService.allSampleLabels();
            obj.SampleListbox.Items = allLabels;
            obj.SampleListbox.Value = {};

            % Only recompute ImageTypeDropdown from whichever mode is
            % currently active - onPairChanged() above already set it
            % correctly for pair mode, and unconditionally calling
            % refreshImageTypesForCustomSelection() here would clobber
            % that with '(none)' (SampleListbox.Value is always {} right
            % after the reset above).
            if strcmp(obj.ModeDropdown.Value, 'Custom Selection')
                obj.refreshImageTypesForCustomSelection();
            end
            if obj.Session.ResultsStale
                obj.Status.setWarning(['Saved overlays belong to the previous run; ' ...
                    'configuration has changed.']);
            elseif isempty(allLabels)
                obj.Status.setIdle('No canonical run overlays loaded.');
            else
                obj.Status.setIdle(sprintf('%d canonical sample(s) available.', numel(allLabels)));
            end
        end

        function onPairChanged(obj)
            pairLabel = obj.PairDropdown.Value;
            if startsWith(pairLabel, '(')
                obj.ControlSampleDropdown.Items = {'(none)'};
                obj.TreatmentSampleDropdown.Items = {'(none)'};
                obj.refreshImageTypesForPairSelection();
                return;
            end
            pairMeta = obj.ComparisonService.pairDetail(obj.Session.StatsResults, pairLabel);
            if isempty(pairMeta)
                obj.ControlSampleDropdown.Items = {'(none)'};
                obj.TreatmentSampleDropdown.Items = {'(none)'};
                obj.refreshImageTypesForPairSelection();
                return;
            end
            ctrlSamples = obj.ComparisonService.samplesForGroup(pairMeta.controlName);
            trtSamples = obj.ComparisonService.samplesForGroup(pairMeta.treatmentName);
            obj.ControlSampleDropdown.Items = obj.itemsOrPlaceholder(ctrlSamples);
            obj.TreatmentSampleDropdown.Items = obj.itemsOrPlaceholder(trtSamples);
            obj.refreshImageTypesForPairSelection();
        end

        function refreshImageTypesForPairSelection(obj)
            labels = {obj.ControlSampleDropdown.Value, obj.TreatmentSampleDropdown.Value};
            obj.setImageTypeItems(obj.unionSuffixesFor(labels));
        end

        function refreshImageTypesForCustomSelection(obj)
            obj.setImageTypeItems(obj.unionSuffixesFor(obj.SampleListbox.Value));
        end

        function setImageTypeItems(obj, suffixes)
            previous = obj.ImageTypeDropdown.Value;
            if isempty(suffixes)
                obj.ImageTypeDropdown.Items = {'(none)'};
                return;
            end
            obj.ImageTypeDropdown.Items = suffixes;
            if ismember(previous, suffixes)
                obj.ImageTypeDropdown.Value = previous;
            end
        end

        function suffixes = unionSuffixesFor(obj, labels)
            suffixes = {};
            for i = 1:numel(labels)
                label = labels{i};
                if isempty(label) || startsWith(label, '(')
                    continue;
                end
                % Stable: keep the display-record order (lifetime figure first).
                suffixes = union(suffixes, obj.ComparisonService.availableImageSuffixes(label), 'stable');
            end
        end

        function items = itemsOrPlaceholder(~, labels)
            if isempty(labels)
                items = {'(none)'};
            else
                items = labels;
            end
        end

        function onCompare(obj)
            imageType = obj.ImageTypeDropdown.Value;
            if startsWith(imageType, '(')
                obj.Status.setError('No saved overlay type available for the current selection.');
                return;
            end
            if strcmp(obj.ModeDropdown.Value, 'Control vs Treatment')
                labels = {obj.ControlSampleDropdown.Value, obj.TreatmentSampleDropdown.Value};
            else
                labels = obj.SampleListbox.Value;
            end
            labels = labels(~cellfun(@(l) isempty(l) || startsWith(l, '('), labels));
            if isempty(labels)
                obj.Status.setError('Select at least one sample to compare.');
                return;
            end
            images = cell(1, numel(labels));
            keep = true(1, numel(labels));
            for i = 1:numel(labels)
                images{i} = obj.ComparisonService.loadImage(labels{i}, imageType);
                keep(i) = ~isempty(images{i});
            end
            if ~any(keep)
                obj.Status.setError(sprintf('No saved "%s" overlay found for the selected sample(s).', imageType));
                obj.ImageGrid.clear();
                return;
            end
            obj.ImageGrid.setImages(images(keep), labels(keep));
            if all(keep)
                obj.Status.setSuccess(sprintf('Showing %d sample(s).', nnz(keep)));
            else
                obj.Status.setSuccess(sprintf('Showing %d of %d sample(s) - some had no saved "%s" overlay.', ...
                    nnz(keep), numel(labels), imageType));
            end
        end
    end
end
