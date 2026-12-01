function report = runReleaseEquivalenceValidation(validationRoot)
%RUNRELEASEEQUIVALENCEVALIDATION Fresh real low/high CLI-vs-GUI evidence.
%   This release-audit helper is intentionally not part of the routine unit
%   suite. It executes four complete runs and writes isolated outputs.

arguments
    validationRoot (1,:) char
end
guiRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
dataRepoRoot = fileparts(guiRoot);
pipelineRoot = flimgui.controller.PipelineLocator.locate(guiRoot);
assert(~isempty(pipelineRoot), 'runReleaseEquivalenceValidation:PipelineMissing');
if ~isfolder(validationRoot)
    mkdir(validationRoot);
end
gateway = flimgui.controller.PipelineGateway(pipelineRoot);

lowSource = fullfile(dataRepoRoot, 'Large_FOV_FLIM', 'RawData_Large_FOV');
lowLabels = {'Ctrl-PD1-50%-00h_1', 'Ctrl-PD1-50%-00h_2', ...
    'PBM-PD3-50%-00h_1', 'PBM-PD3-50%-00h_2', 'PBM-PD3-50%-00h_3'};
lowScratch = makeLabeledDatasetSubset(lowSource, lowLabels);
lowCleanup = onCleanup(@() rmdir(lowScratch, 's'));
lowConfig = gateway.getDefaultConfig();
lowConfig.lowRes.segmentationMethod = 'classical';
lowConfig.stats.randomSeed = 42;
lowConfig.qc.enabled = true;
lowConfig.phasor.enabled = true;
lowConfig.phasor.laserRepRateMHz = 80; % explicit test value; not inferred from data
lowConfig.clustering.enabled = true;
lowConfig.classification.enabled = true;
report.lowres = runAndCompare('lowres', lowScratch, lowConfig, ...
    fullfile(validationRoot, 'lowres'), pipelineRoot, gateway);

highSource = fullfile(dataRepoRoot, 'HighRes_FLIM', 'Sample Datasets', ...
    'HUVEC-P6-50P-18h', 'RawData High Res');
highLabels = {'HUVEC_Control1', 'HUVEC_Control2', 'HUVEC_PBM1', 'HUVEC_PBM2'};
highScratch = makeLabeledDatasetSubset(highSource, highLabels);
highCleanup = onCleanup(@() rmdir(highScratch, 's'));
modelDir = fullfile(fileparts(dataRepoRoot), 'Original_FLIM_Codes', ...
    'Matlab Segmentation model and functions');
assert(isfolder(modelDir), 'runReleaseEquivalenceValidation:ModelMissing');
highConfig = gateway.getDefaultConfig();
highConfig.highRes.segmentationMethod = 'ai';
highConfig.segmentationDependencyDir = modelDir;
highConfig.stats.randomSeed = 42;
highConfig.qc.enabled = true;
highConfig.phasor.enabled = true;
highConfig.phasor.laserRepRateMHz = 80; % explicit test value; not inferred from data
highConfig.clustering.enabled = true;
highConfig.classification.enabled = true;
report.highres = runAndCompare('highres', highScratch, highConfig, ...
    fullfile(validationRoot, 'highres'), pipelineRoot, gateway);

report.generatedAt = char(datetime('now'));
report.matlabVersion = version;
report.matlabRelease = version('-release');
report.pipelineRoot = pipelineRoot;
report.guiRoot = guiRoot;
save(fullfile(validationRoot, 'release-equivalence-report.mat'), 'report');
writeJson(fullfile(validationRoot, 'release-equivalence-report.json'), report);
end

function result = runAndCompare(mode, datasetRoot, baseConfig, outputParent, pipelineRoot, gateway)
if ~isfolder(outputParent)
    mkdir(outputParent);
end
directConfig = baseConfig;
directConfig.outputRoot = fullfile(outputParent, 'cli');
guiConfig = baseConfig;
guiConfig.outputRoot = fullfile(outputParent, 'gui');

directTimer = tic;
runReferencePipelineScript(pipelineRoot, datasetRoot, directConfig);
directSeconds = toc(directTimer);
[directLoaded, directManifest] = gateway.loadFlimRun(directConfig.outputRoot);

session = flimgui.model.RunSession();
service = flimgui.controller.BatchRunService(gateway, session);
guiTimer = tic;
guiLoaded = service.run(datasetRoot, guiConfig, []);
guiSeconds = toc(guiTimer);
guiManifest = guiLoaded.manifest;

assert(strcmp(directLoaded.mode, mode) && strcmp(guiLoaded.mode, mode));
assert(directManifest.schemaVersion == 3 && guiManifest.schemaVersion == 3);
assert(strcmp(directManifest.status, 'completed') && strcmp(guiManifest.status, 'completed'));
assert(strcmp(directManifest.sourceProvenance.sourceTreeSHA256, ...
    guiManifest.sourceProvenance.sourceTreeSHA256));
assert(strcmp(directManifest.sourceProvenance.sourceTreeSHA256, ...
    computeFingerprintThroughGateway(gateway)));

