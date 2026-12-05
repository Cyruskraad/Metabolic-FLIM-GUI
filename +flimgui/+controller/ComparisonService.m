classdef ComparisonService < flimgui.controller.PipelineService
    %COMPARISONSERVICE Resolves group/pair names to sample labels and
    %   loads saved overlay images for the Compare tab.
    %
    %   Group names and control/treatment pairs are derived exactly the
    %   way BatchRunService/StatsService/PublicationFigureTab already do
    %   (groupSamplesByCondition for group membership, statsResults.meta.
    %   pairsFound for which groups are paired) so "which samples are in
    %   group X" never drifts from what a real Batch Run/Statistics pass
    %   actually computed - no separate, independently-drifting grouping
    %   logic here.
    %
    %   Image suffixes (the "<label>_<suffix>" part of each saved TIFF,
    %   e.g. 'ORR.tiff', 'Masks.tiff') are derived from completed overlay
    %   entries in the loaded manifest. The service never enumerates the
    %   output folder or reconstructs a sample path.

    methods
        function obj = ComparisonService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function pairs = availablePairs(~, statsResults)
            %AVAILABLEPAIRS Condition-pair label strings from
            %   statsResults.meta.pairsFound - same lookup StatsService/
            %   PublicationFigureTab already use.
            pairs = {};
            if isfield(statsResults, 'meta') && isfield(statsResults.meta, 'pairsFound')
                pairsFound = statsResults.meta.pairsFound;
                if isstruct(pairsFound) && isfield(pairsFound, 'conditionLabel')
                    pairs = {pairsFound.conditionLabel};
                end
            end
        end

        function pairMeta = pairDetail(~, statsResults, conditionLabel)
            %PAIRDETAIL The raw pairsFound entry for CONDITIONLABEL (has
            %   .controlName/.treatmentName), or [] if absent.
            pairMeta = [];
            if ~isfield(statsResults, 'meta') || ~isfield(statsResults.meta, 'pairsFound')
                return;
            end
            pairsFound = statsResults.meta.pairsFound;
            idx = find(strcmp({pairsFound.conditionLabel}, conditionLabel), 1);
            if ~isempty(idx)
                pairMeta = pairsFound(idx);
            end
        end

        function [sampleLabels, conditionLabels] = resolvePairSampleLabels(obj, pairMeta)
            %RESOLVEPAIRSAMPLELABELS Every sample label for PAIRMETA's
            %   control and treatment groups (via samplesForGroup),
            %   parallel-tagged 'Control'/'Treatment' in CONDITIONLABELS -
            %   the single shared implementation for any tab that needs a
            %   pooled control-vs-treatment sample list (Clustering,
            %   Statistics' robust-comparison feature), so "which samples
            %   are in group X" never drifts between callers.
            ctrlSamples = obj.samplesForGroup(pairMeta.controlName);
            trtSamples = obj.samplesForGroup(pairMeta.treatmentName);
            sampleLabels = [ctrlSamples, trtSamples];
            conditionLabels = [repmat({'Control'}, 1, numel(ctrlSamples)), ...
                repmat({'Treatment'}, 1, numel(trtSamples))];
        end

        function labels = samplesForGroup(obj, groupName)
            %SAMPLESFORGROUP Every dataset sample label whose derived
            %   group name (via groupSamplesByCondition - the exact
            %   function Batch Run itself calls) matches GROUPNAME.
            labels = {};
            assignments = obj.Session.GroupAssignments;
            if isempty(assignments) || height(assignments) == 0 || ...
                    ~all(ismember({'SampleLabel', 'GroupID'}, assignments.Properties.VariableNames))
                return;
            end
            matches = strcmp(cellstr(string(assignments.GroupID)), groupName);
            labels = cellstr(string(assignments.SampleLabel(matches)))';
        end

        function labels = allSampleLabels(obj)
            %ALLSAMPLELABELS Every sample label in the current dataset,
            %   for free/custom multi-sample selection.
            labels = {};
            dataset = obj.Session.Dataset;
            if ~isempty(dataset) && ~isempty(dataset.labels)
                labels = dataset.labels;
            elseif height(obj.Session.GroupAssignments) > 0 && ...
                    ismember('SampleLabel', obj.Session.GroupAssignments.Properties.VariableNames)
                labels = cellstr(string(obj.Session.GroupAssignments.SampleLabel))';
            end
        end

        function suffixes = availableImageSuffixes(obj, label)
            %AVAILABLEIMAGESUFFIXES The "<suffix>" part (e.g. 'ORR.tiff')
            %   of every completed manifest-declared overlay for LABEL.
            %   Ordered by the sample's display record (lifetime figure first).
            suffixes = {};
            artifacts = obj.Session.orderedOverlayArtifacts(string(label));
            for idx = 1:numel(artifacts)
                suffix = obj.overlaySuffix(artifacts(idx), label);
                if ~isempty(suffix)
                    suffixes{end + 1} = suffix; %#ok<AGROW>
                end
            end
            suffixes = unique(suffixes, 'stable');
        end

        function img = loadImage(obj, label, suffix)
            %LOADIMAGE Loads a completed manifest-declared overlay for
            %   LABEL and SUFFIX, or [] if it is unavailable/unreadable.
            img = [];
            artifacts = obj.Session.orderedOverlayArtifacts(string(label));
            for idx = 1:numel(artifacts)
                artifact = artifacts(idx);
                if ~strcmp(obj.overlaySuffix(artifact, label), suffix)
                    continue;
                end
                fullPath = obj.Session.artifactPath(artifact);
                if isempty(fullPath) || ~isfile(fullPath)
                    continue;
                end
                try
                    img = imread(fullPath);
                catch ME
                    warning('ComparisonService:ImageLoadFailed', ...
                        'Could not load %s: %s', fullPath, ME.message);
                end
                return;
            end
        end
    end

    methods (Static, Access = private)
        function suffix = overlaySuffix(artifact, label)
            suffix = '';
            if ~isfield(artifact, 'file') || isempty(artifact.file)
                return;
            end
            [~, name, extension] = fileparts(char(artifact.file));
            suffix = [name, extension];
            prefix = [matlab.lang.makeValidName(char(label)), '_'];
            if startsWith(suffix, prefix)
                suffix = extractAfter(suffix, prefix);
            end
        end
    end
end
