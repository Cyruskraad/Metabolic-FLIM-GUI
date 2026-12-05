classdef testOverlayArtifactOrder < matlab.unittest.TestCase
    %TESTOVERLAYARTIFACTORDER Saved overlays default to the backend's lifetime figure.
    %   The backend lists a sample's sample-folder TIFFs alphabetically in the
    %   manifest, so the label map <label>_CellLabels.tif precedes the lifetime
    %   figure. RunSession.orderedOverlayArtifacts follows the sample's
    %   <label>_Overlay_display.json instead, and keeps manifest order without it.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        RunRoot
        Session
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (TestMethodSetup)
        function createRun(testCase)
            testCase.RunRoot = tempname;
            mkdir(fullfile(testCase.RunRoot, 'Sample_A'));
            runRoot = testCase.RunRoot;
            testCase.addTeardown(@() rmdir(runRoot, 's'));
            files = {'Sample_A_CellLabels.tif', 'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff'};
            for idx = 1:numel(files)
                imwrite(uint8(idx * ones(4, 4)), fullfile(testCase.RunRoot, 'Sample_A', files{idx}));
            end
            artifacts = repmat(struct('id', '', 'file', '', 'variable', '', 'required', false, ...
                'state', 'completed', 'reason', '', 'kind', 'overlay', 'sampleLabel', 'Sample-A'), 1, 4);
            for idx = 1:numel(files)
                artifacts(idx).id = sprintf('overlay%d', idx);
                artifacts(idx).file = fullfile('Sample_A', files{idx});
            end
            artifacts(4).id = 'cellNetworkTable';
            artifacts(4).file = 'CellNetworkTable.mat';
            artifacts(4).kind = 'table';
            artifacts(4).sampleLabel = '';
            testCase.Session = flimgui.model.RunSession();
            testCase.Session.bindLoadedRun(struct('status', 'completed', ...
                'outputRoot', testCase.RunRoot, 'mainTable', table(), ...
                'cellNetworkTable', table("Cell_1", "Sample-A", ...
                    'VariableNames', {'CellID', 'ImageLabel'}), ...
                'manifest', struct('schemaVersion', 3, 'status', 'completed', ...
                'artifacts', artifacts)));
        end
    end

    methods (Test)
        function testDisplayRecordOrderComesFirstThenRemainingOverlays(testCase)
            testCase.writeRecord('Sample_A_Overlay_display.json', 'Sample-A', ...
                {'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff'});
            ordered = testCase.Session.orderedOverlayArtifacts("Sample-A");
            testCase.verifyEqual(testCase.fileNames(ordered), ...
                {'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff', 'Sample_A_CellLabels.tif'});
        end

        function testSingleOverlayRecordDecodesAsStruct(testCase)
            % A record with one overlay decodes to a struct, not a cell array.
            testCase.writeRecord('Sample_A_Overlay_display.json', 'Sample-A', {'Sample_A_Masks.tiff'});
            ordered = testCase.Session.orderedOverlayArtifacts("Sample-A");
            testCase.verifyEqual(testCase.fileNames(ordered), ...
                {'Sample_A_Masks.tiff', 'Sample_A_CellLabels.tif', 'Sample_A_ORR.tiff'});
        end

        function testWithoutRecordManifestOrderIsUnchanged(testCase)
            ordered = testCase.Session.orderedOverlayArtifacts("Sample-A");
            testCase.verifyEqual(testCase.fileNames(ordered), ...
                {'Sample_A_CellLabels.tif', 'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff'});
            testCase.verifyEqual(ordered, testCase.Session.completedArtifacts("overlay", "Sample-A"));
        end

        function testUnreadableRecordFallsBackToManifestOrder(testCase)
            fid = fopen(fullfile(testCase.RunRoot, 'Sample_A', 'Sample_A_Overlay_display.json'), 'w');
            fprintf(fid, '{not json');
            fclose(fid);
            ordered = testCase.Session.orderedOverlayArtifacts("Sample-A");
            testCase.verifyEqual(testCase.fileNames(ordered), ...
                {'Sample_A_CellLabels.tif', 'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff'});
        end

        function testResultsAndPreviewDefaultToLifetimeFigure(testCase)
            testCase.writeRecord('Sample_A_Overlay_display.json', 'Sample-A', ...
                {'Sample_A_Masks.tiff', 'Sample_A_ORR.tiff'});
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            results = flimgui.view.tabs.ResultsTab(uipanel(fig), testCase.Session, ...
                flimgui.controller.CanonicalExportService(testCase.Session));
            results.activatePresentation();
            selector = findobj(fig, 'Tag', 'ExploreArtifactSelector');
            testCase.verifyEqual(selector.Value, 'overlay2');
            image = findall(findobj(fig, 'Tag', 'ExploreMainImage'), 'Type', 'image');
            testCase.assertNumElements(image, 1);
            testCase.verifyEqual(image.CData, uint8(2 * ones(4, 4)));
        end
    end

    methods (Access = private)
        function writeRecord(testCase, name, sampleLabel, files)
            overlays = cellfun(@(f) struct('file', f), files, 'UniformOutput', false);
            record = struct('schema', 1, 'sampleLabel', sampleLabel, 'overlays', {overlays});
            fid = fopen(fullfile(testCase.RunRoot, 'Sample_A', name), 'w');
            fwrite(fid, jsonencode(record));
            fclose(fid);
        end
    end

    methods (Static, Access = private)
        function names = fileNames(artifacts)
            names = cell(1, numel(artifacts));
            for idx = 1:numel(artifacts)
                [~, name, extension] = fileparts(artifacts(idx).file);
                names{idx} = [name, extension];
            end
        end
    end
end
