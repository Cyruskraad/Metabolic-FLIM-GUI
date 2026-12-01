classdef testClusteringTab < matlab.uitest.TestCase
    % The tab renders only the canonical ClusterAssignments artifact.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    properties
        Figure
        Session
        Service
        Comparison
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (TestMethodSetup)
        function setup(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            testCase.Session = flimgui.model.RunSession();
            testCase.Service = flimgui.controller.ClusteringService(gateway, testCase.Session);
            testCase.Comparison = flimgui.controller.ComparisonService(gateway, testCase.Session);
            testCase.Figure = uifigure('Visible', 'on', 'Position', [0 0 1000 700]);
            testCase.addTeardown(@() delete(testCase.Figure));
        end
    end

    methods (Test)
        function testUnavailableArtifactDisablesLoad(testCase)
            flimgui.view.tabs.ClusteringTab(testCase.Figure, testCase.Service, ...
                testCase.Comparison, testCase.Session);
            button = findobj(testCase.Figure, 'Tag', 'LoadCliClusteringButton');
            testCase.verifyEqual(char(button.Enable), 'off');
            labels = findobj(testCase.Figure, 'Type', 'uilabel');
            testCase.verifyTrue(any(contains(string({labels.Text}), 'ClusterAssignments.mat')));
        end

        function testCanonicalArtifactRendersWithoutRefitting(testCase)
            profiles = table([1; 2], [2; 1], [0.25; 0.75], ...
                'VariableNames', {'Cluster', 'Size', 'Mean_ORR'});
            result = struct( ...
                'embedding2D', [0.1 0.2; 0.3 0.4; 0.8 0.9], ...
                'labels', [1; 1; 2], ...
                'clusterProfiles', profiles, ...
                'silhouetteScores', [0.7; 0.8; 0.9], ...
                'k', 2, 'method', 'kmeans');
            testCase.Session.LoadedRun = struct('clusterAssignments', struct( ...
                'clusterResult', result, ...
                'cellInfo', table(["C1"; "C2"; "C3"], ...
                    'VariableNames', {'CellID'})));
            flimgui.view.tabs.ClusteringTab(testCase.Figure, testCase.Service, ...
                testCase.Comparison, testCase.Session);
            button = findobj(testCase.Figure, 'Tag', 'LoadCliClusteringButton');
            testCase.verifyEqual(char(button.Enable), 'on');
            testCase.press(button);
            scatters = findall(testCase.Figure, 'Type', 'scatter');
            plottedX = sort([scatters.XData]);
            testCase.verifyEqual(plottedX, sort(result.embedding2D(:, 1))', 'AbsTol', 0);
            tables = findobj(testCase.Figure, 'Type', 'uitable');
            testCase.verifyTrue(any(arrayfun(@(t) size(t.Data, 1) == 2, tables)));
        end

        function testLoadingAnotherRunClearsRenderedClustering(testCase)
            testCase.Session.bindLoadedRun(testCase.clusterRun([0.1 0.2; 0.3 0.4; 0.8 0.9]));
            flimgui.view.tabs.ClusteringTab(testCase.Figure, testCase.Service, ...
                testCase.Comparison, testCase.Session);
            button = findobj(testCase.Figure, 'Tag', 'LoadCliClusteringButton');
            testCase.press(button);
            testCase.verifyNotEmpty(findall(testCase.Figure, 'Type', 'scatter'));
            tables = findobj(testCase.Figure, 'Type', 'uitable');
            testCase.verifyTrue(any(arrayfun(@(t) size(t.Data, 1) == 2, tables)));

            testCase.Session.bindLoadedRun(testCase.clusterRun([10 20; 30 40; 80 90]));
            drawnow;

            testCase.verifyEmpty(findall(testCase.Figure, 'Type', 'scatter'));
            testCase.verifyTrue(all(arrayfun(@(t) isempty(t.Data), tables)));
        end
    end

    methods (Access = private)
        function run = clusterRun(~, embedding)
            profiles = table([1; 2], [2; 1], [0.25; 0.75], ...
                'VariableNames', {'Cluster', 'Size', 'Mean_ORR'});
            result = struct( ...
                'embedding2D', embedding, ...
                'labels', [1; 1; 2], ...
                'clusterProfiles', profiles, ...
                'silhouetteScores', [0.7; 0.8; 0.9], ...
                'k', 2, 'method', 'kmeans');
            run = struct('status', 'completed', 'outputRoot', tempdir, ...
                'manifest', struct('status', 'completed'), ...
                'clusterAssignments', struct('clusterResult', result, ...
                    'cellInfo', table(["C1"; "C2"; "C3"], ...
                        'VariableNames', {'CellID'})));
        end
    end
end
