classdef testExploreDataAdapter < matlab.unittest.TestCase
    % Presentation-only schema adaptation for the linked Explore workspace.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testLowResVectorsBecomeExactCanonicalCellRows(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            session.bindLoadedRun(result);

            adapter = flimgui.model.ExploreDataAdapter(session);
            samples = adapter.samples();
            testCase.verifyEqual(samples.SampleLabel, "Sample_A");
            testCase.verifyEqual(samples.GroupID, "Ctrl-00h");
            testCase.verifyEqual(samples.CellCount, 2);

            objects = adapter.objectsForSample("Sample_A");
            testCase.verifyEqual(objects.CellID, ["Sample_A_Cell1"; "Sample_A_Cell2"]);
            testCase.verifyEqual(objects.NADH_Intensity_au, [10; 20]);
            testCase.verifyEqual(objects.TauAvAmp_NADH, [1.25; 2.5]);
            testCase.verifyEqual(objects.OMI_Index, [-0.2; 0.4]);

            rows = adapter.metricRows(objects(2, :));
            tauRow = strcmp(rows(:, 1), 'TauAvAmp_NADH');
            testCase.verifyEqual(rows{tauRow, 2}, 2.5);
            testCase.verifyEqual(rows{tauRow, 3}, 'ns');
            omiRow = strcmp(rows(:, 1), 'OMI_Index');
            testCase.verifyEqual(rows{omiRow, 3}, 'dimensionless');
        end

        function testRunReportingRecordHidesChannelIntensityColumns(testCase)
            % December 2026: a run whose manifest lists per-channel intensity
            % columns keeps them in the canonical rows but the metric view
            % omits them; a run without the record (older backend) shows all.
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.manifest.reporting = struct('channelIntensityViews', false, ...
                'includeChannelIntensityEndpoints', false, ...
                'channelIntensityColumns', {{'NADH_Intensity_au', 'FAD_Intensity_au'}});
            session.bindLoadedRun(result);
            testCase.verifyEqual(session.hiddenChannelIntensityColumns(), ...
                {'NADH_Intensity_au', 'FAD_Intensity_au'});
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Sample_A");
            testCase.verifyEqual(objects.NADH_Intensity_au, [10; 20], ...
                'Canonical rows must keep every column.');
            rows = adapter.metricRows(objects(1, :));
            testCase.verifyFalse(any(strcmp(rows(:, 1), 'NADH_Intensity_au')));
            testCase.verifyTrue(any(strcmp(rows(:, 1), 'TauAvAmp_NADH')));
            testCase.verifyTrue(any(strcmp(rows(:, 1), 'Per-channel intensity and photon counts')));

            result.manifest.reporting.includeChannelIntensityEndpoints = true;
            session.bindLoadedRun(result);
            testCase.verifyEmpty(session.hiddenChannelIntensityColumns());

            legacy = testCase.lowResResult();
            session.bindLoadedRun(legacy);
            testCase.verifyEmpty(session.hiddenChannelIntensityColumns());
            legacyAdapter = flimgui.model.ExploreDataAdapter(session);
            legacyObjects = legacyAdapter.objectsForSample("Sample_A");
            rows = legacyAdapter.metricRows(legacyObjects(1, :));
            testCase.verifyTrue(any(strcmp(rows(:, 1), 'NADH_Intensity_au')));
        end

        function testUnitsForRatioOfSumsAndNanosecondColumns(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.mainTable.ORR_RatioOfSums = {[2.5, 3.5]};
            result.mainTable.NADH_Lifetime_Avg_Cyto_ns = {[0.98, 1.01]};
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Sample_A");
            rows = adapter.metricRows(objects(1, :));
            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'ORR_RatioOfSums'), 3}, 'dimensionless');
            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'NADH_Lifetime_Avg_Cyto_ns'), 3}, 'ns');
        end

        function testHighResRowsPassThroughWithoutNumericalChange(testCase)
            session = flimgui.model.RunSession();
            cellNetworkTable = table( ...
                ["Cell_1"; "Cell_2"], ["Image_A"; "Image_A"], ...
                [0.125; 0.875], [4.5; 9.25], [true; false], ...
                'VariableNames', {'CellID', 'ImageLabel', 'OMI_Index', ...
                'CellArea_um2', 'MitoDataAvailable'});
            groupAssignments = table("Image_A", "PBM-00h", true, ...
                'VariableNames', {'SampleLabel', 'GroupID', 'IsAssigned'});
            result = testCase.baseResult('highres', groupAssignments);
            result.cellNetworkTable = cellNetworkTable;
            session.bindLoadedRun(result);

            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Image_A");
            testCase.verifyEqual(objects, cellNetworkTable);

            rows = adapter.metricRows(objects(1, :));
            areaRow = strcmp(rows(:, 1), 'CellArea_um2');
            testCase.verifyEqual(rows{areaRow, 2}, 4.5);
            testCase.verifyEqual(rows{areaRow, 3}, [char(956), 'm^2']);
        end

        function testQcAndProvenanceAreReadWithoutRecalculation(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.qcSummary = struct( ...
                'xi2DataAvailable', true, ...
                'photonDataAvailable', false, ...
                'nCellsTotal', 2, ...
                'nCellsFlaggedWarn', 1, ...
                'nCellsFlaggedFail', 0, ...
                'nCellsBelowMinPhoton', 0, ...
                'flagVector', logical([0; 1]));
            session.bindLoadedRun(result);

            adapter = flimgui.model.ExploreDataAdapter(session);
            qc = adapter.qcRows("Sample_A", 2);
            testCase.verifyEqual(qc{strcmp(qc(:, 1), 'Canonical QC flag'), 2}, 'Flagged');
            testCase.verifyEqual(qc{strcmp(qc(:, 1), 'Fit columns (run)'), 2}, 'Available');
            testCase.verifyEqual(qc{strcmp(qc(:, 1), 'Signal columns (run)'), 2}, 'Unavailable');

            provenance = adapter.provenanceRows();
            hashRow = strcmp(provenance(:, 1), 'Source fingerprint');
            testCase.verifyEqual(provenance{hashRow, 2}, 'abc123');
            apiRow = strcmp(provenance(:, 1), 'Backend API');
            testCase.verifyEqual(provenance{apiRow, 2}, '1.0.0');
        end

        function testLowResSegmentationComesFromSelectedSample(testCase)
            % Regression: segmentation provenance is scalar per low-res
            % sample and may differ from the configuration and other samples.
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            otherSample = result.mainTable;
            otherSample.Properties.RowNames = {'Sample_B'};
            main = [result.mainTable; otherSample];
            main.SegmentationMethodUsed = {'classical'; 'ai'};
            main.SegmentationFallbackReason = {'model unavailable'; ''};
            main.SegmentationAdapterName = {'builtin-lowres-classical'; 'builtin-lowres-cellpose'};
            main.SegmentationAdapterVersion = {'1.1.0'; '1.0.0'};
            main.SegmentationModelId = {''; 'cellpose:cyto'};
            main.SegmentationModelSHA256 = {''; 'abc123'};
            result.mainTable = main;
            result.config.lowRes = struct('segmentationMethod', 'ai');
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            first = adapter.provenanceRows("Sample_A", table());
            second = adapter.provenanceRows("Sample_B", table());
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Seg. method'), 2}, 'classical');
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Seg. adapter'), 2}, 'builtin-lowres-classical');
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Adapter version'), 2}, '1.1.0');
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Fallback reason'), 2}, 'model unavailable');
            testCase.verifyEqual(second{strcmp(second(:, 1), 'Seg. method'), 2}, 'ai');
            testCase.verifyEqual(second{strcmp(second(:, 1), 'Model ID'), 2}, 'cellpose:cyto');
            testCase.verifyEqual(second{strcmp(second(:, 1), 'Model SHA-256'), 2}, 'abc123');
        end

        function testHighResSegmentationUsesSelectedCanonicalCell(testCase)
            session = flimgui.model.RunSession();
            result = testCase.baseResult('highres', table());
            result.cellNetworkTable = table(["Cell_1"; "Cell_2"], ["Image_A"; "Image_A"], ...
                ["classical"; "custom"], ["builtin-highres-classical"; "lab-adapter"], ...
                ["1.0.0"; "2.5"], ["fallback"; ""], ...
                'VariableNames', {'CellID', 'ImageLabel', 'SegmentationMethodUsed', ...
                'SegmentationAdapterName', 'SegmentationAdapterVersion', 'SegmentationFallbackReason'});
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Image_A");

            first = adapter.provenanceRows("Image_A", objects(1, :));
            second = adapter.provenanceRows("Image_A", objects(2, :));
            wrongSample = adapter.provenanceRows("Image_B", objects(2, :));
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Seg. method'), 2}, 'classical');
            testCase.verifyEqual(first{strcmp(first(:, 1), 'Fallback reason'), 2}, 'fallback');
            testCase.verifyEqual(second{strcmp(second(:, 1), 'Seg. adapter'), 2}, 'lab-adapter');
            testCase.verifyEqual(second{strcmp(second(:, 1), 'Adapter version'), 2}, '2.5');
            testCase.verifyEqual(wrongSample{strcmp(wrongSample(:, 1), 'Seg. method'), 2}, 'Not recorded');
        end

        function testLegacyMissingSegmentationIsNotInferredFromConfig(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.config.lowRes = struct('segmentationMethod', 'classical');
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            selected = adapter.provenanceRows("Sample_A", table());
            unselected = adapter.provenanceRows();
            testCase.verifyEqual(selected{strcmp(selected(:, 1), 'Seg. method'), 2}, 'Not recorded');
            testCase.verifyEqual(selected{strcmp(selected(:, 1), 'Adapter version'), 2}, 'Not recorded');
            testCase.verifyEqual(unselected{strcmp(unselected(:, 1), 'Seg. method'), 2}, 'Not recorded');
        end

        function testHighResQcUsesCanonicalCellTableRowOrder(testCase)
            session = flimgui.model.RunSession();
            groups = table();
            result = testCase.baseResult('highres', groups);
            result.cellNetworkTable = table(["A1"; "B1"; "A2"], ...
                ["A"; "B"; "A"], 'VariableNames', {'CellID', 'ImageLabel'});
            result.qcSummary = struct('flagVector', logical([0; 0; 1]));
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            qcA = adapter.qcRows("A", 2);
            qcB = adapter.qcRows("B", 1);

            testCase.verifyEqual(qcA{1, 2}, 'Flagged');
            testCase.verifyEqual(qcB{1, 2}, 'Not flagged');
            testCase.verifyEqual(qcB{2, 2}, 'Not established');
            testCase.verifyFalse(any(strcmp(qcA(:,1), 'All inputs assessed?')));
        end

        function testQcDoesNotBorrowFlagsForUnknownOrInvalidSelections(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.qcSummary = struct('flagVector', logical([1; 0]));
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            unknown = adapter.qcRows("Other", 1);
            invalid = adapter.qcRows("Sample_A", 3);

            testCase.verifyEqual(unknown{1, 2}, 'Not recorded');
            testCase.verifyEqual(invalid{1, 2}, 'Not recorded');
        end

        function testQcDoesNotUseFlagVectorWithUnexpectedLength(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            result.qcSummary = struct('flagVector', true);
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            qc = adapter.qcRows("Sample_A", 1);

            testCase.verifyEqual(qc{1, 2}, 'Not recorded');
        end

        function testMaskTraceUsesMatchingBackendRow(testCase)
            cells = table(["Sample_A_Cell2"; "Sample_A_Cell1"], ...
                ["Sample_A"; "Sample_A"], [7; 2], ...
                ["Sample_A/labels.tif"; "Sample_A/labels.tif"], ...
                'VariableNames', {'cell_id', 'image_name', 'mask_label', 'mask_path'});
            result = testCase.withSingleCellCsv(testCase.lowResResult(), cells);
            session = flimgui.model.RunSession();
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Sample_A");

            rows = adapter.identityRows("Sample_A", objects(2, :), 2, 2);

            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'Mask label'), 2}, 7);
            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'Mask path (run-relative)'), 2}, ...
                'Sample_A/labels.tif');
        end

        function testMaskTraceIsNotInventedForOlderOrAmbiguousRows(testCase)
            cells = table(["Sample_A_Cell1"; "Sample_A_Cell1"], ...
                ["Sample_A"; "Sample_A"], [1; 9], ["a.tif"; "b.tif"], ...
                'VariableNames', {'cell_id', 'image_name', 'mask_label', 'mask_path'});
            result = testCase.withSingleCellCsv(testCase.lowResResult(), cells);
            session = flimgui.model.RunSession();
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Sample_A");

            ambiguous = adapter.identityRows("Sample_A", objects(1, :), 1, 2);
            session.bindLoadedRun(testCase.lowResResult());
            older = adapter.identityRows("Sample_A", objects(1, :), 1, 2);

            testCase.verifyEqual(ambiguous{strcmp(ambiguous(:, 1), 'Mask label'), 2}, 'Not recorded');
            testCase.verifyEqual(older{strcmp(older(:, 1), 'Mask path (run-relative)'), 2}, 'Not recorded');
        end

        function testMaskTraceLeavesMissingValuesUnrecorded(testCase)
            cells = table("Sample_A_Cell1", "Sample_A", NaN, "", ...
                'VariableNames', {'cell_id', 'image_name', 'mask_label', 'mask_path'});
            result = testCase.withSingleCellCsv(testCase.lowResResult(), cells);
            session = flimgui.model.RunSession();
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);
            objects = adapter.objectsForSample("Sample_A");

            rows = adapter.identityRows("Sample_A", objects(1, :), 1, 2);

            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'Mask label'), 2}, 'Not recorded');
            testCase.verifyEqual(rows{strcmp(rows(:, 1), 'Mask path (run-relative)'), 2}, 'Not recorded');
        end

        function testArtifactRowsPreserveManifestStatesAndReasons(testCase)
            session = flimgui.model.RunSession();
            result = testCase.lowResResult();
            session.bindLoadedRun(result);
            adapter = flimgui.model.ExploreDataAdapter(session);

            artifacts = adapter.artifactRows();
            testCase.verifyEqual(artifacts(1, :), ...
                {'mainTable', 'completed', '', 'MainTable.mat'});
            testCase.verifyEqual(artifacts(2, :), ...
                {'classificationReport', 'skipped', ...
                'insufficient-cells-or-classes', 'ClassificationReport.mat'});
        end

        function testSessionLogIsBoundedAndOrdered(testCase)
            session = flimgui.model.RunSession();
            for idx = 1:510
                session.log('info', 'message-%d', idx);
            end
            testCase.verifyNumElements(session.LogEntries, 500);
            testCase.verifyEqual(session.LogEntries(1).message, 'message-11');
            testCase.verifyEqual(session.LogEntries(end).message, 'message-510');
        end
    end

    methods (Access = private)
        function result = withSingleCellCsv(testCase, result, cells)
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            writetable(cells, fullfile(folder, 'SingleCellTable.csv'));
            artifact = result.manifest.artifacts(1);
            artifact.id = 'singleCellTable';
            artifact.file = 'SingleCellTable.csv';
            artifact.state = 'completed';
            result.manifest.artifacts(end + 1) = artifact;
            result.outputRoot = folder;
        end

        function result = lowResResult(testCase)
            mainTable = table( ...
                {{'Sample_A_Cell1', 'Sample_A_Cell2'}}, ...
                {[10, 20]}, {[1.25, 2.5]}, {[-0.2, 0.4]}, {2}, ...
                'VariableNames', {'CellIDs', 'NADH_Intensity_au', ...
                'TauAvAmp_NADH', 'OMI_Index', 'CellNumber'}, ...
                'RowNames', {'Sample_A'});
            groupAssignments = table("Sample_A", "Ctrl-00h", true, ...
                'VariableNames', {'SampleLabel', 'GroupID', 'IsAssigned'});
            result = testCase.baseResult('lowres', groupAssignments);
            result.mainTable = mainTable;
        end

        function result = baseResult(~, mode, groupAssignments)
            artifacts = [ ...
                struct('id', 'mainTable', 'file', 'MainTable.mat', ...
                'variable', 'MainTable', 'required', true, ...
                'state', 'completed', 'reason', ''), ...
                struct('id', 'classificationReport', ...
                'file', 'ClassificationReport.mat', 'variable', '', ...
                'required', false, 'state', 'skipped', ...
                'reason', 'insufficient-cells-or-classes')];
            manifest = struct( ...
                'schemaVersion', 3, 'status', 'completed', ...
                'resolutionMode', mode, 'artifacts', artifacts, ...
                'sourceProvenance', struct( ...
                    'apiVersion', '1.0.0', ...
                    'sourceTreeSHA256', 'abc123', ...
                    'sourceFileCount', 110), ...
                'environment', struct('matlabRelease', '2025b'));
            result = struct( ...
                'status', 'completed', 'mode', mode, ...
                'outputRoot', tempdir, 'manifest', manifest, ...
                'groupAssignments', groupAssignments, ...
                'config', struct('datasetRoot', tempdir));
        end
    end
end
