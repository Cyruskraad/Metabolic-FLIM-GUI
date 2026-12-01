classdef testComparisonService < matlab.unittest.TestCase
    %TESTCOMPARISONSERVICE Tests for the Epic 1 Compare-tab data service,
    %   against a real small batch run's actual output on disk (not
    %   mocked) - group/pair resolution must never drift from what
    %   BatchRunService/StatsService themselves compute.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Gateway
        Session
        Service
        ScratchRoot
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
            testCase.Service = flimgui.controller.ComparisonService(testCase.Gateway, testCase.Session);
        end
    end

    methods (Test)
        function testGroupAndPairResolutionAgainstRealBatchRun(testCase)
            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');

            labels = {'Ctrl-PD1-50%-00h_1', 'Ctrl-PD1-50%-00h_2', ...
                'PBM-PD3-50%-00h_1', 'PBM-PD3-50%-00h_2', 'PBM-PD3-50%-00h_3'};
            testCase.ScratchRoot = makeLabeledDatasetSubset(sourceRoot, labels);
            testCase.addTeardown(@() rmdir(testCase.ScratchRoot, 's'));

            config = testCase.Gateway.getDefaultConfig();
            % This test audits grouping/comparison, not Cellpose.  Select
            % the dependency-free canonical backend branch explicitly so
            % the test remains a real run on clean installations.
            config.lowRes.segmentationMethod = 'classical';
            config.stats.randomSeed = 42;
            batchService = flimgui.controller.BatchRunService(testCase.Gateway, testCase.Session);
            results = batchService.run(testCase.ScratchRoot, config, []);

            % New and previous runs share the same atomic canonical-state
            % binding path; group membership comes from the saved CLI
            % GroupAssignments artifact, never a GUI regrouping call.
            testCase.Session.bindLoadedRun(results);

            % --- allSampleLabels: every discovered sample, unfiltered ---
            allLabels = testCase.Service.allSampleLabels();
            testCase.verifyEqual(sort(allLabels), sort(labels));

            % --- samplesForGroup: matches canonical saved assignments ---
            assignments = results.groupAssignments;
            ctrlGroup = char(assignments.GroupID(strcmp( ...
                string(assignments.SampleLabel), 'Ctrl-PD1-50%-00h_1')));
            ctrlSamples = testCase.Service.samplesForGroup(ctrlGroup);
            expectedCtrlSamples = cellstr(string(assignments.SampleLabel(strcmp( ...
                string(assignments.GroupID), ctrlGroup))))';
            testCase.verifyEqual(sort(ctrlSamples), sort(expectedCtrlSamples));
            testCase.verifyTrue(all(startsWith(ctrlSamples, 'Ctrl')));

            % --- availablePairs/pairDetail: matches statsResults.meta.pairsFound ---
            pairs = testCase.Service.availablePairs(results.statsResults);
            testCase.verifyNotEmpty(pairs);
            pairMeta = testCase.Service.pairDetail(results.statsResults, pairs{1});
            testCase.verifyTrue(isfield(pairMeta, 'controlName'));
            testCase.verifyTrue(isfield(pairMeta, 'treatmentName'));

            % --- image discovery/loading against the real saved overlays ---
            suffixes = testCase.Service.availableImageSuffixes('Ctrl-PD1-50%-00h_1');
            testCase.verifyNotEmpty(suffixes);
            testCase.verifyTrue(any(endsWith(suffixes, '.tiff')));
            img = testCase.Service.loadImage('Ctrl-PD1-50%-00h_1', suffixes{1});
            testCase.verifyNotEmpty(img);

            % --- unknown label/suffix/group: empty, not an error ---
            testCase.verifyEmpty(testCase.Service.samplesForGroup('NoSuchGroup'));
            testCase.verifyEmpty(testCase.Service.availableImageSuffixes('NoSuchLabel'));
            testCase.verifyEmpty(testCase.Service.loadImage('Ctrl-PD1-50%-00h_1', 'NoSuchSuffix.tiff'));
        end

        function testEmptyBeforeDatasetOrOutputRootSet(testCase)
            testCase.verifyEmpty(testCase.Service.allSampleLabels());
            testCase.verifyEmpty(testCase.Service.availableImageSuffixes('anything'));
            testCase.verifyEmpty(testCase.Service.loadImage('anything', 'anything.tiff'));
            testCase.verifyEmpty(testCase.Service.availablePairs(struct()));
            testCase.verifyEmpty(testCase.Service.pairDetail(struct(), 'anything'));
        end
    end
end
