classdef testManifestArtifactBoundary < matlab.unittest.TestCase
    %TESTMANIFESTARTIFACTBOUNDARY Presentation clients consume only the
    % completed artifact entries explicitly declared by a loaded run.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        ScratchRoot
        Gateway
        Session
    end

    methods (TestClassSetup)
        function addGuiPath(testCase)
            if isempty(which('flimgui.model.RunSession'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createCompletedRunRoot(testCase)
            testCase.ScratchRoot = tempname;
            mkdir(testCase.ScratchRoot);
            testCase.addTeardown(@() rmdir(testCase.ScratchRoot, 's'));

            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'The finalized CLI checkout is required.');
            testCase.Gateway = flimgui.controller.PipelineGateway(pipelineRoot);
            testCase.Session = flimgui.model.RunSession();
        end
    end

    methods (Test)
        function testComparisonLoadsOnlyCompletedDeclaredOverlay(testCase)
            label = 'Sample A';
            declaredImage = uint8([1 2; 3 4]);
            declaredFolder = fullfile(testCase.ScratchRoot, 'canonical-images');
            mkdir(declaredFolder);
            imwrite(declaredImage, fullfile(declaredFolder, 'nonstandard-overlay.tiff'));

            inferredFolder = fullfile(testCase.ScratchRoot, matlab.lang.makeValidName(label));
            mkdir(inferredFolder);
            imwrite(uint8([9 9; 9 9]), fullfile(inferredFolder, 'Sample_A_Masks.tiff'));

            artifacts = [ ...
                testCase.artifact('declaredOverlay', ...
                    fullfile('canonical-images', 'nonstandard-overlay.tiff'), ...
                    'completed', 'overlay', label), ...
                testCase.artifact('skippedOverlay', ...
                    fullfile('Sample_A', 'Sample_A_Masks.tiff'), ...
                    'skipped', 'overlay', label)];
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.ComparisonService(testCase.Gateway, testCase.Session);

            imageTypes = service.availableImageSuffixes(label);
            testCase.verifyEqual(imageTypes, {'nonstandard-overlay.tiff'});
            testCase.verifyEqual(service.loadImage(label, 'nonstandard-overlay.tiff'), declaredImage);
            testCase.verifyEmpty(service.loadImage(label, 'Masks.tiff'));
        end

        function testPreviewLoadsCompletedDeclaredOverlay(testCase)
            label = 'Sample A';
            declaredImage = uint8([10 20; 30 40]);
            declaredFolder = fullfile(testCase.ScratchRoot, 'declared-by-manifest');
            mkdir(declaredFolder);
            imwrite(declaredImage, fullfile(declaredFolder, 'overlay-from-cli.tiff'));

            inferredFolder = fullfile(testCase.ScratchRoot, matlab.lang.makeValidName(label));
            mkdir(inferredFolder);
            imwrite(uint8([255 0; 0 255]), fullfile(inferredFolder, 'Sample_A_Masks.tiff'));

            artifacts = [ ...
                testCase.artifact('declaredOverlay', ...
                    fullfile('declared-by-manifest', 'overlay-from-cli.tiff'), ...
                    'completed', 'overlay', label), ...
                testCase.artifact('skippedOverlay', ...
                    fullfile('Sample_A', 'Sample_A_Masks.tiff'), ...
                    'skipped', 'overlay', label)];
            testCase.bindCompletedManifest(artifacts);
            testCase.Session.GroupAssignments = table(string(label), "Group", ...
                'VariableNames', {'SampleLabel', 'GroupID'});

            previewService = flimgui.controller.SegmentationPreviewService( ...
                testCase.Gateway, testCase.Session);
            figureHandle = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(figureHandle));
            flimgui.view.tabs.PreviewTab(figureHandle, previewService, testCase.Session); %#ok<NASGU>
            drawnow;

            loadButton = findobj(figureHandle, 'Tag', 'LoadSavedOverlayButton');
            loadButton.ButtonPushedFcn(loadButton, []);
            drawnow;
            images = findall(figureHandle, 'Type', 'image');
            testCase.verifyTrue(any(arrayfun(@(imageHandle) ...
                isequal(imageHandle.CData, declaredImage), images)));
        end

        function testPreviewDisablesCanonicalOverlayWhenDatasetIsStale(testCase)
            label = 'Sample A';
            staleImage = uint8([11 22; 33 44]);
            declaredFolder = fullfile(testCase.ScratchRoot, 'declared-by-manifest');
            mkdir(declaredFolder);
            imwrite(staleImage, fullfile(declaredFolder, 'overlay-from-cli.tiff'));
            artifacts = testCase.artifact('declaredOverlay', ...
                fullfile('declared-by-manifest', 'overlay-from-cli.tiff'), ...
                'completed', 'overlay', label);
            testCase.bindCompletedManifest(artifacts);
            testCase.Session.GroupAssignments = table(string(label), "Group", ...
                'VariableNames', {'SampleLabel', 'GroupID'});
            testCase.Session.ResultsStale = true;

            previewService = flimgui.controller.SegmentationPreviewService( ...
                testCase.Gateway, testCase.Session);
            figureHandle = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(figureHandle));
            flimgui.view.tabs.PreviewTab(figureHandle, previewService, testCase.Session); %#ok<NASGU>
            drawnow;

            loadButton = findobj(figureHandle, 'Tag', 'LoadSavedOverlayButton');
            testCase.verifyEqual(char(loadButton.Enable), 'off');
            testCase.verifySubstring(loadButton.Tooltip, 'stale');
            loadButton.ButtonPushedFcn(loadButton, []);
            drawnow;
            images = findall(figureHandle, 'Type', 'image');
            testCase.verifyFalse(any(arrayfun(@(imageHandle) ...
                isequal(imageHandle.CData, staleImage), images)));
        end

        function testCompareTabClearsRenderedOverlaysAfterLoadingDifferentRun(testCase)
            runARoot = fullfile(testCase.ScratchRoot, 'run-A');
            runBRoot = fullfile(testCase.ScratchRoot, 'run-B');
            mkdir(runARoot);
            mkdir(runBRoot);
            mkdir(fullfile(runARoot, 'overlays'));
            mkdir(fullfile(runBRoot, 'overlays'));
            imwrite(uint8([1 2; 3 4]), fullfile(runARoot, 'overlays', 'sample-a.tiff'));
            imwrite(uint8([5 6; 7 8]), fullfile(runBRoot, 'overlays', 'sample-b.tiff'));
            testCase.bindComparisonRunAt(runARoot, ...
                testCase.artifact('overlayA', fullfile('overlays', 'sample-a.tiff'), ...
                    'completed', 'overlay', 'Sample A'), 'Sample A');

            appFigure = uifigure('Visible', 'off');
            testCase.addTeardown(@() deleteIfValid(appFigure));
            service = flimgui.controller.ComparisonService(testCase.Gateway, testCase.Session);
            flimgui.view.tabs.CompareTab(appFigure, service, testCase.Session); %#ok<NASGU>
            modeDropdown = findobj(appFigure, 'Type', 'uidropdown', ...
                'Tooltip', 'Choose how to pick the samples to compare.');
            modeDropdown.Value = 'Custom Selection';
            modeDropdown.ValueChangedFcn(modeDropdown, []);
            sampleListbox = findobj(appFigure, 'Type', 'uilistbox');
            sampleListbox.Value = {'Sample A'};
            sampleListbox.ValueChangedFcn(sampleListbox, []);
            compareButton = findobj(appFigure, 'Type', 'uibutton', 'Text', 'Compare');
            compareButton.ButtonPushedFcn(compareButton, []);
            drawnow;
            testCase.verifyNumElements(findall(appFigure, 'Type', 'image'), 1);

            testCase.bindComparisonRunAt(runBRoot, ...
                testCase.artifact('overlayB', fullfile('overlays', 'sample-b.tiff'), ...
                    'completed', 'overlay', 'Sample B'), 'Sample B');
            drawnow;

            testCase.verifyEmpty(findall(appFigure, 'Type', 'image'));
        end

        function testStatsIgnoresUndeclaredWorkbook(testCase)
            summary = table(42, 'VariableNames', {'ExactValue'});
            writetable(summary, fullfile(testCase.ScratchRoot, 'Statistical_Results.xlsx'), ...
                'Sheet', 'Summary');

            artifacts = testCase.artifact('statsWorkbook', 'Statistical_Results.xlsx', ...
                'skipped', 'file', '');
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.StatsService(testCase.Gateway, testCase.Session);

            loaded = service.computeSummaryTable(struct());
            testCase.verifyEqual(height(loaded), 0);
        end

        function testStatsReadsCompletedDeclaredWorkbook(testCase)
            summary = table(42, 'VariableNames', {'ExactValue'});
            writetable(summary, fullfile(testCase.ScratchRoot, 'Statistical_Results.xlsx'), ...
                'Sheet', 'Summary');

            artifacts = testCase.artifact('statsWorkbook', 'Statistical_Results.xlsx', ...
                'completed', 'file', '');
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.StatsService(testCase.Gateway, testCase.Session);

            loaded = service.computeSummaryTable(struct());
            testCase.verifyEqual(loaded.ExactValue, 42);
        end

        function testStatsReadsDeclaredAcquisitionAwareContrasts(testCase)
            % December 2026: the Statistics view shows the CLI's field- and
            % dish-aware contrasts read from the declared CSV, without
            % recomputation, and omits rows for per-channel intensity columns
            % listed in the run's reporting record.
            contrasts = table(["TauAvAmp_NADH"; "NADH_Intensity_au"], ["Synth"; "Synth"], ...
                [0.0291694; 12.5], [-0.000998; 1], [0.059335; 20], [0.255253; 0.1], ...
                [32.51109; 2], [4; 4], [0.031698; 3], [6; 6], [0.181573; 0.5], ...
                [7; 7], ...
                'VariableNames', {'Variable', 'ConditionLabel', 'LmmEstimate', ...
                'LmmCILower', 'LmmCIUpper', 'ICC', 'DesignEffect', 'NDishesControl', ...
                'DishEstimate', 'DishDF', 'DishP', 'NotDisplayed'});
            writetable(contrasts, fullfile(testCase.ScratchRoot, 'AcquisitionAwareStatistics.csv'));
            artifacts = testCase.artifact('acqAware', 'AcquisitionAwareStatistics.csv', ...
                'completed', 'file', '');
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.StatsService(testCase.Gateway, testCase.Session);

            loaded = service.acquisitionAwareTable();
            testCase.verifyEqual(height(loaded), 2);
            testCase.verifyEqual(loaded.LmmEstimate(1), 0.0291694, 'AbsTol', 1e-12);
            testCase.verifyEqual(loaded.DishDF(1), 6);
            testCase.verifyFalse(ismember('NotDisplayed', loaded.Properties.VariableNames));

            manifest = struct('schemaVersion', 3, 'status', 'completed', ...
                'artifacts', artifacts, 'reporting', struct( ...
                'includeChannelIntensityEndpoints', false, ...
                'channelIntensityColumns', {{'NADH_Intensity_au'}}));
            testCase.Session.bindLoadedRun(struct('status', 'completed', ...
                'outputRoot', testCase.ScratchRoot, 'manifest', manifest));
            loaded = service.acquisitionAwareTable();
            testCase.verifyEqual(cellstr(loaded.Variable), {'TauAvAmp_NADH'});
        end

        function testStatsWithoutAcquisitionAwareFileIsEmpty(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.StatsService(testCase.Gateway, testCase.Session);
            testCase.verifyEqual(height(service.acquisitionAwareTable()), 0);
        end

        function testPublicationExportCopiesRunManifestSidecar(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            testCase.bindCompletedManifest(artifacts);
            testCase.writeRunManifest();
            service = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            figureHandle = figure('Visible', 'off');
            testCase.addTeardown(@() close(figureHandle));
            axesHandle = axes(figureHandle);
            plot(axesHandle, [0 1], [0 1]);
            drawnow;

            destination = fullfile(testCase.ScratchRoot, 'publication.png');
            service.exportFigure(figureHandle, destination, 'Resolution', 72);

            sidecar = fullfile(testCase.ScratchRoot, 'publication_RunManifest.json');
            testCase.verifyTrue(isfile(destination));
            testCase.assertTrue(isfile(sidecar));
            testCase.verifyEqual(fileread(sidecar), ...
                fileread(fullfile(testCase.ScratchRoot, 'RunManifest.json')));
        end

        function testGeneratedPublicationFigureRejectsNewRunManifest(testCase)
            % A generated figure carries its immutable source-run provenance.
            % Loading another completed run must not let that old figure acquire
            % the new run's RunManifest.json sidecar during export.
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            runARoot = fullfile(testCase.ScratchRoot, 'run-A');
            runBRoot = fullfile(testCase.ScratchRoot, 'run-B');
            mkdir(runARoot);
            mkdir(runBRoot);
            testCase.bindCompletedManifestAt(runARoot, artifacts);
            testCase.writeRunManifestAt(runARoot);
            service = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            figureHandle = service.generateFigure([1; 2], [3; 4], ...
                struct('testsPerformed', false), 'Test metric');
            figureHandle.Visible = 'off';
            testCase.addTeardown(@() closeIfValid(figureHandle));

            testCase.bindCompletedManifestAt(runBRoot, artifacts);
            testCase.writeRunManifestAt(runBRoot);

            destination = fullfile(testCase.ScratchRoot, 'old-figure.png');
            testCase.verifyError(@() service.exportFigure(figureHandle, destination, ...
                'Resolution', 72), 'flimgui:publicationFigureProvenanceMismatch');
            testCase.verifyFalse(isfile(destination));
            testCase.verifyFalse(isfile(fullfile(testCase.ScratchRoot, ...
                'old-figure_RunManifest.json')));
        end

        function testPublicationTabDisablesExportAfterLoadingDifferentRun(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            runARoot = fullfile(testCase.ScratchRoot, 'run-A');
            runBRoot = fullfile(testCase.ScratchRoot, 'run-B');
            mkdir(runARoot);
            mkdir(runBRoot);
            testCase.bindCompletedManifestAt(runARoot, artifacts);
            testCase.writeRunManifestAt(runARoot);
            testCase.seedPublicationFigureInputs();

            appFigure = uifigure('Visible', 'off');
            testCase.addTeardown(@() deleteIfValid(appFigure));
            statsService = flimgui.controller.StatsService(testCase.Gateway, testCase.Session);
            figureService = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            flimgui.view.tabs.PublicationFigureTab( ...
                appFigure, statsService, figureService, testCase.Session); %#ok<NASGU>
            generateButton = findobj(appFigure, 'Type', 'uibutton', ...
                'Text', 'Generate Figure');
            generateButton.ButtonPushedFcn(generateButton, []);
            exportButton = findobj(appFigure, 'Type', 'uibutton', ...
                'Text', 'Export Figure...');
            testCase.verifyEqual(char(exportButton.Enable), 'on');

            testCase.bindCompletedManifestAt(runBRoot, artifacts);
            testCase.writeRunManifestAt(runBRoot);
            drawnow;

            testCase.verifyEqual(char(exportButton.Enable), 'off');
        end

        function testPublicationExportRefusesMissingRunManifest(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            testCase.bindCompletedManifest(artifacts);
            service = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            figureHandle = figure('Visible', 'off');
            testCase.addTeardown(@() close(figureHandle));
            axesHandle = axes(figureHandle);
            plot(axesHandle, [0 1], [0 1]);

            destination = fullfile(testCase.ScratchRoot, 'unprovenanced.png');
            testCase.verifyError(@() service.exportFigure(figureHandle, destination), ...
                'flimgui:publicationExportUnavailable');
            testCase.verifyFalse(isfile(destination));
        end

        function testPublicationExportRefusesStaleSession(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            testCase.bindCompletedManifest(artifacts);
            testCase.writeRunManifest();
            testCase.Session.ResultsStale = true;
            service = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            figureHandle = figure('Visible', 'off');
            testCase.addTeardown(@() close(figureHandle));
            axesHandle = axes(figureHandle);
            plot(axesHandle, [0 1], [0 1]);

            destination = fullfile(testCase.ScratchRoot, 'stale.png');
            testCase.verifyError(@() service.exportFigure(figureHandle, destination), ...
                'flimgui:publicationExportUnavailable');
            testCase.verifyFalse(isfile(destination));
        end

        function testPublicationExportRefusesNonCompletedManifest(testCase)
            artifacts = testCase.artifact('mainTable', 'MainTable.mat', ...
                'completed', 'data', '');
            testCase.bindCompletedManifest(artifacts);
            testCase.Session.Manifest.status = 'failed';
            testCase.writeRunManifest();
            testCase.verifyEqual(testCase.Session.RunStatus, "completed");
            service = flimgui.controller.FigureExportService(testCase.Gateway, testCase.Session);
            figureHandle = figure('Visible', 'off');
            testCase.addTeardown(@() close(figureHandle));
            axesHandle = axes(figureHandle);
            plot(axesHandle, [0 1], [0 1]);

            destination = fullfile(testCase.ScratchRoot, 'failed-manifest.png');
            testCase.verifyError(@() service.exportFigure(figureHandle, destination), ...
                'flimgui:publicationExportUnavailable');
            testCase.verifyFalse(isfile(destination));
        end
    end

    methods (Access = private)
        function bindCompletedManifest(testCase, artifacts)
            testCase.bindCompletedManifestAt(testCase.ScratchRoot, artifacts);
        end

        function bindCompletedManifestAt(testCase, outputRoot, artifacts)
            manifest = struct('schemaVersion', 3, 'status', 'completed', ...
                'artifacts', artifacts);
            result = struct('status', 'completed', ...
                'outputRoot', outputRoot, 'manifest', manifest);
            testCase.Session.bindLoadedRun(result);
        end

        function writeRunManifest(testCase)
            testCase.writeRunManifestAt(testCase.ScratchRoot);
        end

        function writeRunManifestAt(testCase, outputRoot)
            manifestPath = fullfile(outputRoot, 'RunManifest.json');
            fileId = fopen(manifestPath, 'w');
            testCase.assertGreaterThan(fileId, 0);
            cleaner = onCleanup(@() fclose(fileId)); %#ok<NASGU>
            fwrite(fileId, jsonencode(testCase.Session.Manifest, 'PrettyPrint', true), 'char');
        end

        function seedPublicationFigureInputs(testCase)
            groupedTable = table();
            groupedTable.TestMetric = {[1, 2]; [3, 4]};
            groupedTable.Properties.RowNames = {'Control', 'Treatment'};
            pairLabel = 'Control vs Treatment';
            pairMeta = struct('conditionLabel', pairLabel, ...
                'controlName', 'Control', 'treatmentName', 'Treatment');
            pairResults = struct();
            pairResults.(matlab.lang.makeValidName(pairLabel)) = ...
                struct('testsPerformed', false);
            testCase.Session.GroupedTable = groupedTable;
            testCase.Session.StatsResults = struct('meta', ...
                struct('pairsFound', pairMeta), 'TestMetric', pairResults);
        end

        function bindComparisonRunAt(testCase, outputRoot, artifacts, sampleLabel)
            manifest = struct('schemaVersion', 3, 'status', 'completed', ...
                'artifacts', artifacts);
            result = struct('status', 'completed', 'outputRoot', outputRoot, ...
                'manifest', manifest, 'groupAssignments', ...
                table(string(sampleLabel), "Group", ...
                    'VariableNames', {'SampleLabel', 'GroupID'}));
            testCase.Session.bindLoadedRun(result);
        end
    end

    methods (Static, Access = private)
        function entry = artifact(id, file, state, kind, sampleLabel)
            entry = struct('id', id, 'file', file, 'variable', '', ...
                'required', false, 'state', state, 'reason', '', ...
                'kind', kind, 'sampleLabel', sampleLabel);
        end
    end
end

function closeIfValid(figureHandle)
if isgraphics(figureHandle)
    close(figureHandle);
end
end

function deleteIfValid(component)
if isvalid(component)
    delete(component);
end
end
