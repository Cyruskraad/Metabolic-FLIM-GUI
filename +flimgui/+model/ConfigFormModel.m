classdef ConfigFormModel
    %CONFIGFORMMODEL Recursive struct -> form-node classification.
    %
    %   Walks a config struct via fieldnames() (which preserves
    %   declaration order, so the form's layout order tracks
    %   getDefaultConfig.m's own field order even as it's edited) and
    %   classifies each leaf into a value type StructFormBuilder knows how
    %   to render. This is the single place that decides "what MATLAB
    %   type maps to what control type" - StructFormBuilder itself just
    %   switches on node.valueType (or node.hint.kind when present).
    %
    %   A field the pipeline adds gets a generic control automatically; a
    %   field of a type nobody anticipated is classified 'unknown' and
    %   rendered as a read-only label instead of erroring (see
    %   StructFormBuilder) - this is the core of the GUI's resilience to
    %   FLIM_Pipeline's config struct changing shape over time.

    methods (Static)
        function [merged, conflicts] = mergeDraft(base, draft, applied, parentPath)
            % Three-way GUI draft reconciliation, with no scientific rules.
            arguments
                base (1,1) struct
                draft (1,1) struct
                applied (1,1) struct
                parentPath (1,:) char = ''
            end
            merged = draft;
            conflicts = {};
            names = unique([fieldnames(base); fieldnames(draft); fieldnames(applied)], 'stable');
            for i = 1:numel(names)
                name = names{i};
                hasB = isfield(base, name); hasD = isfield(draft, name); hasA = isfield(applied, name);
                b = []; d = []; a = [];
                if hasB, b = base.(name); end
                if hasD, d = draft.(name); end
                if hasA, a = applied.(name); end
                if isempty(parentPath), path = name; else, path = [parentPath '.' name]; end
                if hasD == hasB && isequaln(d, b)
                    if hasA
                        merged.(name) = a;
                    elseif isfield(merged, name)
                        merged = rmfield(merged, name);
                    end
                elseif (hasA == hasB && isequaln(a, b)) || (hasA == hasD && isequaln(a, d))
                    % Only the local draft changed, or both writers agree.
                elseif hasB && hasD && hasA && isstruct(b) && isscalar(b) && ...
                        isstruct(d) && isscalar(d) && isstruct(a) && isscalar(a)
                    [merged.(name), nested] = flimgui.model.ConfigFormModel.mergeDraft(b, d, a, path);
                    conflicts = [conflicts nested]; %#ok<AGROW>
                else
                    conflicts{end+1} = path; %#ok<AGROW>
                end
            end
        end

        function nodes = build(configStruct, hints, parentPath)
            arguments
                configStruct (1,1) struct
                hints = containers.Map('KeyType', 'char', 'ValueType', 'any')
                parentPath (1,:) char = ''
            end
            names = fieldnames(configStruct);
            nodes = struct('path', {}, 'label', {}, 'valueType', {}, ...
                'value', {}, 'hint', {}, 'children', {});
            for i = 1:numel(names)
                name = names{i};
                value = configStruct.(name);
                if isempty(parentPath)
                    path = name;
                else
                    path = [parentPath '.' name];
                end
                nodes(end+1) = flimgui.model.ConfigFormModel.classify(name, path, value, hints); %#ok<AGROW>
            end
        end

        function node = classify(name, path, value, hints)
            node = struct('path', path, 'label', name, 'valueType', '', ...
                'value', {value}, 'hint', [], 'children', []);
            node.label = strtrim(regexprep(regexprep(name, '([a-z])([A-Z])', '$1 $2'), '_', ' '));

            if isKey(hints, path)
                node.hint = hints(path);
                if isfield(node.hint, 'label'), node.label = node.hint.label; end
            end
            unit = regexp(name, '_(um|px|ns|au)$', 'tokens', 'once');
            if ~isempty(unit)
                if isempty(node.hint), node.hint = struct(); end
                if ~isfield(node.hint, 'unit'), node.hint.unit = unit{1}; end
            end

            if isstruct(value) && isscalar(value)
                node.valueType = 'struct';
                node.children = flimgui.model.ConfigFormModel.build(value, hints, path);
            elseif isa(value, 'function_handle')
                node.valueType = 'functionHandle';
            elseif islogical(value) && isscalar(value)
                node.valueType = 'logical';
            elseif isnumeric(value) && isscalar(value)
                node.valueType = 'numericScalar';
            elseif isnumeric(value) && isvector(value) && ~isempty(value)
                node.valueType = 'numericVector';
            elseif isnumeric(value) && isempty(value)
                node.valueType = 'numericEmpty';
            elseif iscellstr(value)
                node.valueType = 'cellstrList';
            elseif ischar(value) || (isstring(value) && isscalar(value))
                node.valueType = 'char';
            else
                node.valueType = 'unknown';
            end
        end

        function selected = filter(nodes, query, profile)
            % Presentation-only selection; values and ancestor paths stay exact.
            selected = nodes([]);
            query = lower(strtrim(char(query)));
            for node = nodes
                if strcmp(node.valueType, 'struct') && ~isempty(node.children)
                    node.children = flimgui.model.ConfigFormModel.filter(node.children, query, profile);
                    keep = ~isempty(node.children);
                else
                    essential = ~isempty(node.hint) && isfield(node.hint, 'profile') && strcmp(node.hint.profile, 'essential');
                    haystack = [node.path ' ' node.label];
                    for field = {'unit', 'description', 'keywords'}
                        if ~isempty(node.hint) && isfield(node.hint, field{1})
                            haystack = [haystack ' ' char(string(node.hint.(field{1})))]; %#ok<AGROW>
                        end
                    end
                    keep = (~strcmp(profile, 'essential') || essential) && ...
                        (isempty(query) || all(contains(lower(haystack), strsplit(query))));
                end
                if keep, selected(end+1) = node; end %#ok<AGROW>
            end
        end

        function s = setValueAtPath(s, path, value)
            %SETVALUEATPATH Assign VALUE into (possibly nested) S at dotted PATH.
            arguments
                s struct
                path (1,:) char
                value
            end
            parts = strsplit(path, '.');
            if isscalar(parts)
                s.(parts{1}) = value;
                return;
            end
            if isfield(s, parts{1}) && isstruct(s.(parts{1}))
                sub = s.(parts{1});
            else
                sub = struct();
            end
            s.(parts{1}) = flimgui.model.ConfigFormModel.setValueAtPath(sub, strjoin(parts(2:end), '.'), value);
        end
    end
end
