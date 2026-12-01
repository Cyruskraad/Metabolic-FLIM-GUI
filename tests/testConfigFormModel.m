classdef testConfigFormModel < matlab.unittest.TestCase
    methods (Test)
        function testThreeWayDraftMergePreservesUnknownValuesAndReportsConflicts(testCase)
            testCase.assertTrue(ismethod('flimgui.model.ConfigFormModel', 'mergeDraft'));
            base = struct('science', struct('a', 1, 'b', 2), ...
                'future', struct('callback', @(x) x, 'empty', struct(), 'list', {{}}));
            draft = base; draft.science.a = 9;
            applied = base; applied.science.b = 7; applied.future.added = 'future-v9';
            [merged, conflicts] = flimgui.model.ConfigFormModel.mergeDraft(base, draft, applied);
            expected = applied; expected.science.a = 9;
            testCase.verifyEqual(merged, expected); testCase.verifyEmpty(conflicts);
            applied.science.a = 8;
            [merged, conflicts] = flimgui.model.ConfigFormModel.mergeDraft(base, draft, applied);
            testCase.verifyEqual(conflicts, {'science.a'});
            testCase.verifyEqual(merged.science.a, 9);
            applied = rmfield(base, 'future');
            [merged, conflicts] = flimgui.model.ConfigFormModel.mergeDraft(base, draft, applied);
            testCase.verifyFalse(isfield(merged, 'future')); testCase.verifyEmpty(conflicts);
        end
        function testEssentialProfileContainsExactPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath'))); addpath(root);
            gateway = flimgui.controller.PipelineGateway(flimgui.controller.PipelineLocator.locate(root));
            service = flimgui.controller.ConfigService(gateway, flimgui.model.RunSession());
            nodes = flimgui.model.ConfigFormModel.build(service.getDefaultConfig(), service.fieldHints());
            testCase.assertTrue(ismethod('flimgui.model.ConfigFormModel', 'filter'));
            selected = flimgui.model.ConfigFormModel.filter(nodes, '', 'essential');
            paths = testConfigFormModel.leaves(selected);
            expected = {'datasetRoot','outputRoot','resolutionMode','lowRes.segmentationMethod', ...
                'highRes.segmentationMethod','grouping.controlKeyword','grouping.treatmentKeyword', ...
                'stats.statisticalUnit','stats.multipleComparisonCorrection','qc.enabled', ...
                'phasor.enabled','clustering.enabled','classification.enabled'};
            testCase.verifyEqual(sort(paths), sort(expected));
            testCase.verifyEqual(flimgui.model.ConfigFormModel.filter(nodes, '', 'advanced'), nodes);
        end
        function testSearchMatchesFriendlyLabelPathAndUnits(testCase)
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('threshold') = struct('label', 'Maximum nucleus area', 'unit', 'px');
            nodes = flimgui.model.ConfigFormModel.build(struct('threshold', 1, 'other', 2), hints);
            testCase.assertTrue(ismethod('flimgui.model.ConfigFormModel', 'filter'));
            for query = {'maximum nucleus', 'threshold', 'px'}
                selected = flimgui.model.ConfigFormModel.filter(nodes, query{1}, 'advanced');
                testCase.verifyEqual({selected.path}, {'threshold'});
            end
            testCase.verifyEmpty(flimgui.model.ConfigFormModel.filter(nodes, 'no match', 'advanced'));
        end
    end
    methods (Static, Access = private)
        function paths = leaves(nodes)
            paths = {};
            for node = nodes
                if strcmp(node.valueType, 'struct') && ~isempty(node.children)
                    paths = [paths testConfigFormModel.leaves(node.children)]; %#ok<AGROW>
                else
                    paths{end+1} = node.path; %#ok<AGROW>
                end
            end
        end
    end
end
