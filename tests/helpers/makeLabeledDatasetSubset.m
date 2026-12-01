function scratchRoot = makeLabeledDatasetSubset(sourceRoot, labels)
%MAKELABELEDDATASETSUBSET Copy specific named sample-label folders into a
%   scratch root. Unlike makeTinyDatasetSubset (which just takes the
%   first N labels alphabetically), this lets a test pick specific
%   labels - e.g. both a control and a treatment condition - so
%   grouping/statistics have something real to compare.
arguments
    sourceRoot (1, :) char
    labels (1, :) cell
end

nadhSrc = fullfile(sourceRoot, 'NADH');
fadSrc = fullfile(sourceRoot, 'FAD');
if ~isfolder(nadhSrc) || ~isfolder(fadSrc)
    error('makeLabeledDatasetSubset:MissingChannelFolders', ...
        'Expected NADH/ and FAD/ subfolders under %s.', sourceRoot);
end

scratchRoot = tempname();
mkdir(fullfile(scratchRoot, 'NADH'));
mkdir(fullfile(scratchRoot, 'FAD'));
for i = 1:numel(labels)
    nadhLabelSrc = fullfile(nadhSrc, labels{i});
    fadLabelSrc = fullfile(fadSrc, labels{i});
    if ~isfolder(nadhLabelSrc) || ~isfolder(fadLabelSrc)
        error('makeLabeledDatasetSubset:LabelNotFound', ...
            'Label "%s" not found under %s.', labels{i}, sourceRoot);
    end
    copyfile(nadhLabelSrc, fullfile(scratchRoot, 'NADH', labels{i}));
    copyfile(fadLabelSrc, fullfile(scratchRoot, 'FAD', labels{i}));
end
end
