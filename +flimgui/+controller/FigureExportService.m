classdef FigureExportService < flimgui.controller.PipelineService
    %FIGUREEXPORTSERVICE generatePublicationFigure + export.
    %
    %   The figure this returns is shown as its own MATLAB window rather
    %   than reparented into a uiaxes - generatePublicationFigure already
    %   produces a fully-annotated, ready-to-view figure (boxplot +
    %   jittered points + significance brackets), and reparenting via
    %   copyobj risks silently breaking that layout logic. Mirrors the
    %   same reparenting-avoidance decision made for ImagePreviewPanel.

    properties (Constant, Access = private)
        FigureProvenanceKey = 'flimguiPublicationFigureProvenance'
    end

    methods
        function obj = FigureExportService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function [controlData, treatmentData] = extractGroupData(~, groupedTable, controlName, treatmentName, varName)
            controlData = groupedTable{controlName, varName}{1};
            treatmentData = groupedTable{treatmentName, varName}{1};
        end

        function figHandle = generateFigure(obj, controlData, treatmentData, stats, varName, varargin)
            provenance = obj.currentProvenance();
            figHandle = obj.Gateway.generatePublicationFigure(controlData, treatmentData, stats, varName, varargin{:});
            setappdata(figHandle, obj.FigureProvenanceKey, provenance);
        end

        function tf = isFigureFromCurrentRun(obj, figHandle)
            %ISFIGUREFROMCURRENTRUN True only for a figure generated from
            % the completed, non-stale run currently bound to the session.
            tf = false;
            if isempty(figHandle) || ~isgraphics(figHandle)
                return;
            end
            sourceProvenance = obj.figureProvenance(figHandle);
            if isempty(fieldnames(sourceProvenance))
                return;
            end
            tf = obj.provenanceMatches(sourceProvenance, obj.currentProvenance());
        end

        function receipt = exportFigure(obj, figHandle, filePath, varargin)
            filePath = char(string(filePath));
            [destinationFolder, destinationStem] = fileparts(filePath);
            if isempty(destinationFolder)
                destinationFolder = pwd;
                filePath = fullfile(destinationFolder, filePath);
            end
            currentProvenance = obj.currentProvenance();
            if ~isfolder(destinationFolder) || ~currentProvenance.available
                error('flimgui:publicationExportUnavailable', ...
                    'Publication export requires a completed canonical run and an available destination folder.');
            end
            sourceProvenance = obj.figureProvenance(figHandle);
            if ~isempty(fieldnames(sourceProvenance)) && ...
                    ~obj.provenanceMatches(sourceProvenance, currentProvenance)
                error('flimgui:publicationFigureProvenanceMismatch', ...
                    ['This publication figure belongs to a different or stale canonical run. ' ...
                     'Generate it again from the currently loaded run before exporting.']);
            end
            manifestPath = currentProvenance.manifestPath;
            sidecarPath = fullfile(destinationFolder, ...
                [destinationStem, '_RunManifest.json']);
            if isfile(filePath) || isfile(sidecarPath)
                error('flimgui:publicationExportExists', ...
                    'Choose a new export name; the figure or provenance sidecar already exists.');
            end

            exportgraphics(figHandle, filePath, varargin{:});
            [copied, message] = copyfile(manifestPath, sidecarPath);
            if ~copied
                delete(filePath);
                error('flimgui:publicationExportFailed', ...
                    'The figure was not retained because its provenance sidecar could not be created: %s', ...
                    message);
            end
            receipt = struct('artifactPath', filePath, 'manifestPath', sidecarPath);
        end
    end

    methods (Access = private)
        function provenance = currentProvenance(obj)
            provenance = struct('available', false, 'manifestPath', '', 'manifestText', '');
            manifest = obj.Session.Manifest;
            hasCompletedManifest = isstruct(manifest) && isscalar(manifest) && ...
                isfield(manifest, 'status') && ...
                strcmp(char(string(manifest.status)), 'completed');
            if obj.Session.ResultsStale || obj.Session.RunStatus ~= "completed" || ...
                    ~hasCompletedManifest || strlength(obj.Session.OutputRoot) == 0
                return;
            end
            manifestPath = fullfile(char(obj.Session.OutputRoot), 'RunManifest.json');
            if ~isfile(manifestPath)
                return;
            end
            try
                manifestText = fileread(manifestPath);
                canonicalManifestPath = char(java.io.File(manifestPath).getCanonicalPath());
            catch
                return;
            end
            provenance = struct('available', true, ...
                'manifestPath', canonicalManifestPath, ...
                'manifestText', manifestText);
        end

        function provenance = figureProvenance(obj, figHandle)
            provenance = struct();
            if isgraphics(figHandle) && isappdata(figHandle, obj.FigureProvenanceKey)
                provenance = getappdata(figHandle, obj.FigureProvenanceKey);
            end
        end
    end

    methods (Static, Access = private)
        function tf = provenanceMatches(sourceProvenance, currentProvenance)
            tf = false;
            required = {'available', 'manifestPath', 'manifestText'};
            if ~isstruct(sourceProvenance) || ~isscalar(sourceProvenance) || ...
                    ~isstruct(currentProvenance) || ~isscalar(currentProvenance) || ...
                    ~all(isfield(sourceProvenance, required)) || ...
                    ~all(isfield(currentProvenance, required))
                return;
            end
            try
                tf = logical(sourceProvenance.available) && ...
                    logical(currentProvenance.available) && ...
                    strcmp(char(sourceProvenance.manifestPath), char(currentProvenance.manifestPath)) && ...
                    strcmp(char(sourceProvenance.manifestText), char(currentProvenance.manifestText));
            catch
                tf = false;
            end
        end
    end
end
