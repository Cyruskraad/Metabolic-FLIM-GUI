classdef testClusterDataAdapter < matlab.unittest.TestCase
    %TESTCLUSTERDATAADAPTER Presentation labels only; no clustering science.

    methods (TestClassSetup)
        function addGuiPath(~)
            guiRoot = fileparts(fileparts(mfilename('fullpath')));
            if isempty(which('flimgui.model.ClusterDataAdapter'))
                addpath(guiRoot);
            end
        end
    end

    methods (Test)
        function testUsesRowNamesFirst(testCase)
            tbl = table([1; 2], 'VariableNames', {'CellID'}, ...
                'RowNames', {'Sample_A', 'Sample_B'});
            testCase.verifyEqual( ...
                flimgui.model.ClusterDataAdapter.resolveHoverLabels(tbl), ...
                {'Sample_A'; 'Sample_B'});
        end

        function testUsesCanonicalIdentifierColumn(testCase)
            tbl = table([11; 12], [3; 4], ...
                'VariableNames', {'CellID', 'Metric'});
            testCase.verifyEqual( ...
                flimgui.model.ClusterDataAdapter.resolveHoverLabels(tbl), ...
                {'11'; '12'});
        end

        function testFallsBackToArtifactRow(testCase)
            tbl = table([3; 4], 'VariableNames', {'Metric'});
            testCase.verifyEqual( ...
                flimgui.model.ClusterDataAdapter.resolveHoverLabels(tbl), ...
                {'Row 1'; 'Row 2'});
        end

        function testScientificPoolingMethodsAreNotExposed(testCase)
            publicMethods = string(methods('flimgui.model.ClusterDataAdapter'));
            forbidden = ["oneSampleTable", "pooledLowResSamplesTable", ...
                "pooledHighResCellsTable", "discoverNumericVariables", ...
                "extractNumericMatrix"];
            testCase.verifyFalse(any(ismember(forbidden, publicMethods)));
        end
    end
end
