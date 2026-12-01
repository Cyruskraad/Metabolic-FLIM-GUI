function panel = selectGuidedWorkspace(testCase, app, title)
%SELECTGUIDEDWORKSPACE Drive the real phase and context controls.
% Every Run journey explicitly applies and reviews through visible controls.
if strcmp(title, 'Batch Run')
    selectGuidedWorkspace(testCase, app, 'Config');
    testCase.press(findobj(app.Figure, 'Tag', 'ConfigApply'));
    testCase.assertFalse(app.Session.ConfigDraftDirty);
    selectGuidedWorkspace(testCase, app, 'Review');
    testCase.press(findobj(app.Figure, 'Tag', 'PrepareReviewButton'));
    testCase.assertTrue(app.Session.isPreflightCurrent(), ...
        'Real Run gestures require successful authoritative Review.');
end
visibleTitle = title;
if ismember(title, {'Dataset', 'Config', 'Review'})
    phase = 'Prepare'; selectorTag = 'PrepareContextDropdown';
    if strcmp(title, 'Config'), visibleTitle = 'Essential settings'; end
elseif strcmp(title, 'Batch Run')
    phase = 'Run'; selectorTag = 'PhaseRunWorkspaceSelector';
else
    phase = 'Explore'; selectorTag = 'PhaseExploreWorkspaceSelector';
end
testCase.press(findobj(app.Figure, 'Tag', ['Phase' phase]));
testCase.choose(findobj(app.Figure, 'Tag', selectorTag), visibleTitle);
panel = findobj(app.Figure, 'Tag', ['Workspace' matlab.lang.makeValidName(title)]);
testCase.verifyEqual(char(panel.Visible), 'on');
end
