classdef testClusteringService < matlab.unittest.TestCase
    % Canonical clustering is read from CLI artifacts and never refit here.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testUnavailableWithoutCanonicalArtifact(testCase)
            [service, ~] = testCase.makeService();
            status = service.capabilityStatus();
            testCase.verifyFalse(status.available);
            testCase.verifySubstring(status.reason, 'ClusterAssignments.mat');
            testCase.verifyError(@() service.getCanonicalArtifacts(), ...
                'flimgui:backendCapabilityUnavailable');
        end

        function testReturnsCanonicalArtifactWithoutMutation(testCase)
            [service, session] = testCase.makeService();
            canonical = struct('clusterResult', struct( ...
                'embedding2D', [0 0; 1 1], 'labels', [1; 2]), ...
                'cellInfo', table(["A"; "B"], 'VariableNames', {'CellID'}));
            session.LoadedRun = struct('clusterAssignments', canonical);
            artifacts = service.getCanonicalArtifacts();
            testCase.verifyEqual(artifacts.clusterAssignments, canonical);
        end

        function testOptionalCanonicalArtifactsPassThroughExactly(testCase)
            [service, session] = testCase.makeService();
            session.LoadedRun = struct( ...
                'clusterAssignments', struct('sentinel', pi), ...
                'metricModules', struct('sentinel', exp(1)), ...
                'classificationReport', struct('sentinel', sqrt(2)));
            artifacts = service.getCanonicalArtifacts();
            testCase.verifyEqual(artifacts, session.LoadedRun);
        end
    end

    methods (Access = private)
        function [service, session] = makeService(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root, 'Authoritative pipeline is required for contract tests.');
            gateway = flimgui.controller.PipelineGateway(root);
            session = flimgui.model.RunSession();
            service = flimgui.controller.ClusteringService(gateway, session);
        end
    end
end
