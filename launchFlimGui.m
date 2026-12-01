function app = launchFlimGui()
%LAUNCHFLIMGUI Launch the FLIM Analysis Workbench GUI.
%
%   APP = LAUNCHFLIMGUI() locates the FLIM_Pipeline installation, builds
%   the pipeline gateway and shared run session, and opens the workbench
%   window. Returns the flimgui.App instance.
%
%   This file only wires things together - see README.md for the
%   architecture. At runtime the external FLIM_Pipeline is called only
%   through flimgui.controller.PipelineGateway and is never copied into
%   the GUI or left on the MATLAB path.
%
%   USAGE
%       app = launchFlimGui();
%
%   See also FLIMGUI.APP, FLIMGUI.CONTROLLER.PIPELINEGATEWAY,
%   FLIMGUI.CONTROLLER.PIPELINELOCATOR.

guiRoot = fileparts(mfilename('fullpath'));
if isempty(which('flimgui.App'))
    addpath(guiRoot);
end

pipelineRoot = flimgui.controller.PipelineLocator.locate(guiRoot);
if isempty(pipelineRoot)
    fprintf(['FLIM_Pipeline was not found automatically. Please select its ' ...
        'folder (the one containing run_flim_analysis.m).\n']);
    pipelineRoot = flimgui.controller.PipelineLocator.browseForPipelineRoot();
end
if isempty(pipelineRoot)
    error('launchFlimGui:PipelineNotFound', ...
        ['Could not locate FLIM_Pipeline (expected a sibling folder of FLIM_GUI ' ...
         'containing run_flim_analysis.m and functions/io/getDefaultConfig.m). ' ...
         'Launch cancelled.']);
end
gateway = flimgui.controller.PipelineGateway(pipelineRoot);
session = flimgui.model.RunSession();

missing = gateway.missingFunctions();
if ~isempty(missing)
    warning('launchFlimGui:MissingPipelineFunctions', ...
        ['The following FLIM_Pipeline functions were not resolved beneath the selected backend root ' ...
         'and any GUI feature that needs them will report an error when used:\n  %s'], ...
        strjoin(missing, ', '));
end

app = flimgui.App(gateway, session);
end
