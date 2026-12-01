classdef testAppLifecycle < matlab.uitest.TestCase
    %TESTAPPLIFECYCLE Close the real App, then finish a run without UI noise.

    properties (Constant)
        GuiRoot = fileparts(fileparts(mfilename('fullpath')))
    end

    methods (TestClassSetup)
        function addGuiPath(testCase)
            addpath(testCase.GuiRoot);
        end
    end

    methods (Test)
        function testCloseDisablesPresentationNotificationsButRetainsState(testCase)
            app = launchFlimGui();
            testCase.addTeardown(@() testAppLifecycle.deleteIfValid(app.Figure));
            app.Figure.Visible = 'off';
            session = app.Session;
            session.RunStatus = "running";

            closeCallback = app.Figure.CloseRequestFcn;
            closeCallback(app.Figure, []);
            testCase.verifyFalse(isvalid(app.Figure));
            testCase.verifyTrue(isprop(session, 'PresentationNotificationsActive'));

            % The close callback has already destroyed every view. Terminal
            % state and bounded logs must still be retained, but neither
            % event may attempt to update a deleted control.
            lastwarn('');
            session.log('info', 'post-close lifecycle probe');
            mainTable = table(1, 'VariableNames', {'Metric'}, ...
                'RowNames', {'post-close-sample'});
            runResult = struct( ...
                'status', 'completed', ...
                'config', struct('datasetRoot', '/post-close-dataset'), ...
                'outputRoot', '/post-close-output', ...
                'mainTable', mainTable);
            session.bindLoadedRun(runResult);
            [warningText, warningId] = lastwarn;

            testCase.verifyEmpty(warningText);
            testCase.verifyEmpty(warningId);
            testCase.verifyEqual(session.LogEntries(end).message, ...
                'post-close lifecycle probe');
            testCase.verifyEqual(session.RunStatus, "completed");
            testCase.verifyEqual(session.OutputRoot, "/post-close-output");
            testCase.verifyEqual(session.MainTable, mainTable);
            if isprop(session, 'PresentationNotificationsActive')
                testCase.verifyFalse(session.PresentationNotificationsActive);
            end
        end

        function testReopeningAppOnSameSessionDoesNotReviveDeletedListeners(testCase)
            firstApp = launchFlimGui();
            testCase.addTeardown(@() testAppLifecycle.deleteIfValid(firstApp.Figure));
            firstApp.Figure.Visible = 'off';
            session = firstApp.Session;
            session.RunStatus = "running";

            closeCallback = firstApp.Figure.CloseRequestFcn;
            closeCallback(firstApp.Figure, []);
            testCase.verifyFalse(isvalid(firstApp.Figure));

            secondApp = flimgui.App(firstApp.Gateway, session);
            testCase.addTeardown(@() testAppLifecycle.deleteIfValid(secondApp.Figure));
            secondApp.Figure.Visible = 'off';
            testCase.verifyTrue(session.PresentationNotificationsActive);

            lastwarn('');
            session.log('info', 'post-reopen lifecycle probe');
            mainTable = table(2, 'VariableNames', {'Metric'}, ...
                'RowNames', {'post-reopen-sample'});
            runResult = struct( ...
                'status', 'completed', ...
                'config', struct('datasetRoot', '/post-reopen-dataset'), ...
                'outputRoot', '/post-reopen-output', ...
                'mainTable', mainTable);
            session.bindLoadedRun(runResult);
            [warningText, warningId] = lastwarn;

            testCase.verifyEmpty(warningText);
            testCase.verifyEmpty(warningId);
            testCase.verifyEqual(session.LogEntries(end).message, ...
                'post-reopen lifecycle probe');
            testCase.verifyEqual(session.RunStatus, "completed");
            testCase.verifyEqual(session.OutputRoot, "/post-reopen-output");
            testCase.verifyEqual(session.MainTable, mainTable);
        end
    end

    methods (Static, Access = private)
        function deleteIfValid(figureHandle)
            if ~isempty(figureHandle) && isvalid(figureHandle)
                delete(figureHandle);
            end
        end
    end
end
