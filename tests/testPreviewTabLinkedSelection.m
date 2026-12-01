classdef testPreviewTabLinkedSelection < matlab.uitest.TestCase
    % Saved overlays remain inspectable without scientific recomputation.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testLoadsSavedCanonicalOverlayExactly(testCase)
            [fig, session, service, scratch] = testCase.makeContext();
            label = 'Sample A';
            sampleName = matlab.lang.makeValidName(label);
            sampleDir = fullfile(scratch, sampleName);
            mkdir(sampleDir);
            expected = uint8([0 20; 40 255]);
            imwrite(expected, fullfile(sampleDir, [sampleName, '_Masks.tiff']));
            manifest = struct('schemaVersion', 3, 'status', 'completed', ...
                'artifacts', struct('id', 'savedOverlay', ...
                'file', fullfile(sampleName, [sampleName, '_Masks.tiff']), ...
                'variable', '', 'required', false, 'state', 'completed', ...
                'reason', '', 'kind', 'overlay', 'sampleLabel', label));
            session.bindLoadedRun(struct('status', 'completed', ...
                'outputRoot', scratch, 'manifest', manifest));
            session.GroupAssignments = table(string(label), "Group", ...
                'VariableNames', {'SampleLabel', 'GroupID'});
            flimgui.view.tabs.PreviewTab(fig, service, session);
            button = findobj(fig, 'Tag', 'LoadSavedOverlayButton');
            testCase.press(button);
            images = findall(fig, 'Type', 'image');
            testCase.verifyTrue(any(arrayfun(@(h) isequal(h.CData, expected), images)));
        end

        function testMissingOverlayLeavesViewUsable(testCase)
            [fig, session, service, scratch] = testCase.makeContext();
            session.GroupAssignments = table("SampleB", "Group", ...
                'VariableNames', {'SampleLabel', 'GroupID'});
            session.OutputRoot = string(scratch);
            flimgui.view.tabs.PreviewTab(fig, service, session);
            button = findobj(fig, 'Tag', 'LoadSavedOverlayButton');
            testCase.press(button);
            testCase.verifyEqual(char(button.Enable), 'on');
            labels = findobj(fig, 'Type', 'uilabel');
            testCase.verifyTrue(any(contains(string({labels.Text}), 'No canonical saved overlay')));
        end
    end

    methods (Access = private)
        function [fig, session, service, scratch] = makeContext(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            session = flimgui.model.RunSession();
            service = flimgui.controller.SegmentationPreviewService(gateway, session);
            scratch = tempname();
            mkdir(scratch);
            testCase.addTeardown(@() rmdir(scratch, 's'));
            fig = uifigure('Visible', 'on', 'Position', [0 0 900 600]);
            testCase.addTeardown(@() delete(fig));
        end
    end
end
