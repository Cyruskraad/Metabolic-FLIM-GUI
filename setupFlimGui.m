function report = setupFlimGui(pipelineRoot)
%SETUPFLIMGUI Configure this GUI against a compatible external backend.
%   REPORT = SETUPFLIMGUI(PIPELINEROOT) validates the versioned public
%   FLIM_Pipeline API and remembers that external location. The backend is
%   not copied, bundled, or left on the MATLAB path.
%
%   REPORT = SETUPFLIMGUI() uses a compatible backend found by the same
%   locator as launchFlimGui. If none is found, pass its folder explicitly.

guiRoot = fileparts(mfilename('fullpath'));
if isempty(which('flimgui.App'))
    addpath(guiRoot);
end
if nargin < 1 || isempty(pipelineRoot)
    pipelineRoot = flimgui.controller.PipelineLocator.locate(guiRoot);
end
if isempty(pipelineRoot)
    error('setupFlimGui:PipelineNotFound', ...
        ['No compatible FLIM_Pipeline was found. Call setupFlimGui(''/absolute/path/' ...
         'to/FLIM_Pipeline'').']);
end
pipelineRoot = char(pipelineRoot);
if ~flimgui.controller.PipelineLocator.isValidPipelineRoot(pipelineRoot)
    error('setupFlimGui:IncompatiblePipeline', ...
        'The selected folder does not expose the required backend API major 1: %s', ...
        pipelineRoot);
end

gateway = flimgui.controller.PipelineGateway(pipelineRoot);
capabilities = gateway.getCapabilities();
setpref('FLIM_GUI', 'pipelineRoot', char(java.io.File(pipelineRoot).getCanonicalPath()));
guiInfo = flimgui.getVersion();
requiredDependencies = capabilities.dependencies.toolboxes( ...
    strcmp({capabilities.dependencies.toolboxes.role}, 'required'));
report = struct( ...
    'guiVersion', guiInfo.version, ...
    'guiRoot', guiRoot, ...
    'pipelineRoot', char(gateway.PipelineRoot), ...
    'backendApiVersion', capabilities.apiVersion, ...
    'backendApiMajor', capabilities.apiMajor, ...
    'manifestSchemaVersion', capabilities.manifestSchemaVersion, ...
    'requiredDependenciesAvailable', all([requiredDependencies.available]));

fprintf('FLIM Analysis Workbench %s configured.\n', report.guiVersion);
fprintf('Backend API %s: %s\n', report.backendApiVersion, report.pipelineRoot);
end
