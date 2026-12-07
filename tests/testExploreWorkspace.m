classdef testExploreWorkspace < matlab.uitest.TestCase
    %TESTEXPLOREWORKSPACE Interaction contract for the guided Explore workspace.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testShellUsesStackedPanelsAndContextSelectors(testCase)
            % Break caught: restoring a native secondary-tab shell would make
            % phase navigation inaccessible through the visible selector.
            app = launchFlimGui();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            drawnow;

            testCase.verifyEmpty(findall(app.Figure, 'Type', 'uitabgroup'), ...
                'The visible workspace must not use a native secondary tab group.');
            datasetPanel = app.getTab('Dataset');
            isPanel = isa(datasetPanel, 'matlab.ui.container.Panel');
            testCase.verifyTrue(isPanel);
            if ~isPanel
                return;
            end
            testCase.verifyEqual(char(datasetPanel.Visible), 'on');
            testCase.verifyEqual(app.activePhase(), 'Prepare');

            exploreButton = findobj(app.Figure, 'Tag', 'PhaseExplore');
            testCase.verifyNumElements(exploreButton, 1);
            if isempty(exploreButton)
                return;
            end
            testCase.press(exploreButton);
            testCase.verifyEqual(app.activePhase(), 'Explore');

            selector = findobj(app.Figure, 'Tag', 'PhaseExploreWorkspaceSelector');
            testCase.verifyNumElements(selector, 1);
            if isempty(selector)
                return;
            end
            testCase.choose(selector, 'Results');
            resultsPanel = app.getTab('Results');
            testCase.verifyTrue(isa(resultsPanel, 'matlab.ui.container.Panel'));
            testCase.verifyEqual(char(resultsPanel.Visible), 'on');
            testCase.verifyEqual(char(datasetPanel.Visible), 'off');
        end

        function testSelectedWorkspaceBuildsOnceAndKeepsItsPanelAlias(testCase)
            % Break caught: eager construction or rebuilding after each visit
            % recreates inactive analysis controls and their listeners.
            app = launchFlimGui();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(app.Figure));
            app.Figure.Visible = 'on';
            drawnow;

            resultsPanel = findobj(app.Figure, 'Tag', 'WorkspaceResults');
            testCase.verifyNumElements(resultsPanel, 1);
            if isempty(resultsPanel)
                return;
            end
            testCase.verifyFalse(app.isWorkspaceBuilt('Results'));
            testCase.verifyEmpty(findobj(resultsPanel, 'Tag', 'ExploreWorkspace'), ...
                'Explore must not be constructed until it is selected.');

            app.navigateTo('Results');
            drawnow;
            testCase.verifyTrue(app.isWorkspaceBuilt('Results'));
            sampleListBefore = findobj(resultsPanel, 'Tag', 'ExploreSampleList');
            testCase.verifyNumElements(sampleListBefore, 1);
            if isempty(sampleListBefore)
                return;
            end

            app.navigateTo('Dataset');
            app.navigateTo('Results');
            drawnow;
            sampleListAfter = findobj(resultsPanel, 'Tag', 'ExploreSampleList');
            testCase.verifyEqual(sampleListAfter, sampleListBefore, ...
                'Revisiting Explore must reuse its controller and visible controls.');
        end

        function testResultsDefaultsToOneSelectedCanonicalImage(testCase)
            % Break caught: a dense four-slot grid either wastes space with
            % empty panels or presents several artifacts without an explicit
            % comparison choice.
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            artifacts = testCase.writeOverlayArtifacts(runRoot, 3);

            session = flimgui.model.RunSession();
            exportService = flimgui.controller.CanonicalExportService(session);
            fig = uifigure('Visible', 'on', 'Position', [50 50 1280 840]);
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            parent = uipanel(fig, 'BorderType', 'none', 'Units', 'normalized', ...
                'Position', [0 0 1 1]);
            controller = flimgui.view.tabs.ResultsTab(parent, session, exportService);
            testCase.verifyTrue(ismethod(controller, 'activatePresentation'));
            if ismethod(controller, 'activatePresentation')
                controller.activatePresentation();
            end

            result = testCase.highResResult();
            result.outputRoot = runRoot;
            result.manifest.artifacts = artifacts;
            session.bindLoadedRun(result);
            drawnow;

            axesHandles = findall(parent, 'Type', 'axes');
            populated = axesHandles(arrayfun(@(ax) ~isempty(findall(ax, 'Type', 'image')), axesHandles));
            testCase.verifyNumElements(populated, 1, ...
                'The default Explore surface must show one selected saved image.');
            if numel(populated) ~= 1
                return;
            end
            mainImage = findobj(parent, 'Tag', 'ExploreMainImage');
            testCase.verifyNumElements(mainImage, 1);
            selector = findobj(parent, 'Tag', 'ExploreArtifactSelector');
            testCase.verifyNumElements(selector, 1);
            if isempty(selector)
                return;
            end
            testCase.verifyEqual(numel(selector.Items), 3);
            testCase.choose(selector, selector.Items{2});
            drawnow;
            populatedAfterChoice = axesHandles(arrayfun(@(ax) ...
                ~isempty(findall(ax, 'Type', 'image')), axesHandles));
            testCase.verifyNumElements(populatedAfterChoice, 1);
        end

        function testExploreUsesShortArtifactLabelsAndQuietNormalStatus(testCase)
            % Break caught: artifact IDs and repeated sample prefixes consume
            % the selector, while a second normal-success chip duplicates the
            % shell's CLI status.
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            artifacts = testCase.writeOverlayArtifacts(runRoot, 3);
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.highResResult();
            result.outputRoot = runRoot;
            result.manifest.artifacts = artifacts;
            session.bindLoadedRun(result);
            testCase.settleUi();

            selector = findobj(parent, 'Tag', 'ExploreArtifactSelector');
            sampleList = findobj(parent, 'Tag', 'ExploreSampleList');
            transientStatus = findobj(parent, 'Tag', 'ExploreTransientStatus');
            testCase.verifyNumElements(selector, 1);
            testCase.verifyNumElements(sampleList, 1);
            testCase.verifyNumElements(transientStatus, 1);
            if isempty(selector) || isempty(sampleList) || isempty(transientStatus)
                return;
            end
            testCase.verifyEqual(selector.Items, {'Overlay 1', 'Overlay 2', 'Overlay 3'});
            testCase.verifyEqual(string(selector.ItemsData), ["overlay1", "overlay2", "overlay3"]);
            testCase.verifySubstring(selector.Tooltip, 'overlay1');
            testCase.verifySubstring(selector.Tooltip, 'Image_A_Overlay_1.tiff');
            testCase.verifyTrue(startsWith(string(sampleList.Items{1}), "Image_A"));
            testCase.verifySubstring(sampleList.Items{1}, 'Group_A');
            testCase.verifyEqual(char(transientStatus.Visible), 'off');
            testCase.verifyEmpty(transientStatus.Text);
        end

        function testSelectedSampleKeepsHeadingImageAndDetailsInSync(testCase)
            % Break caught: changing a sample updates its image and details but
            % leaves the prominent heading naming the previous sample.
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            artifactA = testCase.writeSampleOverlayArtifact( ...
                runRoot, 'Image_A', 'OMI_Index_Overlay', 32);
            artifactB = testCase.writeSampleOverlayArtifact( ...
                runRoot, 'Image_B', 'OMI_Index_Overlay', 224);
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.twoSampleHighResResult();
            result.outputRoot = runRoot;
            result.manifest.artifacts = [artifactA, artifactB];
            session.bindLoadedRun(result);
            testCase.settleUi();

            sampleList = findobj(parent, 'Tag', 'ExploreSampleList');
            testCase.choose(sampleList, sampleList.Items{2});
            testCase.settleUi();
            availability = findobj(parent, 'Tag', 'ExploreAvailabilityState');
            identity = findobj(parent, 'Tag', 'ExploreIdentityTable');
            imageHandle = findall(parent, 'Type', 'image');
            testCase.verifyEqual(availability.Text, 'Sample: Image_B');
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Image_B')));
            testCase.verifyNumElements(imageHandle, 1);
            if numel(imageHandle) == 1
                testCase.verifyEqual(uint8(imageHandle.CData(1)), uint8(224));
            end
        end

        function testCellMaskTraceUsesBoundedLeftAlignedValuesAndFullTooltip(testCase)
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            relativePath = "Image_A/very_long_recorded_cell_label_mask_path.tif";
            cells = table("Cell_1", "Image_A", 7, relativePath, ...
                'VariableNames', {'cell_id', 'image_name', 'mask_label', 'mask_path'});
            writetable(cells, fullfile(runRoot, 'SingleCellTable.csv'));
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.highResResult();
            result.outputRoot = runRoot;
            artifact = result.manifest.artifacts(1);
            artifact.id = 'singleCellTable';
            artifact.file = 'SingleCellTable.csv';
            result.manifest.artifacts(end + 1) = artifact;
            session.bindLoadedRun(result);
            testCase.settleUi();

            identity = findobj(parent, 'Tag', 'ExploreIdentityTable');

            testCase.verifyEqual(identity.ColumnWidth, {140, 175});
            styles = identity.StyleConfigurations;
            testCase.verifyEqual(char(styles.Target(1)), 'column');
            testCase.verifyEqual(styles.TargetIndex{1}, 2);
            style = styles.Style(1);
            testCase.verifyEqual(char(style.HorizontalAlignment), 'left');
            testCase.verifyEqual(identity.Data{strcmp(identity.Data(:, 1), 'Mask label'), 2}, 7);
            testCase.verifySubstring(identity.Tooltip, char(relativePath));
        end

        function testUnreadableArtifactStaysVisibleAndLogged(testCase)
            % Break caught: a missing or corrupt saved image briefly shows an
            % error, then a sample change or refresh replaces it with false
            % success while the heading continues to name the prior sample.
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            validArtifact = testCase.writeSampleOverlayArtifact( ...
                runRoot, 'Image_A', 'OMI_Index_Overlay', 32);
            missingArtifact = testCase.unreadableOverlayArtifact( ...
                'missingOverlay', 'Image_B/Image_B_Missing_Overlay.tiff');
            missingArtifact.sampleLabel = 'Image_B';
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.twoSampleHighResResult();
            result.outputRoot = runRoot;
            result.manifest.artifacts = [validArtifact, missingArtifact];
            session.bindLoadedRun(result);
            testCase.settleUi();

            sampleList = findobj(parent, 'Tag', 'ExploreSampleList');
            testCase.choose(sampleList, sampleList.Items{2});
            testCase.settleUi();
            availability = findobj(parent, 'Tag', 'ExploreAvailabilityState');
            status = findobj(parent, 'Tag', 'ExploreTransientStatus');
            testCase.verifyNumElements(status, 1);
            if isempty(status)
                return;
            end
            testCase.verifyEqual(availability.Text, 'Sample: Image_B');
            testCase.verifyEqual(char(status.Visible), 'on');
            testCase.verifySubstring(status.Text, 'Saved image unavailable');
            testCase.verifySubstring(status.Tooltip, 'Image_B_Missing_Overlay.tiff');
            testCase.verifyTrue(any(contains(string({session.LogEntries.message}), ...
                'Saved image unavailable')));
            session.notifyStateChanged();
            testCase.settleUi();
            testCase.verifyEqual(char(status.Visible), 'on');
            testCase.verifySubstring(status.Text, 'Saved image unavailable');
        end

        function testComparisonLogsUnreadableArtifacts(testCase)
            % Break caught: comparison silently skips unreadable artifacts and
            % offers no visible provenance warning to the researcher.
            runRoot = tempname;
            mkdir(runRoot);
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            artifacts = testCase.writeOverlayArtifacts(runRoot, 2);
            badArtifact = testCase.unreadableOverlayArtifact( ...
                'corruptOverlay', 'Image_A/Image_A_Corrupt_Overlay.tiff');
            badPath = fullfile(runRoot, badArtifact.file);
            fid = fopen(badPath, 'w');
            fprintf(fid, 'not a TIFF image');
            fclose(fid);
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.highResResult();
            result.outputRoot = runRoot;
            result.manifest.artifacts = [artifacts, badArtifact];
            session.bindLoadedRun(result);
            testCase.settleUi();

            compareButton = findobj(parent, 'Tag', 'ExploreCompareArtifacts');
            testCase.press(compareButton);
            testCase.settleUi();
            status = findobj(parent, 'Tag', 'ExploreTransientStatus');
            testCase.verifyNumElements(status, 1);
            if isempty(status)
                return;
            end
            testCase.verifyEqual(char(status.Visible), 'on');
            testCase.verifySubstring(status.Text, 'Some saved images unavailable');
            testCase.verifyTrue(any(contains(string({session.LogEntries.message}), ...
                'Comparison image unavailable')));
        end

        function testProvenanceValuesUseBoundedColumns(testCase)
            % Break caught: a long source fingerprint expands the table's
            % automatic value column and hides the recorded count/schema rows.
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            result = testCase.highResResult();
            result.manifest.sourceProvenance.sourceTreeSHA256 = repmat('a', 1, 96);
            session.bindLoadedRun(result);
            testCase.settleUi();

            provenance = findobj(parent, 'Tag', 'ExploreProvenanceTable');
            sourceFiles = strcmp(provenance.Data(:, 1), 'Source files');
            schema = strcmp(provenance.Data(:, 1), 'Manifest schema');
            testCase.verifyEqual(provenance.ColumnWidth, {118, 174});
            testCase.verifyEqual(string(provenance.Data{sourceFiles, 2}), "110");
            testCase.verifyEqual(string(provenance.Data{schema, 2}), "3");
        end

        function testProvenanceTracksSelectedCanonicalCell(testCase)
            % Losing the selected-cell binding or updating only on sample
            % changes would show the wrong segmentation source to the user.
            session = flimgui.model.RunSession();
            exportService = flimgui.controller.CanonicalExportService(session);
            fig = uifigure('Visible', 'off', 'Position', [50 50 1280 840]);
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            parent = uipanel(fig, 'BorderType', 'none', 'Units', 'normalized', ...
                'Position', [0 0 1 1]);
            controller = flimgui.view.tabs.ResultsTab(parent, session, exportService);
            controller.activatePresentation();
            result = testCase.highResResult();
            result.cellNetworkTable.SegmentationMethodUsed = ["classical"; "custom"];
            result.cellNetworkTable.SegmentationAdapterName = ["builtin-highres-classical"; "lab-adapter"];
            result.cellNetworkTable.SegmentationAdapterVersion = ["1.0.0"; "2.5"];
            session.bindLoadedRun(result);
            drawnow;
            provenance = findobj(parent, 'Tag', 'ExploreProvenanceTable');
            versionRow = strcmp(provenance.Data(:, 1), 'Adapter version');
            testCase.verifyTrue(any(versionRow), 'Saved segmentation version must be displayed.');
            if ~any(versionRow), return; end
            testCase.verifyEqual(provenance.Data{versionRow, 2}, '1.0.0');
            testCase.verifySubstring(provenance.Tooltip, 'builtin-highres-classical');

            next = findobj(parent, 'Tag', 'ExploreNextObject');
            next.ButtonPushedFcn(next, []);
            drawnow;
            testCase.verifyEqual(provenance.Data{versionRow, 2}, '2.5');
            testCase.verifySubstring(provenance.Tooltip, 'lab-adapter');
        end

        function testDetailsAreRequestedThroughSeparateSections(testCase)
            % Break caught: permanently rendered inspector/dock content hides
            % the image and conflates distinct canonical details.
            [fig, parent, session, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            session.bindLoadedRun(testCase.highResResult());
            drawnow;

            detailsToggle = findobj(parent, 'Tag', 'ExploreDetailsToggle');
            testCase.verifyNumElements(detailsToggle, 1);
            if isempty(detailsToggle)
                return;
            end
            detailsDrawer = findobj(parent, 'Tag', 'ExploreDetailsDrawer');
            testCase.verifyEqual(char(detailsDrawer.Visible), 'off');
            testCase.press(detailsToggle);
            testCase.verifyEqual(char(detailsDrawer.Visible), 'on');

            selector = findobj(detailsDrawer, 'Tag', 'ExploreDetailsSectionSelector');
            testCase.verifyNumElements(selector, 1);
            if isempty(selector)
                return;
            end
            testCase.verifyEqual(sort(selector.Items), ...
                sort({'Cell', 'QC', 'Provenance', 'Artifacts', 'Log'}));

            testCase.choose(selector, 'Cell');
            cellSection = findobj(detailsDrawer, 'Tag', 'ExploreDetailsCell');
            identity = findobj(cellSection, 'Tag', 'ExploreIdentityTable');
            metricTable = findobj(cellSection, 'Tag', 'ExploreMetricTable');
            nextButton = findobj(cellSection, 'Tag', 'ExploreNextObject');
            testCase.verifyEqual(char(cellSection.Visible), 'on');
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Cell_1')));
            testCase.verifyNumElements(metricTable, 1);
            testCase.verifyNumElements(nextButton, 1);
            if isempty(metricTable) || isempty(nextButton)
                return;
            end
            testCase.verifyEqual(char(nextButton.Enable), 'on');
            testCase.press(nextButton);
            testCase.settleUi();
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Cell_2')));
            omiRow = strcmp(metricTable.Data(:, 1), 'OMI_Index');
            testCase.verifyTrue(any(omiRow));
            if any(omiRow)
                testCase.verifyEqual(metricTable.Data{omiRow, 2}, 0.875);
                testCase.verifyEqual(metricTable.Data{omiRow, 3}, 'dimensionless');
            end

            for section = {'QC', 'Provenance', 'Artifacts', 'Log'}
                testCase.choose(selector, section{1});
                sectionPanel = findobj(detailsDrawer, ...
                    'Tag', ['ExploreDetails', section{1}]);
                testCase.verifyEqual(char(sectionPanel.Visible), 'on');
            end
        end

        function testCompactDrawersAreMutuallyExclusiveWithoutViewportScroll(testCase)
            % Break caught: a fixed-width canvas forces window-level scrolling
            % instead of providing focused, mutually exclusive drawers.
            [fig, parent, ~, ~] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));

            testCase.verifyEmpty(findobj(parent, 'Tag', 'ExploreWorkspaceViewport'), ...
                'Compact Explore must fit the current window without a scrolling canvas.');
            samplesToggle = findobj(parent, 'Tag', 'ExploreSamplesToggle');
            detailsToggle = findobj(parent, 'Tag', 'ExploreDetailsToggle');
            testCase.verifyNumElements(samplesToggle, 1);
            testCase.verifyNumElements(detailsToggle, 1);
            if isempty(samplesToggle) || isempty(detailsToggle)
                return;
            end
            samplesDrawer = findobj(parent, 'Tag', 'ExploreSamplesDrawer');
            detailsDrawer = findobj(parent, 'Tag', 'ExploreDetailsDrawer');

            testCase.verifyEqual(char(samplesDrawer.Visible), 'on', ...
                ['A wide Explore workspace must retain its optional sample rail; ' ...
                 'pre-layout placeholder bounds must not force compact mode.']);

            % Resize alone must enter the compact state. A later click should
            % not be necessary to correct drawers left over from wide mode.
            testCase.press(detailsToggle);
            testCase.verifyEqual(char(detailsDrawer.Visible), 'on');
            fig.Position = [50 50 1024 720];
            testCase.settleUi();
            testCase.verifyEqual(char(samplesDrawer.Visible), 'off');
            testCase.verifyEqual(char(detailsDrawer.Visible), 'off');
            testCase.waitForToolbarLayout(fig, parent);
            testCase.verifyToolbarFitsFigure(fig, parent);

            testCase.press(samplesToggle);
            testCase.verifyEqual(char(samplesDrawer.Visible), 'on');
            testCase.verifyEqual(char(detailsDrawer.Visible), 'off');
            testCase.press(detailsToggle);
            testCase.verifyEqual(char(samplesDrawer.Visible), 'off');
            testCase.verifyEqual(char(detailsDrawer.Visible), 'on');
        end

        function testInactiveResultsDefersRefreshUntilItsPresentationActivates(testCase)
            % Break caught: an inactive analysis controller consumes session
            % events and refreshes controls before the researcher returns.
            [fig, parent, session, controller] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            session.bindLoadedRun(testCase.highResResult());
            drawnow;
            identity = findobj(parent, 'Tag', 'ExploreIdentityTable');
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Cell_1')));

            testCase.verifyTrue(ismethod(controller, 'deactivatePresentation'));
            if ~ismethod(controller, 'deactivatePresentation')
                return;
            end
            controller.deactivatePresentation();
            nextResult = testCase.highResResult();
            nextResult.cellNetworkTable.CellID(1) = "Cell_9";
            session.bindLoadedRun(nextResult);
            drawnow;
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Cell_1')), ...
                'Inactive Results must retain the displayed canonical state until activation.');

            controller.activatePresentation();
            drawnow;
            testCase.verifyTrue(any(strcmp(identity.Data(:, 2), 'Cell_9')));
        end

        function testVisitedAnalysisControllersDeactivateOutsideTheirWorkspace(testCase)
            % Break caught: a hidden analysis panel keeps processing every
            % session StateChanged event after the researcher navigates away.
            app = launchFlimGui();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(app.Figure));
            analysisTitles = {'Results', 'Statistics', 'Compare', 'Clustering', ...
                'Spatial Metabolism', 'Phasor', 'Publication Figure'};
            for idx = 1:numel(analysisTitles)
                title = analysisTitles{idx};
                app.navigateTo(title);
                controller = app.workspaceController(title);
                hasLifecycleHook = ~isempty(controller) && ...
                    ismethod(controller, 'isPresentationActive');
                testCase.verifyTrue(hasLifecycleHook);
                if ~hasLifecycleHook
                    return;
                end
                testCase.verifyTrue(controller.isPresentationActive());
                app.navigateTo('Dataset');
                testCase.verifyFalse(controller.isPresentationActive());
                app.Session.notifyStateChanged();
                testCase.verifyFalse(controller.isPresentationActive());
                app.navigateTo(title);
                testCase.verifyTrue(controller.isPresentationActive());
            end
        end

        function testStaleResultsRemainVisibleWhileCanonicalCopyIsBlocked(testCase)
            % Break caught: stale canonical values disappear, or the GUI
            % exposes an export action that bypasses stale-run protection.
            [fig, parent, session, controller] = testCase.makeActivatedResultsController();
            testCase.addTeardown(@() testExploreWorkspace.deleteIfValid(fig));
            session.bindLoadedRun(testCase.highResResult());
            drawnow;

            availability = findobj(parent, 'Tag', 'ExploreAvailabilityState');
            % Secondary export actions live in the figure-level Actions menu,
            % rather than consuming persistent Explore toolbar width.
            copyButton = findobj(fig, 'Tag', 'ExploreCopyCanonicalArtifact');
            testCase.verifyNumElements(availability, 1);
            testCase.verifyNumElements(copyButton, 1);
            if isempty(availability) || isempty(copyButton)
                return;
            end
            session.ResultsStale = true;
            session.notifyStateChanged();
            drawnow;
            testCase.verifySubstring(lower(availability.Text), 'stale');
            testCase.verifyEqual(char(copyButton.Enable), 'off');
            testCase.verifyTrue(ismethod(controller, 'activatePresentation'));
        end
    end

    methods (Access = private)
        function [fig, parent, session, controller] = makeActivatedResultsController(testCase)
            session = flimgui.model.RunSession();
            exportService = flimgui.controller.CanonicalExportService(session);
            fig = uifigure('Visible', 'on', 'Position', [50 50 1280 840]);
            parent = uipanel(fig, 'BorderType', 'none', 'Units', 'normalized', ...
                'Position', [0 0 1 1]);
            controller = flimgui.view.tabs.ResultsTab(parent, session, exportService);
            testCase.verifyTrue(ismethod(controller, 'activatePresentation'));
            if ismethod(controller, 'activatePresentation')
                controller.activatePresentation();
            end
        end

        function artifacts = writeOverlayArtifacts(~, runRoot, count)
            sampleFolder = fullfile(runRoot, 'Image_A');
            mkdir(sampleFolder);
            imageData = uint8(repmat(uint8(1:64), 64, 1));
            artifacts = repmat(struct('id', '', 'file', '', 'variable', '', ...
                'required', false, 'state', 'completed', 'reason', '', ...
                'kind', 'overlay', 'sampleLabel', 'Image_A'), 1, count);
            for idx = 1:count
                fileName = sprintf('Image_A_Overlay_%d.tiff', idx);
                imwrite(imageData, fullfile(sampleFolder, fileName));
                artifacts(idx).id = sprintf('overlay%d', idx);
                artifacts(idx).file = fullfile('Image_A', fileName);
            end
        end

        function artifact = writeSampleOverlayArtifact(~, runRoot, sampleLabel, description, intensity)
            sampleFolder = fullfile(runRoot, sampleLabel);
            if ~isfolder(sampleFolder)
                mkdir(sampleFolder);
            end
            fileName = sprintf('%s_%s.tiff', sampleLabel, description);
            imageData = uint8(ones(32, 32) * intensity);
            imwrite(imageData, fullfile(sampleFolder, fileName));
            artifact = struct('id', sprintf('%s_%s', sampleLabel, description), ...
                'file', fullfile(sampleLabel, fileName), 'variable', '', ...
                'required', false, 'state', 'completed', 'reason', '', ...
                'kind', 'overlay', 'sampleLabel', sampleLabel);
        end

        function artifact = unreadableOverlayArtifact(~, id, relativeFile)
            artifact = struct('id', id, 'file', relativeFile, 'variable', '', ...
                'required', false, 'state', 'completed', 'reason', '', ...
                'kind', 'overlay', 'sampleLabel', 'Image_A');
        end

        function result = highResResult(~)
            cellNetworkTable = table( ...
                ["Cell_1"; "Cell_2"], ["Image_A"; "Image_A"], ...
                [0.125; 0.875], [4.5; 9.25], ...
                'VariableNames', {'CellID', 'ImageLabel', 'OMI_Index', 'CellArea_um2'});
            groupAssignments = table("Image_A", "Group_A", true, ...
                'VariableNames', {'SampleLabel', 'GroupID', 'IsAssigned'});
            artifacts = struct('id', 'cellNetworkTable', ...
                'file', 'CellNetworkTable.mat', 'variable', 'cellNetworkTable', ...
                'required', true, 'state', 'completed', 'reason', '');
            manifest = struct('schemaVersion', 3, 'status', 'completed', ...
                'resolutionMode', 'highres', 'artifacts', artifacts, ...
                'sourceProvenance', struct('apiVersion', '1.0.0', ...
                'sourceTreeSHA256', 'abc123', 'sourceFileCount', 110), ...
                'environment', struct('matlabRelease', '2025b'));
            result = struct('status', 'completed', 'mode', 'highres', ...
                'outputRoot', tempdir, 'manifest', manifest, ...
                'cellNetworkTable', cellNetworkTable, ...
                'groupAssignments', groupAssignments, ...
                'config', struct('datasetRoot', tempdir));
        end

        function result = twoSampleHighResResult(testCase)
            result = testCase.highResResult();
            result.cellNetworkTable = table( ...
                ["Cell_A"; "Cell_B"], ["Image_A"; "Image_B"], ...
                [0.125; 0.875], [4.5; 9.25], ...
                'VariableNames', {'CellID', 'ImageLabel', 'OMI_Index', 'CellArea_um2'});
            result.groupAssignments = table(["Image_A"; "Image_B"], ...
                ["Group_A"; "Group_B"], [true; true], ...
                'VariableNames', {'SampleLabel', 'GroupID', 'IsAssigned'});
        end

        function settleUi(~)
            drawnow;
            % MATLAB's web-backed uifigure completes a native resize after
            % the SizeChanged event; allow the observed layout round trip
            % before asserting pixel bounds, without adding production polling.
            pause(0.35);
            drawnow;
        end

        function waitForToolbarLayout(~, fig, parent)
            % The web-backed child bounds can lag the figure's resize event.
            % Wait only for the original bounds condition, then let the
            % unchanged assertions below report any persistent overflow.
            tags = {'ExploreSamplesToggle', 'ExploreDetailsToggle', ...
                'ExploreArtifactSelector', 'ExploreCompareArtifacts'};
            started = tic;
            while toc(started) < 5
                drawnow;
                fits = true;
                for idx = 1:numel(tags)
                    control = findobj(parent, 'Tag', tags{idx});
                    if numel(control) ~= 1
                        fits = false;
                        break;
                    end
                    bounds = getpixelposition(control, true);
                    fits = fits && all(isfinite(bounds)) && ...
                        bounds(1) >= 0 && bounds(2) >= 0 && ...
                        bounds(1) + bounds(3) <= fig.Position(3) && ...
                        bounds(2) + bounds(4) <= fig.Position(4);
                end
                if fits
                    return;
                end
                pause(0.05);
            end
        end

        function verifyToolbarFitsFigure(testCase, fig, parent)
            tags = {'ExploreSamplesToggle', 'ExploreDetailsToggle', ...
                'ExploreArtifactSelector', 'ExploreCompareArtifacts'};
            for idx = 1:numel(tags)
                control = findobj(parent, 'Tag', tags{idx});
                testCase.verifyNumElements(control, 1);
                if isempty(control)
                    continue;
                end
                bounds = getpixelposition(control, true);
                testCase.verifyGreaterThanOrEqual(bounds(1), 0);
                testCase.verifyGreaterThanOrEqual(bounds(2), 0);
                testCase.verifyLessThanOrEqual(bounds(1) + bounds(3), fig.Position(3));
                testCase.verifyLessThanOrEqual(bounds(2) + bounds(4), fig.Position(4));
            end
        end
    end

    methods (Static, Access = private)
        function deleteIfValid(figureHandle)
            if ~isempty(figureHandle) && isvalid(figureHandle)
                delete(figureHandle);
            end
        end
    end
end
