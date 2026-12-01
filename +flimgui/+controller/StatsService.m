classdef StatsService < flimgui.controller.PipelineService
    %STATSSERVICE Read-only access to canonical CLI statistical artifacts.
    %
    %   Summary rows are read from the CLI's saved workbook and detail is
    %   read from StatisticalResults.mat. No inference or flattening is
    %   recomputed by the GUI.

    methods
        function obj = StatsService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function summaryTable = computeSummaryTable(obj, statsResults) %#ok<INUSD>
            summaryTable = table();
            artifacts = obj.Session.completedArtifacts();
            for idx = 1:numel(artifacts)
                artifact = artifacts(idx);
                if ~isfield(artifact, 'file') || ...
                        ~strcmp(char(artifact.file), 'Statistical_Results.xlsx')
                    continue;
                end
                xlsxPath = obj.Session.artifactPath(artifact);
                if ~isempty(xlsxPath) && isfile(xlsxPath)
                    summaryTable = readtable(xlsxPath, 'Sheet', 'Summary', ...
                        'FileType', 'spreadsheet');
                end
                return;
            end
        end

        function pairs = availablePairs(~, statsResults)
            %AVAILABLEPAIRS Condition-pair label strings from
            %   STATSRESULTS.meta.pairsFound (the struct array returned by
            %   findComparisonPairs.m - each element has .conditionLabel/
            %   .controlName/.treatmentName).
            pairs = {};
            if isfield(statsResults, 'meta') && isfield(statsResults.meta, 'pairsFound')
                pairsFound = statsResults.meta.pairsFound;
                if isstruct(pairsFound) && isfield(pairsFound, 'conditionLabel')
                    pairs = {pairsFound.conditionLabel};
                end
            end
        end

        function variables = availableVariables(~, statsResults)
            variables = {};
            if isempty(statsResults) || ~isstruct(statsResults)
                return;
            end
            variables = setdiff(fieldnames(statsResults), {'meta'}, 'stable')';
        end

        function detail = pairDetail(~, statsResults, variableName, conditionLabel)
            %PAIRDETAIL The raw per-(variable,pair) stats struct, or [] if absent.
            %   conditionLabel is the raw label (e.g. from availablePairs);
            %   this converts it the same way runStatisticalAnalysis.m does
            %   (matlab.lang.makeValidName) before looking it up.
            validVar = matlab.lang.makeValidName(variableName);
            validCond = matlab.lang.makeValidName(conditionLabel);
            detail = [];
            if isfield(statsResults, validVar) && isfield(statsResults.(validVar), validCond)
                detail = statsResults.(validVar).(validCond);
            end
        end
    end
end
