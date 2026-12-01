classdef testAppTheme < matlab.unittest.TestCase
    %TESTAPPTHEME Tests for AppTheme, including the Epic 0 additions
    %   (new tab icons, ClusterPalette, clusterColor).

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            if isempty(which('flimgui.view.AppTheme'))
                addpath(testCase.GuiRoot);
            end
        end
    end

    methods (Test)
        function testNewIconsAreNonEmptyAndDistinct(testCase)
            icon = flimgui.view.AppTheme.Icon;
            testCase.verifyNotEmpty(icon.Clustering);
            testCase.verifyNotEmpty(icon.ManualSegmentation);
            testCase.verifyNotEmpty(icon.Compare);
            allIcons = {icon.Dataset, icon.Config, icon.Preview, icon.BatchRun, icon.Results, ...
                icon.Statistics, icon.PublicationFigure, icon.Dependencies, ...
                icon.Clustering, icon.ManualSegmentation, icon.Compare};
            testCase.verifyEqual(numel(unique(allIcons)), numel(allIcons), ...
                'Every tab icon should be visually distinct.');
        end

        function testTabTitleWorksForNewIcons(testCase)
            titleText = flimgui.view.AppTheme.tabTitle('Clustering', 'Clustering');
            testCase.verifyTrue(endsWith(titleText, 'Clustering'));
            testCase.verifyGreaterThan(strlength(titleText), strlength('Clustering'));
        end

        function testClusterColorCyclesThroughPalette(testCase)
            palette = flimgui.view.AppTheme.ClusterPalette;
            n = size(palette, 1);
            testCase.verifyEqual(flimgui.view.AppTheme.clusterColor(1), palette(1, :));
            testCase.verifyEqual(flimgui.view.AppTheme.clusterColor(n), palette(n, :));
            testCase.verifyEqual(flimgui.view.AppTheme.clusterColor(n + 1), palette(1, :));
            testCase.verifyEqual(flimgui.view.AppTheme.clusterColor(2 * n + 3), palette(3, :));
        end

        function testDarkPaletteStillWorksAfterIconAdditions(testCase)
            dark = flimgui.view.AppTheme.darkPalette();
            testCase.verifyTrue(isfield(dark, 'AppBackground'));
            testCase.verifyTrue(isfield(dark, 'Success'));
        end

        function testSelectedStudioUsesHighContrastDarkScientificPalette(testCase)
            colors = flimgui.view.AppTheme.Color;
            testCase.verifyLessThan(mean(colors.AppBackground), 0.2);
            testCase.verifyLessThan(mean(colors.PanelBackground), 0.2);
            testCase.verifyGreaterThan(mean(colors.TextPrimary), 0.8);
            testCase.verifyGreaterThan(norm(colors.TextPrimary - colors.AppBackground), 1.1);
        end
    end
end
