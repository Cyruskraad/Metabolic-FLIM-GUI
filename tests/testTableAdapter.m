classdef testTableAdapter < matlab.unittest.TestCase
    %TESTTABLEADAPTER Tests for flimgui.model.TableAdapter.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.model.TableAdapter'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (Test)
        function testFromStructArrayBasic(testCase)
            s(1).a = 1; s(1).b = 'x';
            s(2).a = 2; s(2).b = 'y';
            [data, cols] = flimgui.model.TableAdapter.fromStructArray(s);
            testCase.verifyEqual(cols, {'a', 'b'});
            testCase.verifyEqual(data{1, 1}, 1);
            testCase.verifyEqual(data{2, 2}, 'y');
        end

        function testFromStructArrayEmpty(testCase)
            [data, cols] = flimgui.model.TableAdapter.fromStructArray(struct([]));
            testCase.verifyEmpty(data);
            testCase.verifyEmpty(cols);
        end

        function testFromStructArrayToleratesExtraColumn(testCase)
            % Simulates "the other session added a field" - nothing hardcoded should break.
            s(1).a = 1; s(1).b = 2; s(1).newMetric = 99;
            s(2).a = 3; s(2).b = 4; s(2).newMetric = 100;
            [data, cols] = flimgui.model.TableAdapter.fromStructArray(s);
            testCase.verifyTrue(ismember('newMetric', cols));
            idx = find(strcmp(cols, 'newMetric'));
            testCase.verifyEqual(data{1, idx}, 99);
        end

        function testFormatValueSummarizesVector(testCase)
            txt = flimgui.model.TableAdapter.formatValue([1 2 3 4]);
            testCase.verifyTrue(contains(txt, 'n=4'));
        end

        function testDrillDownVectorRow(testCase)
            row = struct('ORR', [0.1 0.2 0.3], 'CellIDs', {{'Cell1', 'Cell2', 'Cell3'}});
            tbl = flimgui.model.TableAdapter.drillDownVectorRow(row);
            testCase.verifyEqual(height(tbl), 3);
            testCase.verifyTrue(ismember('ORR', tbl.Properties.VariableNames));
        end

        function testFromRowNamedTableUsesPropertiesRowNamesNotRow(testCase)
            tbl = table([1; 2], [3; 4], 'VariableNames', {'x', 'y'}, ...
                'RowNames', {'GroupA', 'GroupB'});
            [data, cols] = flimgui.model.TableAdapter.fromRowNamedTable(tbl);
            testCase.verifyEqual(cols{1}, 'Group');
            testCase.verifyEqual(data{1, 1}, 'GroupA');
            testCase.verifyEqual(data{2, 1}, 'GroupB');
        end
    end
end
