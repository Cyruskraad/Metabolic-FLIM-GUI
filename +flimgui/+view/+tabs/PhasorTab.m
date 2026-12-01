classdef PhasorTab < handle
    %PHASORTAB Renderer for canonical CLI PhasorCoordinates.mat data.
    %   The GUI never derives G/S coordinates or changes their precision.

    properties (Access = private)
        Session
        ChannelDropdown
        Status
        DisclosureLabel
        PlotButton
        ScatterPanel
        ResultsTableView
        Presentation
    end

    methods
        function obj = PhasorTab(parentTab, ~, ~, session)
            obj.Session = session;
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
            outer = uigridlayout(parentTab, [2, 1]);
            outer.RowHeight = {theme.Spacing.ToolbarRowHeight, '1x'};
            theme.applyPageDefaults(outer);

            toolbar = uigridlayout(outer, [1, 4]);
            toolbar.ColumnWidth = {220, 190, '1x', 36};
            toolbar.Padding = theme.Spacing.NonePadding;
            source = uidropdown(toolbar, 'Items', {'Canonical CLI phasor artifact'}, ...
                'Enable', 'off', 'Tag', 'PhasorArtifactSource', ...
                'Tooltip', 'Coordinates are loaded from PhasorCoordinates.mat.');
            source.Value = source.Items{1};
            obj.ChannelDropdown = uidropdown(toolbar, ...
                'Items', {'Both Channels (NADH + FAD)', 'NADH Only', 'FAD Only'}, ...
                'Tooltip', 'Filter the saved canonical coordinates by channel.');
            obj.Status = flimgui.view.widgets.StatusChip(toolbar);
            uibutton(toolbar, 'Text', theme.Icon.Refresh, ...
                'Tooltip', 'Refresh loaded artifact state', ...
                'ButtonPushedFcn', @(~, ~) obj.refresh());

            content = uigridlayout(outer, [1, 2]);
            content.Layout.Row = 2;
            content.ColumnWidth = {320, '1x'};
            content.Padding = theme.Spacing.NonePadding;

            sidebar = uipanel(content, 'Title', 'Provenance');
            sidebar.Layout.Column = 1;
            sidebarLayout = uigridlayout(sidebar, [2, 1]);
            sidebarLayout.RowHeight = {'1x', 36};
            obj.DisclosureLabel = uilabel(sidebarLayout, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top', ...
                'FontSize', theme.Font.SizeCaption, ...
                'FontColor', theme.Color.TextSecondary, ...
                'Tag', 'PhasorProvenanceDisclosure');
            obj.PlotButton = uibutton(sidebarLayout, ...
                'Text', 'Render CLI Phasor', 'FontWeight', 'bold', ...
                'Tag', 'RenderCliPhasorButton', ...
                'Tooltip', 'Plot saved CLI G/S coordinates without recomputation.', ...
                'ButtonPushedFcn', @(~, ~) obj.onPlot());

            main = uigridlayout(content, [2, 1]);
            main.Layout.Column = 2;
            main.RowHeight = {'1x', 220};
            main.Padding = theme.Spacing.NonePadding;
            scatterContainer = uipanel(main, 'Title', 'Canonical Phasor Coordinates');
            scatterLayout = uigridlayout(scatterContainer, [1, 1]);
            scatterLayout.Padding = theme.Spacing.TightPadding;
            obj.ScatterPanel = flimgui.view.widgets.ScatterPlotPanel(scatterLayout);
            tableContainer = uipanel(main, 'Title', 'Canonical Coordinate Rows');
            obj.ResultsTableView = flimgui.view.widgets.DynamicTableView(tableContainer);
        end

        function refresh(obj)
            % A StateChanged event can bind another completed run that also
            % has phasor coordinates. Clear the prior rendering before B is
            % available to render, preventing an A plot under B provenance.
            obj.clearRenderedArtifact();
            rateText = 'not recorded';
            if isfield(obj.Session.Manifest, 'config') && ...
                    isfield(obj.Session.Manifest.config, 'phasor') && ...
                    isfield(obj.Session.Manifest.config.phasor, 'laserRepRateMHz')
                rateText = sprintf('%g MHz', ...
                    obj.Session.Manifest.config.phasor.laserRepRateMHz);
            end
            obj.DisclosureLabel.Text = sprintf(['Artifact-backed view. Coordinates are loaded ' ...
                'unchanged from PhasorCoordinates.mat; the GUI does not derive or recalculate G/S. ' ...
                'The CLI records laser repetition rate as %s.'], rateText);
            available = isfield(obj.Session.LoadedRun, 'phasorCoordinates') && ...
                flimgui.model.PhasorDataAdapter.isCanonicalArtifact( ...
                obj.Session.LoadedRun.phasorCoordinates);
            if available
                obj.PlotButton.Enable = 'on';
                if obj.Session.ResultsStale
                    obj.Status.setWarning(['Canonical phasor coordinates belong to the previous run; ' ...
                        'configuration has changed.']);
                else
                    obj.Status.setIdle('Canonical phasor artifact available.');
                end
            else
                obj.PlotButton.Enable = 'off';
                obj.Status.setWarning(['No canonical PhasorCoordinates.mat artifact is loaded. ' ...
                    'Enable phasor analysis in Config and run the full pipeline.']);
            end
        end

        function onPlot(obj)
            try
                artifact = obj.Session.LoadedRun.phasorCoordinates;
                [GS, channelIdx, hover, channelNames] = ...
                    flimgui.model.PhasorDataAdapter.stackCanonicalArtifact( ...
                    artifact, obj.ChannelDropdown.Value);
                if isempty(channelNames) || isempty(GS)
                    error('flimgui:emptyPhasorArtifact', ...
                        'The saved artifact has no finite points for this channel selection.');
                end
                obj.ScatterPanel.plotClusters(GS, channelIdx, hover, ...
                    'XLabel', 'G (CLI)', 'YLabel', 'S (CLI)', ...
                    'SeriesLabels', channelNames);
                obj.drawSemicircleOverlay();
                channel = string(channelNames(channelIdx))';
                rows = table(channel(:), string(hover(:)), GS(:, 1), GS(:, 2), ...
                    'VariableNames', {'Channel', 'ArtifactRow', 'G', 'S'});
                [data, names] = flimgui.model.TableAdapter.fromPlainTable(rows);
                obj.ResultsTableView.setData(data, names);
                obj.Status.setSuccess(sprintf( ...
                    'Rendered %d saved coordinate(s) from %d channel(s).', ...
                    size(GS, 1), numel(channelNames)));
            catch ME
                obj.Status.setError(ME.message);
            end
        end

        function drawSemicircleOverlay(obj)
            % Visual reference only; no artifact value is transformed.
            ax = obj.ScatterPanel.getAxes();
            t = linspace(0, pi, 200);
            hold(ax, 'on');
            plot(ax, 0.5 + 0.5 * cos(t), 0.5 * sin(t), '-', ...
                'Color', flimgui.view.AppTheme.Color.TextSecondary, ...
                'LineWidth', 1.25, 'HandleVisibility', 'off');
            hold(ax, 'off');
            axis(ax, 'equal');
            xlim(ax, [-0.05 1.05]);
            ylim(ax, [-0.05 0.55]);
        end

        function clearRenderedArtifact(obj)
            obj.ScatterPanel.clear();
            obj.ResultsTableView.setData({}, {});
        end
    end
end
