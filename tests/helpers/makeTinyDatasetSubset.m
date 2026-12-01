function scratchRoot = makeTinyDatasetSubset(sourceRoot, nLabels)
%MAKETINYDATASETSUBSET Copy a few real sample-label folders into a scratch root.
%   SCRATCHROOT = MAKETINYDATASETSUBSET(SOURCEROOT, NLABELS) copies the
%   first NLABELS sample labels' NADH and FAD folders from SOURCEROOT
%   (which must contain NADH/ and FAD/ subfolders, as produced by
%   discoverDataset) into a new temporary folder, and returns its path.
%   Caller is responsible for cleanup (e.g. testCase.addTeardown(@()
%   rmdir(scratchRoot, 's'))).
arguments
    sourceRoot (1, :) char
    nLabels (1, 1) double = 2
end

nadhSrc = fullfile(sourceRoot, 'NADH');
fadSrc = fullfile(sourceRoot, 'FAD');
if ~isfolder(nadhSrc) || ~isfolder(fadSrc)
    error('makeTinyDatasetSubset:MissingChannelFolders', ...
        'Expected NADH/ and FAD/ subfolders under %s.', sourceRoot);
end

entries = dir(nadhSrc);
labelNames = {entries([entries.isdir] & ~ismember({entries.name}, {'.', '..'})).name};
labelNames = sort(labelNames);
if numel(labelNames) < nLabels
    error('makeTinyDatasetSubset:NotEnoughLabels', ...
        'Only %d label(s) found under %s; requested %d.', numel(labelNames), nadhSrc, nLabels);
end
chosen = labelNames(1:nLabels);

scratchRoot = tempname();
mkdir(fullfile(scratchRoot, 'NADH'));
mkdir(fullfile(scratchRoot, 'FAD'));
for i = 1:numel(chosen)
    copyfile(fullfile(nadhSrc, chosen{i}), fullfile(scratchRoot, 'NADH', chosen{i}));
    copyfile(fullfile(fadSrc, chosen{i}), fullfile(scratchRoot, 'FAD', chosen{i}));
end
end
