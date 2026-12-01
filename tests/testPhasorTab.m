classdef testPhasorTab < matlab.uitest.TestCase
    % The tab renders exact canonical G/S values and their provenance.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testNoArtifactDisablesRender(testCase)
            [fig, session, configService, comparison] = testCase.makeContext();
            flimgui.view.tabs.PhasorTab(fig, configService, comparison, session);
            button = findobj(fig, 'Tag', 'RenderCliPhasorButton');
            testCase.verifyEqual(char(button.Enable), 'off');
        end

        function testCanonicalArtifactPlotsExactCoordinates(testCase)
            [fig, session, configService, comparison] = testCase.makeContext();
            session.LoadedRun = struct('phasorCoordinates', struct( ...
                'phasorNADH', table(["N1"; "N2"], [0.1; 0.2], [0.3; 0.4], ...
                    'VariableNames', {'CellID', 'G', 'S'}), ...
                'phasorFAD', table("F1", 0.6, 0.2, ...
                    'VariableNames', {'CellID', 'G', 'S'})));
            session.Manifest = struct('config', struct('phasor', ...
                struct('laserRepRateMHz', 80)));
            flimgui.view.tabs.PhasorTab(fig, configService, comparison, session);
            disclosure = findobj(fig, 'Tag', 'PhasorProvenanceDisclosure');
            testCase.verifySubstring(disclosure.Text, 'does not derive or recalculate G/S');
            testCase.verifySubstring(disclosure.Text, '80 MHz');
            button = findobj(fig, 'Tag', 'RenderCliPhasorButton');
            testCase.press(button);
            scatters = findall(fig, 'Type', 'scatter');
            testCase.verifyEqual(sort([scatters.XData]), [0.1 0.2 0.6], 'AbsTol', 0);
            tables = findobj(fig, 'Type', 'uitable');
            testCase.verifyTrue(any(arrayfun(@(t) size(t.Data, 1) == 3, tables)));
        end

        function testLoadingAnotherRunClearsRenderedPhasor(testCase)
            [fig, session, configService, comparison] = testCase.makeContext();
            session.bindLoadedRun(testCase.phasorRun([0.1; 0.2], [0.3; 0.4]));
            flimgui.view.tabs.PhasorTab(fig, configService, comparison, session);
            button = findobj(fig, 'Tag', 'RenderCliPhasorButton');
            testCase.press(button);
            testCase.verifyNotEmpty(findall(fig, 'Type', 'scatter'));
            tables = findobj(fig, 'Type', 'uitable');
            testCase.verifyTrue(any(arrayfun(@(t) size(t.Data, 1) == 3, tables)));

            session.bindLoadedRun(testCase.phasorRun([0.7; 0.8], [0.1; 0.2]));
            drawnow;

            testCase.verifyEmpty(findall(fig, 'Type', 'scatter'));
            testCase.verifyTrue(all(arrayfun(@(t) isempty(t.Data), tables)));
        end
    end

    methods (Access = private)
        function [fig, session, configService, comparison] = makeContext(testCase)
            root = flimgui.controller.PipelineLocator.locate(testCase.GuiRoot);
            testCase.assertNotEmpty(root);
            gateway = flimgui.controller.PipelineGateway(root);
            session = flimgui.model.RunSession();
            configService = flimgui.controller.ConfigService(gateway, session);
            comparison = flimgui.controller.ComparisonService(gateway, session);
            fig = uifigure('Visible', 'on', 'Position', [0 0 900 650]);
            testCase.addTeardown(@() delete(fig));
        end

        function run = phasorRun(~, g, s)
            run = struct('status', 'completed', 'outputRoot', tempdir, ...
                'manifest', struct('status', 'completed', 'config', ...
                    struct('phasor', struct('laserRepRateMHz', 80))), ...
                'phasorCoordinates', struct( ...
                    'phasorNADH', table(["N1"; "N2"], g, s, ...
                        'VariableNames', {'CellID', 'G', 'S'}), ...
                    'phasorFAD', table("F1", 0.6, 0.2, ...
                        'VariableNames', {'CellID', 'G', 'S'})));
        end
    end
end
