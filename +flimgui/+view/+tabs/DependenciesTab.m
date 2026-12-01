classdef DependenciesTab < handle
    %DEPENDENCIESTAB Guarded environment/dependency presentation.
    %   The opt-in Cellpose probe and native folder chooser are synchronous;
    %   every post-boundary write therefore verifies that the GUI is alive.

    properties
        % Test seam for lifecycle coverage; default remains the native chooser.
        ChooseSegmentationFolderFcn = []
    end

    properties (Access = private)
        Parent
        Session
        DependencyCheckService
        StatusTable
        SegDepLabel
        RefreshButton
        TestCellposeButton
        BrowseSegDepButton
        Activation
        Busy (1,1) logical = false
        RefreshPending (1,1) logical = false
    end

    methods
        function obj = DependenciesTab(parentTab, dependencyCheckService, session)
            obj.Parent = parentTab;
            obj.Session = session;
            obj.DependencyCheckService = dependencyCheckService;
            obj.Activation = flimgui.view.PresentationActivation();
            obj.buildUI(parentTab);
            obj.refresh();
            obj.Session.addPresentationListener('StateChanged', @(~,~) obj.onSessionChanged());
        end

        function activatePresentation(obj)
            pending = obj.Activation.activate();
            if pending || obj.RefreshPending
                obj.RefreshPending = false;
                obj.refresh();
            end
        end

        function deactivatePresentation(obj)
            obj.Activation.deactivate();
        end
    end

    methods (Access = private)
        function buildUI(obj, parentTab)
            theme = flimgui.view.AppTheme;
            outer = uigridlayout(parentTab, [5, 1]);
            outer.RowHeight = {36, '1x', 80, 55, 65};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 3]);
            toolbar.ColumnWidth = {100, 170, '1x'};
            toolbar.Layout.Row = 1;
            toolbar.Padding = theme.Spacing.NonePadding;
            obj.RefreshButton = uibutton(toolbar, 'Text', [theme.Icon.Refresh, ' Refresh'], ...
                'Tag', 'DependenciesRefreshButton', ...
                'Tooltip', 'Re-run environment, toolbox, Cellpose, and segmentation-folder checks.', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());
            obj.TestCellposeButton = uibutton(toolbar, 'Text', 'Test Cellpose (slow)', ...
                'Tag', 'DependenciesTestCellposeButton', ...
                'Tooltip', 'Attempts a Cellpose construction. It can take a while and may initialize Python.', ...
                'ButtonPushedFcn', @(~, ~) obj.onTestCellpose());

            tableContainer = uipanel(outer, 'Title', 'Environment status');
            tableContainer.Layout.Row = 2;
            tableLayout = uigridlayout(tableContainer, [1, 1]);
            tableLayout.Padding = theme.Spacing.PanelPadding;
            obj.StatusTable = uitable(tableLayout, 'Tag', 'DependenciesStatusTable', ...
                'Data', {}, 'ColumnName', {'Check', 'Status', 'Detail'});

            segDepContainer = uipanel(outer, 'Title', 'High-res AI segmentation dependency folder');
            segDepContainer.Layout.Row = 3;
            segDepLayout = uigridlayout(segDepContainer, [1, 2]);
            segDepLayout.ColumnWidth = {'1x', 140};
            obj.SegDepLabel = uilabel(segDepLayout, 'Tag', 'DependenciesSegmentationDetail', ...
                'Text', '', 'WordWrap', 'on');
            obj.BrowseSegDepButton = uibutton(segDepLayout, 'Text', 'Browse...', ...
                'Tag', 'DependenciesBrowseSegDepButton', ...
                'Tooltip', 'Select the folder containing the U-Net high-res segmentation MATLAB files.', ...
                'ButtonPushedFcn', @(~, ~) obj.onBrowseSegDep());

            noteLabel = uilabel(outer, 'Text', ...
                ['A missing or broken AI dependency makes AI segmentation fail closed by default. ' ...
                 'To use classical segmentation, explicitly select the classical method for the ' ...
                 'relevant branch in Essential or Advanced settings before running the pipeline.'], ...
                'FontAngle', 'italic', 'FontColor', theme.Color.TextSecondary, 'WordWrap', 'on');
            noteLabel.Layout.Row = 4;
            editing = uilabel(outer, 'Tag', 'PrepareUnsupportedEditing', 'WordWrap', 'on', ...
                'Text', ['Manual segmentation and scientific ROI editing are unavailable in this GUI. ' ...
                'Raw-data preview and completed canonical results remain available. ' ...
                'Configure supported segmentation through Essential or Advanced settings, then Apply and Review.']);
            editing.Layout.Row = 5;
        end

        function refresh(obj)
            if ~obj.uiAlive() || obj.Busy
                return;
            end
            if obj.isRunActive()
                obj.showDeferredPresentation();
                return;
            end
            obj.RefreshPending = false;
            obj.syncActionState();
            report = obj.DependencyCheckService.checkAll();
            if ~obj.uiAlive()
                return;
            end
            rows = {};
            for i = 1:numel(report.toolboxes)
                item = report.toolboxes(i);
                rows(end + 1, :) = {item.name, obj.statusText(item.ok), item.detail}; %#ok<AGROW>
            end
            cellpose = report.cellpose;
            rows(end + 1, :) = {'Cellpose (class)', obj.statusText(cellpose.classPresent), ...
                obj.cellposeDetail(cellpose)};
            obj.StatusTable.Data = rows;

            theme = flimgui.view.AppTheme;
            segInfo = report.segmentationDependency;
            if segInfo.found
                obj.SegDepLabel.Text = sprintf('%s FOUND (%d .m file(s)): %s  (source: %s)', ...
                    theme.Icon.Success, segInfo.fileCount, segInfo.folder, segInfo.source);
                obj.SegDepLabel.FontColor = theme.Color.Success;
            elseif isempty(segInfo.folder)
                if isempty(segInfo.detail)
                    obj.SegDepLabel.Text = 'High-resolution dependency is unresolved. Apply settings and run Review to resolve it.';
                else
                    obj.SegDepLabel.Text = segInfo.detail;
                end
                obj.SegDepLabel.FontColor = theme.Color.TextSecondary;
            else
                obj.SegDepLabel.Text = sprintf(['%s MISSING: %s  (source: %s) - high-res AI segmentation ' ...
                    'fails closed by default. Select classical explicitly in Essential or Advanced settings if appropriate.'], ...
                    theme.Icon.Warning, segInfo.folder, segInfo.source);
                obj.SegDepLabel.FontColor = theme.Color.Warning;
            end
            obj.syncActionState();
        end

        function onSessionChanged(obj)
            if ~obj.uiAlive()
                return;
            end
            if obj.isRunActive()
                obj.RefreshPending = true;
                if obj.Activation.requestRefresh()
                    obj.showDeferredPresentation();
                end
                return;
            end
            if ~obj.Activation.requestRefresh()
                obj.RefreshPending = true;
                return;
            end
            if obj.Busy
                obj.RefreshPending = true;
            else
                obj.RefreshPending = false;
                obj.refresh();
            end
        end

        function onTestCellpose(obj)
            if ~obj.uiAlive() || obj.Busy || obj.isRunActive()
                return;
            end
            obj.Busy = true;
            finishBusy = onCleanup(@() obj.finishBusy());
            obj.syncActionState();
            obj.TestCellposeButton.Text = 'Testing...';
            drawnow;
            try
                info = obj.DependencyCheckService.testCellpose();
            catch ME
                info = struct('ok', false, 'detail', ME.message);
            end
            if ~obj.uiAlive() || obj.isRunActive()
                obj.RefreshPending = true;
                return;
            end
            fig = ancestor(obj.TestCellposeButton, 'figure');
            if info.ok
                uialert(fig, info.detail, 'Cellpose Test: OK', 'Icon', 'success');
            else
                uialert(fig, info.detail, 'Cellpose Test: Failed', 'Icon', 'warning');
            end
            obj.Session.log('info', 'Cellpose test: %s', info.detail);
        end

        function onBrowseSegDep(obj)
            if ~obj.uiAlive() || obj.Busy || obj.isRunActive()
                return;
            end
            obj.Busy = true;
            finishBusy = onCleanup(@() obj.finishBusy());
            obj.syncActionState();
            if isempty(obj.ChooseSegmentationFolderFcn)
                selected = uigetdir(pwd, 'Select the U-Net segmentation dependency folder');
            else
                selected = obj.ChooseSegmentationFolderFcn();
            end
            if ~obj.uiAlive()
                return;
            end
            if obj.isRunActive()
                obj.RefreshPending = true;
                return;
            end
            if isequal(selected, 0) || isempty(selected)
                return;
            end
            if isempty(obj.Session.Config)
                obj.Session.log('warning', ...
                    'No configuration loaded yet — visit Essential or Advanced settings first.');
                return;
            end
            obj.DependencyCheckService.setSegmentationDependencyDir(char(selected));
            if obj.uiAlive()
                obj.RefreshPending = true;
            end
        end

        function finishBusy(obj)
            obj.Busy = false;
            if ~obj.uiAlive()
                return;
            end
            obj.TestCellposeButton.Text = 'Test Cellpose (slow)';
            if obj.isRunActive()
                obj.RefreshPending = true;
                if obj.Activation.isActive()
                    obj.showDeferredPresentation();
                end
                return;
            end
            obj.syncActionState();
            if obj.RefreshPending && obj.Activation.isActive()
                obj.RefreshPending = false;
                obj.refresh();
            end
        end

        function showDeferredPresentation(obj)
            if ~obj.uiAlive()
                return;
            end
            obj.RefreshPending = true;
            obj.StatusTable.Data = {'Environment checks', 'DEFERRED', ...
                'Checks deferred until run finishes.'};
            obj.SegDepLabel.Text = 'Checks deferred until run finishes.';
            obj.SegDepLabel.FontColor = flimgui.view.AppTheme.Color.TextSecondary;
            obj.syncActionState();
        end

        function syncActionState(obj)
            if ~obj.uiAlive()
                return;
            end
            enabled = ~obj.Busy && ~obj.isRunActive();
            state = obj.onOff(enabled);
            obj.RefreshButton.Enable = state;
            obj.TestCellposeButton.Enable = state;
            obj.BrowseSegDepButton.Enable = state;
        end

        function tf = isRunActive(obj)
            tf = obj.Session.RunStatus == "running";
        end

        function value = onOff(~, tf)
            if tf
                value = 'on';
            else
                value = 'off';
            end
        end

        function detail = cellposeDetail(~, cellpose)
            pythonVersion = '';
            pythonStatus = '';
            if isfield(cellpose, 'pythonVersion')
                pythonVersion = char(string(cellpose.pythonVersion));
            end
            if isfield(cellpose, 'pythonStatus')
                pythonStatus = char(string(cellpose.pythonStatus));
            end
            if cellpose.classPresent
                detail = sprintf('Cellpose MATLAB class available. Python: %s (status: %s).', ...
                    pythonVersion, pythonStatus);
            else
                detail = sprintf(['Cellpose MATLAB class is unavailable; AI Cellpose use fails closed. ' ...
                    'Select classical segmentation explicitly if appropriate. Python: %s (status: %s).'], ...
                    pythonVersion, pythonStatus);
            end
        end

        function txt = statusText(~, ok)
            if ok
                txt = 'OK';
            else
                txt = 'MISSING';
            end
        end

        function tf = uiAlive(obj)
            tf = ~isempty(obj.Parent) && isvalid(obj.Parent) && ...
                ~isempty(obj.RefreshButton) && isvalid(obj.RefreshButton) && ...
                ~isempty(obj.TestCellposeButton) && isvalid(obj.TestCellposeButton) && ...
                ~isempty(obj.BrowseSegDepButton) && isvalid(obj.BrowseSegDepButton) && ...
                obj.Session.PresentationNotificationsActive;
        end
    end
end
