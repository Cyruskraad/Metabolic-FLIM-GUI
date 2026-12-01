classdef PipelineLocator
    %PIPELINELOCATOR Finds the FLIM_Pipeline folder without hardcoding a path.
    %
    %   FLIM_Pipeline is expected to sit as a sibling of FLIM_GUI (both
    %   directly under FLIM_Claude/), but that layout is itself being
    %   reorganized by a separate, active development session on the
    %   pipeline - so this locator SEARCHES for it (with a persisted
    %   user override) instead of assuming a fixed relative path.
    %
    %   A folder is valid only when its versioned public facade resolves
    %   from that exact root and advertises API major 1.

    methods (Static)
        function pipelineRoot = locate(guiRoot)
            %LOCATE Search known candidate locations for FLIM_Pipeline.
            %   Returns '' if none of the candidates are valid.
            guiRoot = char(guiRoot);

            candidates = {};
            if ispref('FLIM_GUI', 'pipelineRoot')
                candidates{end+1} = getpref('FLIM_GUI', 'pipelineRoot');
            end
            candidates{end+1} = fullfile(fileparts(guiRoot), 'FLIM_Pipeline');
            candidates{end+1} = fullfile(guiRoot, 'FLIM_Pipeline');
            projectRoot = fileparts(fileparts(guiRoot));
            candidates{end+1} = fullfile(projectRoot, ...
                'FLIM_Cluade_Optimized', 'FLIM_Pipeline');

            pipelineRoot = '';
            for i = 1:numel(candidates)
                if flimgui.controller.PipelineLocator.isValidPipelineRoot(candidates{i})
                    pipelineRoot = candidates{i};
                    return;
                end
            end
        end

        function tf = isValidPipelineRoot(folder)
            %ISVALIDPIPELINEROOT Delegate backend probing to the gateway.
            tf = flimgui.controller.PipelineGateway.isCompatibleRoot(folder);
        end

        function addPipelineToPath(pipelineRoot)
            %ADDPIPELINETOPATH Legacy test/developer helper. The application
            % itself uses PipelineGateway's scoped path guard.
            addpath(char(pipelineRoot), '-begin');
            addpath(genpath(fullfile(char(pipelineRoot), 'functions')));
        end

        function pipelineRoot = browseForPipelineRoot()
            %BROWSEFORPIPELINEROOT Ask the user to pick the folder interactively.
            %   Persists a valid choice via setpref so future launches skip
            %   the search. Returns '' if the user cancels or picks an
            %   invalid folder.
            selected = uigetdir(pwd, 'Select the FLIM_Pipeline folder (contains run_flim_analysis.m)');
            if isequal(selected, 0)
                pipelineRoot = '';
                return;
            end
            if flimgui.controller.PipelineLocator.isValidPipelineRoot(selected)
                pipelineRoot = selected;
                setpref('FLIM_GUI', 'pipelineRoot', pipelineRoot);
            else
                pipelineRoot = '';
            end
        end
    end
end
