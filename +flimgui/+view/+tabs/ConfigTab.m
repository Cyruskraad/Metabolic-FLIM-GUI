classdef ConfigTab < handle
    % One complete unapplied draft shared by Essential, Advanced and search.
    properties
        ConfirmDiscardFcn = []
    end
    properties (Access = private)
        Parent
        ConfigService
        Session
        FormBuilder
        DraftConfig
        BaseConfig
        Profile = 'essential'
        Search
        Message
        IndependenceWarning
        ReconciliationConflicts cell = {}
    end
    methods
        function obj = ConfigTab(parent, service, session)
            obj.Parent = parent; obj.ConfigService = service; obj.Session = session;
            obj.buildUI();
            obj.loadConfig(obj.currentOrDefaultConfig());
        end
        function config = draftConfig(obj)
            obj.syncDraft();
            config = obj.DraftConfig;
        end
        function ok = setProfile(obj, profile)
            ok = obj.syncDraft();
            if ~ok, return; end
            if strcmp(obj.Profile, profile), return; end
            obj.Profile = char(profile);
            obj.Search.Value = '';
            obj.Search.Visible = obj.onOff(strcmp(obj.Profile, 'advanced'));
            obj.IndependenceWarning.Visible = obj.onOff(~strcmp(obj.Profile, 'advanced'));
            obj.render();
        end
        function activatePresentation(obj)
            obj.syncDraft();
        end
        function deactivatePresentation(obj)
            obj.syncDraft();
        end
        function refresh(obj)
            obj.onReload();
        end
    end
    methods (Access = private)
        function config = currentOrDefaultConfig(obj)
            config = obj.Session.Config;
            if isempty(config), config = obj.ConfigService.getDefaultConfig(); end
        end
        function buildUI(obj)
            outer = uigridlayout(obj.Parent, [4 1]);
            outer.RowHeight = {36, 36, 48, '1x'};
            flimgui.view.AppTheme.applyPageDefaults(outer);
            toolbar = uigridlayout(outer, [1 4]);
            toolbar.ColumnWidth = {130, 90, 130, '1x'}; toolbar.Padding = [0 0 0 0];
            uibutton(toolbar, 'Text', 'Reset to Defaults', 'Tag', 'ConfigReset', ...
                'ButtonPushedFcn', @(~,~) obj.onReset());
            uibutton(toolbar, 'Text', 'Reload', 'Tag', 'ConfigReload', ...
                'ButtonPushedFcn', @(~,~) obj.onReload());
            uibutton(toolbar, 'Text', 'Apply settings', 'Tag', 'ConfigApply', 'FontWeight', 'bold', ...
                'Tooltip', 'Validate the complete draft through the CLI, then apply it.', ...
                'ButtonPushedFcn', @(~,~) obj.onApply());
            obj.Search = uieditfield(outer, 'text', 'Tag', 'ConfigSearch', 'Visible', 'off', ...
                'Placeholder', 'Search all settings by name, exact path or unit', ...
                'ValueChangedFcn', @(~,~) obj.onSearch());
            obj.Search.Layout.Row = 2;
            obj.IndependenceWarning = uilabel(outer, 'Tag', 'ConfigIndependenceWarning', 'WordWrap', 'on', ...
                'Text', 'Cell = cells; sample = image/FOV. Neither automatically establishes donor or animal independence.');
            obj.IndependenceWarning.Layout.Row = 2;
            obj.Message = uitextarea(outer, 'Editable', 'off', 'Tag', 'ConfigMessage', ...
                'Value', {'Settings are unapplied until Apply settings succeeds.'});
            obj.Message.Layout.Row = 3;
            formPanel = uipanel(outer, 'BorderType', 'none');
            formPanel.Layout.Row = 4;
            obj.FormBuilder = flimgui.view.widgets.StructFormBuilder(formPanel);
            obj.FormBuilder.ValueChangedFcn = @() obj.onEdited();
        end
        function loadConfig(obj, config)
            obj.DraftConfig = config;
            obj.BaseConfig = obj.currentOrDefaultConfig();
            obj.ReconciliationConflicts = {};
            obj.Session.ConfigDraftDirty = ~isequaln(config, obj.BaseConfig);
            obj.render();
        end
        function render(obj)
            nodes = flimgui.model.ConfigFormModel.build(obj.DraftConfig, obj.ConfigService.fieldHints());
            nodes = flimgui.model.ConfigFormModel.filter(nodes, obj.Search.Value, obj.Profile);
            obj.FormBuilder.build(nodes);
        end
        function ok = syncDraft(obj)
            ok = false;
            try
                obj.DraftConfig = obj.FormBuilder.getValues(obj.DraftConfig);
                current = obj.currentOrDefaultConfig();
                if ~isequaln(obj.BaseConfig, current)
                    [merged, conflicts] = flimgui.model.ConfigFormModel.mergeDraft(obj.BaseConfig, obj.DraftConfig, current);
                    if ~isempty(conflicts)
                        obj.ReconciliationConflicts = conflicts;
                        obj.Session.ConfigDraftDirty = true;
                        obj.Session.clearPreflight();
                        obj.Message.Value = {['Configuration conflict: ' strjoin(conflicts, ', ')], ...
                            'Applied settings changed elsewhere. Your draft is retained. Restore each named field to its applied value, or use Reload and confirm discarding the draft.'};
                        % The draft parsed successfully, so keep navigation and
                        % search available to reveal a conflicting hidden field.
                        % Apply performs the explicit fail-closed check below.
                        ok = true;
                        return;
                    end
                    obj.DraftConfig = merged;
                    obj.BaseConfig = current;
                    obj.ReconciliationConflicts = {};
                    obj.render();
                    obj.Message.Value = {'Applied changes from another page were merged with your retained draft. Apply settings to validate the complete draft.'};
                end
                obj.ReconciliationConflicts = {};
                obj.Session.ConfigDraftDirty = ~isequaln(obj.DraftConfig, obj.Session.Config);
                ok = true;
            catch ME
                obj.Session.ConfigDraftDirty = true;
                obj.Message.Value = {ME.message};
                obj.FormBuilder.highlightPath(ME.message);
            end
            if obj.Session.ConfigDraftDirty, obj.Session.clearPreflight(); end
        end
        function onEdited(obj)
            obj.syncDraft();
            obj.Session.clearPreflight();
            obj.Session.notifyStateChanged();
        end
        function onSearch(obj)
            if obj.syncDraft(), obj.render(); end
        end
        function accepted = confirmDiscard(obj, action)
            obj.syncDraft();
            accepted = true;
            if ~obj.Session.ConfigDraftDirty, return; end
            message = sprintf('%s will discard your unapplied edits. Continue?', action);
            if isempty(obj.ConfirmDiscardFcn)
                answer = uiconfirm(ancestor(obj.Parent, 'figure'), message, 'Unapplied settings', ...
                    'Options', {'Discard edits', 'Keep editing'}, 'DefaultOption', 2, 'CancelOption', 2);
                accepted = strcmp(answer, 'Discard edits');
            else
                accepted = obj.ConfirmDiscardFcn(message, action);
            end
            accepted = accepted && isvalid(obj.Parent);
        end
        function onReset(obj)
            if ~obj.confirmDiscard('Reset to Defaults'), return; end
            obj.loadConfig(obj.ConfigService.getDefaultConfig());
            obj.Session.clearPreflight(); obj.Session.notifyStateChanged();
            obj.Message.Value = {'Exact CLI defaults loaded into the draft. Apply settings before Review.'};
        end
        function onReload(obj)
            if ~obj.confirmDiscard('Reload'), return; end
            obj.loadConfig(obj.currentOrDefaultConfig());
            obj.Session.clearPreflight(); obj.Session.notifyStateChanged();
            obj.Message.Value = {'Reloaded the currently applied settings.'};
        end
        function onApply(obj)
            if ~obj.syncDraft(), return; end
            if ~isempty(obj.ReconciliationConflicts)
                obj.Session.ConfigDraftDirty = true;
                obj.Session.clearPreflight();
                obj.Message.Value = {['Apply blocked by configuration conflict: ' ...
                    strjoin(obj.ReconciliationConflicts, ', ')], ...
                    'Resolve each named setting in Advanced search, or Reload and confirm discarding the draft.'};
                return;
            end
            if obj.Session.RunStatus == "running"
                obj.Message.Value = {'Settings cannot be applied during a run.'}; return;
            end
            try
                obj.ConfigService.validate(obj.DraftConfig);
            catch ME
                obj.FormBuilder.highlightPath(ME.message);
                obj.Message.Value = {['Apply failed: ' ME.message], 'The full draft is retained. Use Advanced search to locate the named setting.'};
                obj.Session.log('warning', 'Config validation failed: %s', ME.message);
                return;
            end
            obj.BaseConfig = obj.DraftConfig;
            obj.Session.bindAppliedConfig(obj.DraftConfig);
            obj.FormBuilder.clearHighlights();
            obj.Message.Value = {'Settings applied. Open Review and run preflight before continuing to Run.'};
            obj.Session.log('info', 'Configuration applied and validated.');
        end
    end
    methods (Static, Access = private)
        function value = onOff(tf)
            if tf, value = 'on'; else, value = 'off'; end
        end
    end
end
