classdef testCanonicalExportService < matlab.unittest.TestCase
    %TESTCANONICALEXPORTSERVICE Canonical artifacts are copied, never rebuilt.

    properties
        ScratchRoot
        SourceRoot
        DestinationRoot
        Session
        Service
    end

    methods (TestClassSetup)
        function addGuiPath(testCase)
            guiRoot = fileparts(fileparts(mfilename('fullpath')));
            if isempty(which('flimgui.controller.CanonicalExportService'))
                addpath(guiRoot);
            end
        end
    end

    methods (TestMethodSetup)
        function createCanonicalRun(testCase)
            testCase.ScratchRoot = tempname;
            testCase.SourceRoot = fullfile(testCase.ScratchRoot, 'run');
            testCase.DestinationRoot = fullfile(testCase.ScratchRoot, 'exports');
            mkdir(testCase.SourceRoot);
            mkdir(testCase.DestinationRoot);
            testCase.addTeardown(@() rmdir(testCase.ScratchRoot, 's'));

            MainTable = table([1; 2], 'VariableNames', {'ExactValue'}); %#ok<NASGU>
            save(fullfile(testCase.SourceRoot, 'MainTable.mat'), 'MainTable');
            manifest = struct( ...
                'schemaVersion', 3, 'status', 'completed', ...
                'artifacts', struct('id', 'mainTable', 'file', 'MainTable.mat', ...
                    'variable', 'MainTable', 'required', true, ...
                    'state', 'completed', 'reason', ''));
            manifestText = jsonencode(manifest, 'PrettyPrint', true);
            manifestPath = fullfile(testCase.SourceRoot, 'RunManifest.json');
            fileId = fopen(manifestPath, 'w');
            cleaner = onCleanup(@() fclose(fileId)); %#ok<NASGU>
            fwrite(fileId, manifestText, 'char');

            testCase.Session = flimgui.model.RunSession();
            testCase.Session.OutputRoot = string(testCase.SourceRoot);
            testCase.Session.Manifest = manifest;
            testCase.Session.RunStatus = "completed";
            testCase.Service = flimgui.controller.CanonicalExportService(testCase.Session);
        end
    end

    methods (Test)
        function testCopiesExactArtifactAndManifestSidecar(testCase)
            destination = fullfile(testCase.DestinationRoot, 'MyResults.mat');
            receipt = testCase.Service.copyArtifact('mainTable', destination);

            testCase.verifyTrue(isfile(destination));
            sourceBytes = fileread(fullfile(testCase.SourceRoot, 'MainTable.mat'));
            destinationBytes = fileread(destination);
            testCase.verifyEqual(destinationBytes, sourceBytes);
            testCase.verifyTrue(isfile(receipt.manifestPath));
            testCase.verifyEqual(fileread(receipt.manifestPath), ...
                fileread(fullfile(testCase.SourceRoot, 'RunManifest.json')));
            testCase.verifyEqual(receipt.artifactId, 'mainTable');
        end

        function testRejectsUnsafeManifestArtifactPath(testCase)
            testCase.Session.Manifest.artifacts.file = '../outside.mat';
            destination = fullfile(testCase.DestinationRoot, 'MyResults.mat');
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('mainTable', destination), ...
                'flimgui:unsafeCanonicalArtifactPath');
        end

        function testRejectsUnknownOrIncompleteArtifact(testCase)
            destination = fullfile(testCase.DestinationRoot, 'MyResults.mat');
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('missing', destination), ...
                'flimgui:canonicalArtifactUnavailable');
            testCase.Session.Manifest.artifacts.state = 'skipped';
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('mainTable', destination), ...
                'flimgui:canonicalArtifactUnavailable');
        end

        function testRefusesOverwrite(testCase)
            destination = fullfile(testCase.DestinationRoot, 'MyResults.mat');
            copyfile(fullfile(testCase.SourceRoot, 'MainTable.mat'), destination);
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('mainTable', destination), ...
                'flimgui:canonicalExportExists');
        end

        function testCopiesSingleCellTableWithDictionaryAndManifest(testCase)
            testCase.addSingleCellArtifacts();
            testCase.verifyTrue(testCase.Service.hasSingleCellTable());
            destination = fullfile(testCase.DestinationRoot, 'Cells.csv');
            receipt = testCase.Service.copySingleCellTable(destination);

            testCase.verifyEqual(fileread(destination), ...
                fileread(fullfile(testCase.SourceRoot, 'SingleCellTable.csv')));
            testCase.verifyEqual(receipt.dictionaryPath, ...
                fullfile(testCase.DestinationRoot, 'Cells_dictionary.csv'));
            testCase.verifyEqual(fileread(receipt.dictionaryPath), ...
                fileread(fullfile(testCase.SourceRoot, 'SingleCellTable_dictionary.csv')));
            testCase.verifyEqual(fileread(receipt.manifestPath), ...
                fileread(fullfile(testCase.SourceRoot, 'RunManifest.json')));
            testCase.verifyEqual(receipt.artifactId, 'SingleCellTable_csv');
        end

        function testSingleCellExportWritesNothingWhenADestinationExists(testCase)
            testCase.addSingleCellArtifacts();
            destination = fullfile(testCase.DestinationRoot, 'Cells.csv');
            dictionary = fullfile(testCase.DestinationRoot, 'Cells_dictionary.csv');
            fileId = fopen(dictionary, 'w');
            fclose(fileId);
            testCase.verifyError( ...
                @() testCase.Service.copySingleCellTable(destination), ...
                'flimgui:canonicalExportExists');
            testCase.verifyFalse(isfile(destination));
            testCase.verifyFalse(isfile(fullfile(testCase.DestinationRoot, 'Cells_RunManifest.json')));
        end

        function testRunWithoutSingleCellTableReportsUnavailable(testCase)
            testCase.verifyFalse(testCase.Service.hasSingleCellTable());
            testCase.verifyError( ...
                @() testCase.Service.copySingleCellTable(fullfile(testCase.DestinationRoot, 'Cells.csv')), ...
                'flimgui:canonicalArtifactUnavailable');
            testCase.addSingleCellArtifacts();
            testCase.Session.ResultsStale = true;
            testCase.verifyFalse(testCase.Service.hasSingleCellTable());
        end

        function testRejectsStaleOrFailedDisplayedRun(testCase)
            destination = fullfile(testCase.DestinationRoot, 'MyResults.mat');
            testCase.Session.ResultsStale = true;
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('mainTable', destination), ...
                'flimgui:canonicalRunUnavailable');

            testCase.Session.ResultsStale = false;
            testCase.Session.RunStatus = "failed";
            testCase.verifyError( ...
                @() testCase.Service.copyArtifact('mainTable', destination), ...
                'flimgui:canonicalRunUnavailable');
        end
    end

    methods (Access = private)
        function addSingleCellArtifacts(testCase)
            % Files and manifest entries as the backend writes them: the
            % table and dictionary are indexed as ordinary produced files.
            writeText(fullfile(testCase.SourceRoot, 'SingleCellTable.csv'), ...
                sprintf('cell_id,image_name,ORR\nF1_cell1,F1,2.5\n'));
            writeText(fullfile(testCase.SourceRoot, 'SingleCellTable_dictionary.csv'), ...
                sprintf('column,role,unit,definition\nORR,measurement,dimensionless,"Mean of I_N/I_F, pixelwise."\n'));
            entries = testCase.Session.Manifest.artifacts;
            entries(2) = struct('id', 'SingleCellTable_csv', 'file', 'SingleCellTable.csv', ...
                'variable', '', 'required', false, 'state', 'completed', 'reason', '');
            entries(3) = struct('id', 'SingleCellTable_dictionary_csv', ...
                'file', 'SingleCellTable_dictionary.csv', 'variable', '', ...
                'required', false, 'state', 'completed', 'reason', '');
            testCase.Session.Manifest.artifacts = entries;
        end
    end
end

function writeText(path, text)
fileId = fopen(path, 'w');
cleaner = onCleanup(@() fclose(fileId)); %#ok<NASGU>
fwrite(fileId, text, 'char');
end
