classdef testPhasorDataAdapter < matlab.unittest.TestCase
    % Adapter stacks saved coordinates; it does not derive phasor values.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testRejectsNoncanonicalValue(testCase)
            testCase.verifyFalse(flimgui.model.PhasorDataAdapter.isCanonicalArtifact(struct()));
            testCase.verifyError(@() flimgui.model.PhasorDataAdapter.stackCanonicalArtifact( ...
                struct(), 'NADH Only'), 'flimgui:invalidPhasorArtifact');
        end

        function testStacksBothChannelsWithoutChangingCoordinates(testCase)
            nadh = table(["N1"; "N2"; "bad"], [0.1; 0.2; NaN], ...
                [0.3; 0.4; 0.5], 'VariableNames', {'CellID', 'G', 'S'});
            fad = table(["F1"; "F2"], [0.6; 0.7], [0.2; Inf], ...
                'VariableNames', {'CellID', 'G', 'S'});
            artifact = struct('phasorNADH', nadh, 'phasorFAD', fad);
            [GS, channelIdx, hover, channelNames] = ...
                flimgui.model.PhasorDataAdapter.stackCanonicalArtifact( ...
                artifact, 'Both Channels (NADH + FAD)');
            testCase.verifyEqual(GS, [0.1 0.3; 0.2 0.4; 0.6 0.2], 'AbsTol', 0);
            testCase.verifyEqual(channelIdx, [1; 1; 2]);
            testCase.verifyEqual(channelNames, {'NADH', 'FAD'});
            testCase.verifyEqual(hover, {'N1 (NADH)'; 'N2 (NADH)'; 'F1 (FAD)'});
        end

        function testChannelSelectionIsExact(testCase)
            artifact = struct( ...
                'phasorNADH', table(0.11, 0.22, 'VariableNames', {'G', 'S'}), ...
                'phasorFAD', table(0.33, 0.44, 'VariableNames', {'G', 'S'}));
            [GS, idx, ~, names] = flimgui.model.PhasorDataAdapter. ...
                stackCanonicalArtifact(artifact, 'FAD Only');
            testCase.verifyEqual(GS, [0.33 0.44], 'AbsTol', 0);
            testCase.verifyEqual(idx, 1);
            testCase.verifyEqual(names, {'FAD'});
        end

        function testMalformedTableFailsClosed(testCase)
            artifact = struct('phasorNADH', table(0.2, 'VariableNames', {'G'}));
            testCase.verifyError(@() flimgui.model.PhasorDataAdapter. ...
                stackCanonicalArtifact(artifact, 'NADH Only'), ...
                'flimgui:invalidPhasorArtifact');
        end
    end
end
