classdef testBatchRunServiceConsistency < matlab.unittest.TestCase
    %TESTBATCHRUNSERVICECONSISTENCY The load-bearing regression check:
    %   BatchRunService must produce the same results as actually running
    %   run_flim_analysis.m, on a small real-data subset, for both
    %   branches. BatchRunService is now only a hook adapter around the
    %   public CLI facade; these tests guard that boundary and loader.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
        ProjectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        PipelineRoot
        Gateway
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.controller.PipelineLocator'))
                addpath(testCase.GuiRoot);
            end
            addpath(fullfile(testCase.GuiRoot, 'tests', 'helpers'));
            pipelineRoot = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assumeNotEmpty(pipelineRoot, 'Real pipeline not found - skipping.');
            flimgui.controller.PipelineLocator.addPipelineToPath(pipelineRoot);
            testCase.PipelineRoot = pipelineRoot;
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            testCase.Gateway = flimgui.controller.PipelineGateway(testCase.PipelineRoot);
        end
    end

    methods (Test)
        function testBackendHookForwardersRemainCallableAcrossPathScopes(testCase)
            session = flimgui.model.RunSession();
            service = flimgui.controller.BatchRunService(testCase.Gateway, session);
            publicMethods = string(methods(service));
            testCase.verifyTrue(ismember("onLog", publicMethods));
            testCase.verifyTrue(ismember("onProgress", publicMethods));

            service.onLog(struct('level', 'info', 'identifier', '', ...
                'message', 'hook-forwarder-smoke'));
            testCase.verifyEqual(session.LogEntries(end).message, ...
                'hook-forwarder-smoke');
        end

        function testLowResBatchMatchesReferenceScript(testCase)
            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');

            scratchGui = makeTinyDatasetSubset(sourceRoot, 2);
            testCase.addTeardown(@() rmdir(scratchGui, 's'));
            scratchScript = makeTinyDatasetSubset(sourceRoot, 2);
            testCase.addTeardown(@() rmdir(scratchScript, 's'));

            config = testCase.Gateway.getDefaultConfig();
            config.output.saveOverlays = false; % faster; overlay saving is exercised elsewhere
            config.stats.randomSeed = 42;
            % Force the deterministic classical (Otsu+morphology) segmenter
            % instead of the default 'auto' (Cellpose AI, with classical
            % fallback on error). This test's job is to prove the public
            % GUI backend path produces IDENTICAL per-cell output to the
            % direct CLI workflow for the same input - a question
            % about our own code, not about Cellpose. 'auto' let this test
            % flake intermittently (observed: matching cell counts when run
            % alone, mismatched counts like 29 vs 27 when run as part of
            % the full suite): a real, but flaky, external Cellpose/Python
            % bridge could independently resolve 'auto' to AI for one of
            % the two runs and to the classical fallback for the other,
            % which of course segments differently - that's an AI/bridge
            % availability difference, not an orchestration bug. (The
            % pipeline itself was hardened against a single run silently
            % mixing methods across samples - see segmentLarge_FOVCells.m's
            % "NOTE ON 'auto' AND MULTI-SAMPLE BATCHES" - but that cannot
            % make two SEPARATE runs, GUI vs script, agree on which method
            % 'auto' resolves to.) testSegmentationFallback.m uses this
            % same 'classical' override for the same reason. The real AI
            % path still gets exercised, with a deliberately looser
            % comparison, by testHighResBatchMatchesReferenceScriptWithAiDependency
            % below.
            config.lowRes.segmentationMethod = 'classical';

            session = flimgui.model.RunSession();
            service = flimgui.controller.BatchRunService(testCase.Gateway, session);
            guiResults = service.run(scratchGui, config, []);

            scriptResults = runReferencePipelineScript(testCase.PipelineRoot, scratchScript, config);

            testCase.verifyEqual(guiResults.mode, scriptResults.mode);
            testCase.verifyEqual(guiResults.status, 'completed');
            testCase.verifyEqual(height(guiResults.mainTable), height(scriptResults.mainTable));
            testCase.verifyMainTableRowsEqual(guiResults.mainTable, scriptResults.mainTable);
            testCase.verifyEqual(guiResults.groupAssignments, scriptResults.groupAssignments);

            loadedResults = service.loadPreviousRun(guiResults.outputRoot);
            testCase.verifyEqual(loadedResults.status, 'completed');
            testCase.verifyEqual(loadedResults.mainTable, guiResults.mainTable);
            testCase.verifyEqual(loadedResults.groupAssignments, guiResults.groupAssignments);
            testCase.verifyEqual(loadedResults.manifest.schemaVersion, 3);
            artifactIDs = string({loadedResults.manifest.artifacts.id});
            testCase.verifyTrue(ismember("mainTable", artifactIDs));
            testCase.verifyTrue(ismember("groupAssignments", artifactIDs));
        end

        function testHighResMissingDependencyErrorsIdenticallyOnBothPaths(testCase)
            sourceRoot = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-18h', 'RawData High Res');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real high-res dataset not present - skipping.');

            scratchGui = makeTinyDatasetSubset(sourceRoot, 2);
            testCase.addTeardown(@() rmdir(scratchGui, 's'));
            scratchScript = makeTinyDatasetSubset(sourceRoot, 2);
            testCase.addTeardown(@() rmdir(scratchScript, 's'));

            config = testCase.Gateway.getDefaultConfig();
            config.output.saveOverlays = false;
            config.highRes.segmentationMethod = 'ai';
            config.segmentationDependencyDir = fullfile(tempname(), ...
                'intentionally-incomplete-unet-dependency');

            session = flimgui.model.RunSession();
            service = flimgui.controller.BatchRunService(testCase.Gateway, session);
            testCase.verifyError(@() service.run(scratchGui, config, []), ...
                'validateConfiguration:SegmentationDependencyDirNotFound');
            testCase.verifyError(...
                @() runReferencePipelineScript(testCase.PipelineRoot, scratchScript, config), ...
                'validateConfiguration:SegmentationDependencyDirNotFound');
        end

        function testHighResBatchMatchesReferenceScriptWithAiDependency(testCase)
            % Bonus AI-path smoke test: points segmentationDependencyDir at
            % the read-only reference copy in the sibling Original_FLIM_Codes
            % project folder (never modified) so the real U-Net path gets
            % exercised at least once, not just the classical fallback.
            sourceRoot = fullfile(testCase.ProjectRoot, 'HighRes_FLIM', 'Sample Datasets', ...
                'HUVEC-P6-50P-18h', 'RawData High Res');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real high-res dataset not present - skipping.');

            refSegDir = fullfile(fileparts(testCase.ProjectRoot), 'Original_FLIM_Codes', ...
                'Matlab Segmentation model and functions');
            testCase.assumeTrue(isfolder(refSegDir), ...
                'Reference U-Net segmentation folder not present - skipping AI-path smoke test.');

            scratchGui = makeTinyDatasetSubset(sourceRoot, 1);
            testCase.addTeardown(@() rmdir(scratchGui, 's'));
            scratchScript = makeTinyDatasetSubset(sourceRoot, 1);
            testCase.addTeardown(@() rmdir(scratchScript, 's'));

            config = testCase.Gateway.getDefaultConfig();
            config.output.saveOverlays = false;
            config.segmentationDependencyDir = refSegDir;

            session = flimgui.model.RunSession();
            service = flimgui.controller.BatchRunService(testCase.Gateway, session);
            guiResults = service.run(scratchGui, config, []);

            scriptResults = runReferencePipelineScript(testCase.PipelineRoot, scratchScript, config);

            testCase.verifyEqual(height(guiResults.cellNetworkTable), height(scriptResults.cellNetworkTable));
            if height(scriptResults.cellNetworkTable) > 0
                testCase.verifyEqual(guiResults.cellNetworkTable.NADH_Lifetime_Avg_Cyto_ns, ...
                    scriptResults.cellNetworkTable.NADH_Lifetime_Avg_Cyto_ns, 'AbsTol', 1e-10);
            end
        end

        function testCancellationHookReturnsCancelledManifest(testCase)
            sourceRoot = fullfile(testCase.ProjectRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
            testCase.assumeTrue(isfolder(sourceRoot), 'Real Large_FOV dataset not present - skipping.');

            scratch = makeTinyDatasetSubset(sourceRoot, 1);
            testCase.addTeardown(@() rmdir(scratch, 's'));
            config = testCase.Gateway.getDefaultConfig();
            config.output.saveOverlays = false;
            config.lowRes.segmentationMethod = 'classical';

            session = flimgui.model.RunSession();
            service = flimgui.controller.BatchRunService(testCase.Gateway, session);
            result = service.run(scratch, config, @(~) session.requestCancel());

            testCase.verifyEqual(result.status, 'cancelled');
            testCase.verifyTrue(result.cancelled);
            manifest = jsondecode(fileread(fullfile(result.outputRoot, 'RunManifest.json')));
            testCase.verifyEqual(manifest.status, 'cancelled');
            testCase.verifyTrue(isfield(manifest, 'cancellation'));
        end
    end

    methods (Access = private)
        function verifyMainTableRowsEqual(testCase, tblA, tblB)
            vars = tblB.Properties.VariableNames;
            for i = 1:numel(vars)
                for r = 1:height(tblB)
                    a = tblA{r, vars{i}}{1};
                    b = tblB{r, vars{i}}{1};
                    testCase.verifyEqual(a, b, ...
                        sprintf('Mismatch in column "%s", row %d', vars{i}, r));
                end
            end
        end
    end
end
