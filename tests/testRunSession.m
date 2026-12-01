classdef testRunSession < matlab.unittest.TestCase
    %TESTRUNSESSION Canonical run binding and editable-draft separation.

    methods (TestClassSetup)
        function addGuiPath(testCase)
            guiRoot = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(guiRoot));
        end
    end

    methods (Test)
        function testBindLoadedRunUsesImmutableRunDatasetRoot(testCase)
            session = flimgui.model.RunSession();
            session.Config = struct('datasetRoot', '/draft/old-dataset', ...
                'resolutionMode', 'auto');

            effectiveConfig = struct('datasetRoot', '/run/current-dataset', ...
                'resolutionMode', 'lowres');
            runResult = struct('status', 'completed', ...
                'config', effectiveConfig, ...
                'outputRoot', '/run/output');

            session.bindLoadedRun(runResult);

            % The editable draft remains separate, while result-linked
            % navigation and any repeat-run source point to the immutable
            % effective configuration of the displayed canonical run.
            testCase.verifyEqual(session.Config.datasetRoot, '/draft/old-dataset');
            testCase.verifyEqual(session.RunConfig, effectiveConfig);
            testCase.verifyEqual(session.DatasetRoot, "/run/current-dataset");
        end

        function testBindValidatedDatasetUpdatesDraftAndMarksOldResultsStale(testCase)
            session = flimgui.model.RunSession();
            session.Config = struct('datasetRoot', '/old-dataset');
            session.Manifest = struct('schemaVersion', 3, 'status', 'completed');
            session.RunStatus = "completed";
            session.OutputRoot = "/old-output";
            validation = struct( ...
                'dataset', struct('root', '/new-dataset', 'labels', {{'SampleA'}}), ...
                'scaleInfo', struct('pixelSize_um', 1), ...
                'modeInfo', struct('mode', 'lowres'));

            session.bindValidatedDataset(validation, '/new-dataset');

            testCase.verifyEqual(session.DatasetRoot, "/new-dataset");
            testCase.verifyEqual(session.Config.datasetRoot, '/new-dataset');
            testCase.verifyTrue(session.ResultsStale);
            testCase.verifyEqual(session.Dataset.labels, {'SampleA'});
        end
    end
end