fields = {'mainTable', 'cellNetworkTable', 'imageToCellMap', ...
    'groupAssignments', 'groupedTable', 'meanGroupedTable', 'statsResults', ...
    'qcSummary', 'phasorCoordinates', 'clusterAssignments', ...
    'metricModules', 'classificationReport'};
comparedFields = {};
for idx = 1:numel(fields)
    name = fields{idx};
    directHas = isfield(directLoaded, name);
    guiHas = isfield(guiLoaded, name);
    assert(directHas == guiHas, 'Artifact field availability differs: %s', name);
    if directHas
        assert(isequaln(directLoaded.(name), guiLoaded.(name)), ...
            'Canonical artifact differs: %s', name);
        comparedFields{end + 1} = name; %#ok<AGROW>
    end
end

directArtifacts = normalizeArtifacts(directManifest.artifacts);
guiArtifacts = normalizeArtifacts(guiManifest.artifacts);
assert(isequal(directArtifacts, guiArtifacts), 'Artifact index differs.');
directFiles = topLevelFiles(directConfig.outputRoot);
guiFiles = topLevelFiles(guiConfig.outputRoot);
assert(isequal(directFiles, guiFiles), 'Produced top-level filenames differ.');
[minFigureSsim, figureCount] = compareTiffFigures( ...
    directConfig.outputRoot, guiConfig.outputRoot);
assert(figureCount > 0 && minFigureSsim >= 0.999, ...
    'Semantic figure comparison failed (minimum SSIM %.6f).', minFigureSsim);

result = struct( ...
    'mode', mode, ...
    'datasetSampleCount', numel(guiLoaded.manifest.groupAssignments), ...
    'pixelSize_um', guiManifest.pixelSize_um, ...
    'cliOutputRoot', directConfig.outputRoot, ...
    'guiOutputRoot', guiConfig.outputRoot, ...
    'cliDurationSeconds', directSeconds, ...
    'guiDurationSeconds', guiSeconds, ...
    'comparedCanonicalFields', {comparedFields}, ...
    'artifactCount', numel(guiManifest.artifacts), ...
    'topLevelFileCount', numel(guiFiles), ...
    'figureCount', figureCount, ...
    'minimumFigureSSIM', minFigureSsim, ...
    'sourceTreeSHA256', guiManifest.sourceProvenance.sourceTreeSHA256);
end

function digest = computeFingerprintThroughGateway(gateway)
incomingPath = path;
cleanup = onCleanup(@() path(incomingPath));
root = char(gateway.PipelineRoot);
addpath(root, '-begin');
addpath(genpath(fullfile(root, 'functions')), '-begin');
fingerprint = computeBackendSourceFingerprint(root);
digest = fingerprint.sha256;
end

function normalized = normalizeArtifacts(artifacts)
normalized = table(string({artifacts.id})', string({artifacts.file})', ...
    string({artifacts.variable})', [artifacts.required]', ...
    string({artifacts.state})', string({artifacts.reason})', ...
    'VariableNames', {'ID', 'File', 'Variable', 'Required', 'State', 'Reason'});
normalized = sortrows(normalized, {'ID', 'File'});
end

function names = topLevelFiles(folder)
entries = dir(folder);
names = sort(string({entries(~[entries.isdir]).name}))';
end

function [minimumScore, count] = compareTiffFigures(directRoot, guiRoot)
directEntries = [dir(fullfile(directRoot, '**', '*.tif')); ...
    dir(fullfile(directRoot, '**', '*.tiff'))];
guiEntries = [dir(fullfile(guiRoot, '**', '*.tif')); ...
    dir(fullfile(guiRoot, '**', '*.tiff'))];
tiffs = sort(string(arrayfun(@(entry) relativeFile(entry, directRoot), ...
    directEntries, 'UniformOutput', false)))';
guiTiffs = sort(string(arrayfun(@(entry) relativeFile(entry, guiRoot), ...
    guiEntries, 'UniformOutput', false)))';
assert(isequal(tiffs, guiTiffs), 'Saved figure/overlay filenames differ.');
scores = zeros(numel(tiffs), 1);
for idx = 1:numel(tiffs)
    directImage = imread(fullfile(directRoot, tiffs(idx)));
    guiImage = imread(fullfile(guiRoot, tiffs(idx)));
    assert(isequal(size(directImage), size(guiImage)), ...
        'Figure dimensions differ: %s', tiffs(idx));
    if ndims(directImage) == 3
        directImage = rgb2gray(directImage);
        guiImage = rgb2gray(guiImage);
    end
    scores(idx) = ssim(guiImage, directImage);
end
count = numel(scores);
if isempty(scores)
    minimumScore = NaN;
else
    minimumScore = min(scores);
end
end

function relativePath = relativeFile(entry, root)
fullPath = fullfile(entry.folder, entry.name);
relativePath = fullPath(numel(root) + 2:end);
end

function writeJson(filePath, value)
fileId = fopen(filePath, 'w');
assert(fileId ~= -1, 'Cannot write %s.', filePath);
cleanup = onCleanup(@() fclose(fileId));
fwrite(fileId, jsonencode(value, 'PrettyPrint', true), 'char');
end
