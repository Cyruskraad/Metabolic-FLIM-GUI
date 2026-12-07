classdef testSpatialMetabolismAdapter < matlab.unittest.TestCase
    %TESTSPATIALMETABOLISMADAPTER Tests for the Epic 5
    %   SpatialMetabolismAdapter against real high-res batch output -
    %   confirms every column name it hardcodes (by necessity - grouping
    %   by semantic meaning, not schema-agnostic discovery) actually
    %   exists in the real per-cell table, and that filterTable/
    %   availableColumnsFor degrade gracefully rather than error when a
    %   column is absent.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Gateway
        Session
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
            addpath(fullfile(testCase.GuiRoot, 'tests', 'helpers'));
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            flimgui.controller.PipelineLocator.addPipelineToPath(pipelineRoot);
            testCase.Gateway = flimgui.controller.PipelineGateway(pipelineRoot);
            testCase.Session = flimgui.model.RunSession();
        end
    end

    methods (Test)
        function testAllThreeModesMatchRealHighResBatchColumns(testCase)
            root = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-00h', 'RawData High Res');
            testCase.assumeTrue(isfolder(root), 'Real high-res dataset not present - skipping.');
            labels = {'HUVEC_Control1', 'HUVEC_Control2'};
            scratchRoot = makeLabeledDatasetSubset(root, labels);
            testCase.addTeardown(@() rmdir(scratchRoot, 's'));

            config = testCase.Gateway.getDefaultConfig();
            refSegDir = fullfile(fileparts(testCase.ProjectRoot), 'Original_FLIM_Codes', ...
                'Matlab Segmentation model and functions');
            testCase.assumeTrue(isfolder(refSegDir), 'Reference segmentation dependency not present - skipping.');
            config.segmentationDependencyDir = refSegDir;
            batchService = flimgui.controller.BatchRunService(testCase.Gateway, testCase.Session);
            results = batchService.run(scratchRoot, config, []);
            testCase.assumeGreaterThan(height(results.cellNetworkTable), 0, 'No cells segmented - cannot test.');
            tbl = results.cellNetworkTable;

            zonalCols = flimgui.model.SpatialMetabolismAdapter.zonalMetabolismColumns();
            mitoCols = flimgui.model.SpatialMetabolismAdapter.mitoNetworkColumns();
            colocCols = flimgui.model.SpatialMetabolismAdapter.colocalizationColumns();
            testCase.verifyTrue(all(ismember(zonalCols, tbl.Properties.VariableNames)), ...
                'Every hardcoded zonal column name should exist in a real high-res batch output.');
            testCase.verifyTrue(all(ismember(mitoCols, tbl.Properties.VariableNames)), ...
                'Every hardcoded mito-network column name should exist in a real high-res batch output.');
            testCase.verifyTrue(all(ismember(colocCols, tbl.Properties.VariableNames)), ...
                'Every hardcoded colocalization column name should exist in a real high-res batch output.');

            for mode = {'Zonal Metabolism', 'Mitochondrial Network', 'Colocalization'}
                filtered = flimgui.model.SpatialMetabolismAdapter.filterTable(tbl, mode{1});
                testCase.verifyEqual(height(filtered), height(tbl));
                testCase.verifyTrue(ismember('CellID', filtered.Properties.VariableNames));
                testCase.verifyTrue(ismember('ImageLabel', filtered.Properties.VariableNames));
                testCase.verifyGreaterThan(width(filtered), 2, ...
                    sprintf('%s should have real metric columns beyond the 2 identifier columns.', mode{1}));
            end
        end

        function testZonalSupportUsesSavedMeasurements(testCase)
            original = table("Cell1", 1.03, 137, 110, 14, false, 'VariableNames', ...
                {'CellID','NADH_Perinuclear_lifetime_ns','ZonalPerinuclearPixelCount', ...
                'ZonalPeripheralPixelCount','ZonalOverlapPixelCount','ZonalHasNonOverlappingPairedSupport'});
            shown = flimgui.model.SpatialMetabolismAdapter.filterTable(original, 'Zonal Metabolism');
            testCase.verifyEqual(shown, original);
        end

        function testHistoricalZonalRatiosRemainAvailableOnlyByTheirSavedNames(testCase)
            retired = {'RedoxRatio_Perinuclear','RedoxRatio_Peripheral', ...
                'RedoxRatio_ZonalIndex_PeriNuc_to_Periph','RedoxRatio_Mito_Perinuclear', ...
                'RedoxRatio_Mito_Peripheral','RedoxRatio_Mito_ZonalIndex'};
            current = flimgui.model.SpatialMetabolismAdapter.zonalMetabolismColumns();
            testCase.verifyEmpty(intersect(current, retired));
            old = array2table(1:6, 'VariableNames', retired);
            shown = flimgui.model.SpatialMetabolismAdapter.filterTable(old, 'Zonal Metabolism');
            testCase.verifyEqual(shown, old);
        end

        function testAvailableColumnsForDegradesGracefullyOnMissingColumns(testCase)
            tbl = table({'Cell1'; 'Cell2'}, {'Sample1'; 'Sample1'}, [1; 2], ...
                'VariableNames', {'CellID', 'ImageLabel', 'MitoNetworkLength_um'});
            columns = flimgui.model.SpatialMetabolismAdapter.availableColumnsFor(tbl, 'Mitochondrial Network');
            testCase.verifyEqual(columns, {'MitoNetworkLength_um'});

            columns2 = flimgui.model.SpatialMetabolismAdapter.availableColumnsFor(tbl, 'Colocalization');
            testCase.verifyEmpty(columns2);

            filtered = flimgui.model.SpatialMetabolismAdapter.filterTable(tbl, 'Colocalization');
            testCase.verifyEqual(height(filtered), 0);
        end

        function testAvailableColumnsForEmptyTableReturnsEmpty(testCase)
            columns = flimgui.model.SpatialMetabolismAdapter.availableColumnsFor(table(), 'Zonal Metabolism');
            testCase.verifyEmpty(columns);
        end
    end
end
