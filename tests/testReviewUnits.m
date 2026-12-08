classdef testReviewUnits < matlab.uitest.TestCase
    % Exercise the preflight summary against the calibrated shipped examples.
    methods (Test)
        function distinguishLegacyAndDishSettings(testCase)
            addpath(fileparts(fileparts(mfilename('fullpath'))));
            app = launchFlimGui();
            testCase.addTeardown(@() delete(app.Figure));
            examples = fullfile(fileparts(char(app.Gateway.PipelineRoot)), ...
                'SyntheticDataGenerator', 'examples');
            root = fullfile(examples, 'LowRes_FLIM', 'Sample_Datasets');
            if ~isfolder(root)
                % The pinned 1.0.0 backend ships the earlier fitted-map fixtures.
                root = fullfile(examples, 'Synthetic_LargeFOV', 'RawData');
            end
            testCase.assumeTrue(isfolder(root),'Paired example unavailable.');
            c = app.Session.Config;
            testCase.assumeTrue(isfield(c.stats,'acquisitionAware'),'Legacy API.');
            c.datasetRoot = root;
            c.lowRes.segmentationMethod = 'classical';
            c.outputRoot = tempname;
            app.navigateTo('Review');
            for i = 1:3
                c.stats.acquisitionAware.enabled = i ~= 3;
                if i == 1
                    c.stats.acquisitionAware.dishPattern = '';
                else
                    c.stats.acquisitionAware.dishPattern = 'PD\s*(\d+)';
                end
                app.Session.Config = c;
                app.Session.notifyStateChanged();
                testCase.press(findobj(app.Figure,'Tag','PrepareReviewButton'));
                testCase.assertTrue(app.Session.isPreflightCurrent());
                lines = string(findobj(app.Figure,'Tag','PrepareReviewSummary').Value);
                expected = ["No dish pattern","Dish pattern","Field-aware analysis is off"];
                testCase.verifyTrue(any(startsWith(lines,expected(i))));
                testCase.verifyTrue(any(contains(lines,"Legacy comparison unit")));
                testCase.verifyEqual(app.Session.Config,c);
                testCase.verifyFalse(isfolder(c.outputRoot));
            end
        end
    end
end
