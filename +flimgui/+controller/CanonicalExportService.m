classdef CanonicalExportService < handle
    %CANONICALEXPORTSERVICE Copy exact CLI artifacts with provenance.
    %   This service deliberately does not serialize MATLAB data. It
    %   resolves a completed entry from the CLI manifest, copies that file
    %   byte-for-byte, and places the exact RunManifest.json beside it.

    properties (Constant, Access = private)
        SingleCellTableFile = 'SingleCellTable.csv'
        SingleCellDictionaryFile = 'SingleCellTable_dictionary.csv'
    end

    properties (Access = private)
        Session
    end

    methods
        function obj = CanonicalExportService(session)
            arguments
                session (1,1) flimgui.model.RunSession
            end
            obj.Session = session;
        end

        function artifact = artifactInfo(obj, artifactId)
            artifactId = char(string(artifactId));
            manifest = obj.Session.Manifest;
            manifestCompleted = isstruct(manifest) && isfield(manifest, 'status') && ...
                strcmp(char(string(manifest.status)), 'completed');
            if obj.Session.ResultsStale || obj.Session.RunStatus ~= "completed" || ...
                    ~manifestCompleted
                error('flimgui:canonicalRunUnavailable', ...
                    ['Canonical export is available only for the currently displayed ' ...
                     'completed, non-stale CLI run.']);
            end
            if ~isstruct(manifest) || ~isfield(manifest, 'artifacts') || ...
                    isempty(manifest.artifacts)
                obj.unavailable(artifactId);
            end
            artifacts = manifest.artifacts;
            ids = arrayfun(@(entry) string(obj.fieldOr(entry, 'id', '')), artifacts);
            index = find(ids == string(artifactId), 1, 'first');
            if isempty(index) || ~strcmp(char(obj.fieldOr(artifacts(index), 'state', '')), 'completed')
                obj.unavailable(artifactId);
            end
            artifact = artifacts(index);
            if isempty(obj.fieldOr(artifact, 'file', ''))
                obj.unavailable(artifactId);
            end
        end

        function receipt = copyArtifact(obj, artifactId, destinationPath)
            canonicalSource = obj.resolveSource(artifactId);
            [destinationPath, destinationFolder, destinationStem] = ...
                obj.resolveDestination(destinationPath);
            manifestDestination = fullfile(destinationFolder, ...
                [destinationStem, '_RunManifest.json']);
            if isfile(destinationPath) || isfile(manifestDestination)
                error('flimgui:canonicalExportExists', ...
                    'The destination artifact or manifest sidecar already exists. Choose a new name.');
            end

            manifestSource = obj.manifestSource();
            obj.copyOrFail(canonicalSource, destinationPath, {}, ...
                'Could not copy the canonical artifact: %s');
            obj.copyOrFail(manifestSource, manifestDestination, {destinationPath}, ...
                'Could not copy the manifest sidecar: %s');

            receipt = struct( ...
                'artifactId', char(string(artifactId)), ...
                'sourcePath', canonicalSource, ...
                'artifactPath', destinationPath, ...
                'manifestPath', manifestDestination);
        end

        function value = hasSingleCellTable(obj)
            %HASSINGLECELLTABLE True when the displayed completed run lists
            % SingleCellTable.csv and its dictionary as completed artifacts.
            value = false;
            try
                obj.artifactIdForFile(obj.SingleCellTableFile);
                obj.artifactIdForFile(obj.SingleCellDictionaryFile);
                value = true;
            catch
            end
        end

        function receipt = copySingleCellTable(obj, destinationPath)
            %COPYSINGLECELLTABLE Copy the single-cell table with its
            % dictionary and manifest. The table goes to DESTINATIONPATH,
            % the dictionary to <stem>_dictionary.csv and RunManifest.json
            % to <stem>_RunManifest.json beside it, each byte for byte.
            % Nothing is written unless all three destinations are free.
            tableId = obj.artifactIdForFile(obj.SingleCellTableFile);
            dictionaryId = obj.artifactIdForFile(obj.SingleCellDictionaryFile);
            tableSource = obj.resolveSource(tableId);
            dictionarySource = obj.resolveSource(dictionaryId);
            [destinationPath, destinationFolder, destinationStem] = ...
                obj.resolveDestination(destinationPath);
            dictionaryDestination = fullfile(destinationFolder, ...
                [destinationStem, '_dictionary.csv']);
            manifestDestination = fullfile(destinationFolder, ...
                [destinationStem, '_RunManifest.json']);
            if isfile(destinationPath) || isfile(dictionaryDestination) || ...
                    isfile(manifestDestination)
                error('flimgui:canonicalExportExists', ...
                    ['The destination table, dictionary or manifest sidecar already ' ...
                     'exists. Choose a new name.']);
            end

            manifestSource = obj.manifestSource();
            obj.copyOrFail(tableSource, destinationPath, {}, ...
                'Could not copy the single-cell table: %s');
            obj.copyOrFail(dictionarySource, dictionaryDestination, {destinationPath}, ...
                'Could not copy the data dictionary: %s');
            obj.copyOrFail(manifestSource, manifestDestination, ...
                {destinationPath, dictionaryDestination}, ...
                'Could not copy the manifest sidecar: %s');

            receipt = struct( ...
                'artifactId', tableId, ...
                'sourcePath', tableSource, ...
                'artifactPath', destinationPath, ...
                'dictionaryPath', dictionaryDestination, ...
                'manifestPath', manifestDestination);
        end
    end

    methods (Access = private)
        function canonicalSource = resolveSource(obj, artifactId)
            artifact = obj.artifactInfo(artifactId);
            sourceRoot = char(obj.Session.OutputRoot);
            if isempty(sourceRoot) || ~isfolder(sourceRoot)
                error('flimgui:canonicalRunUnavailable', ...
                    'The canonical run output folder is unavailable.');
            end
            relativePath = char(artifact.file);
            sourcePath = fullfile(sourceRoot, relativePath);
            canonicalRoot = obj.canonicalPath(sourceRoot);
            canonicalSource = obj.canonicalPath(sourcePath);
            if ~startsWith(canonicalSource, [canonicalRoot, filesep]) || ~isfile(canonicalSource)
                error('flimgui:unsafeCanonicalArtifactPath', ...
                    'The manifest artifact path is missing or escapes the run folder: %s', relativePath);
            end
        end

        function manifestPath = manifestSource(obj)
            manifestPath = fullfile(char(obj.Session.OutputRoot), 'RunManifest.json');
            if ~isfile(manifestPath)
                error('flimgui:canonicalRunUnavailable', ...
                    'RunManifest.json is missing from the canonical run folder.');
            end
        end

        function artifactId = artifactIdForFile(obj, fileName)
            % The backend indexes SingleCellTable.csv and its dictionary as
            % ordinary produced files; look them up by file name rather than
            % by a derived identifier.
            manifest = obj.Session.Manifest;
            artifactId = '';
            if isstruct(manifest) && isfield(manifest, 'artifacts') && ~isempty(manifest.artifacts)
                files = arrayfun(@(entry) string(obj.fieldOr(entry, 'file', '')), manifest.artifacts);
                index = find(files == string(fileName), 1, 'first');
                if ~isempty(index)
                    artifactId = char(string(obj.fieldOr(manifest.artifacts(index), 'id', '')));
                end
            end
            if isempty(artifactId)
                artifactId = fileName;
            end
            obj.artifactInfo(artifactId);
        end
    end

    methods (Static, Access = private)
        function [destinationPath, destinationFolder, destinationStem] = resolveDestination(destinationPath)
            destinationPath = char(string(destinationPath));
            destinationFolder = fileparts(destinationPath);
            if isempty(destinationFolder)
                destinationFolder = pwd;
                destinationPath = fullfile(destinationFolder, destinationPath);
            end
            if ~isfolder(destinationFolder)
                error('flimgui:canonicalExportFolderMissing', ...
                    'The selected destination folder does not exist: %s', destinationFolder);
            end
            [~, destinationStem] = fileparts(destinationPath);
        end

        function copyOrFail(sourcePath, destinationPath, rollbackPaths, messageFormat)
            [copied, message] = copyfile(sourcePath, destinationPath);
            if ~copied
                for idx = 1:numel(rollbackPaths)
                    if isfile(rollbackPaths{idx})
                        delete(rollbackPaths{idx});
                    end
                end
                error('flimgui:canonicalExportFailed', messageFormat, message);
            end
        end

        function pathValue = canonicalPath(pathValue)
            pathValue = char(java.io.File(char(pathValue)).getCanonicalPath());
        end

        function value = fieldOr(source, fieldName, fallback)
            if isstruct(source) && isfield(source, fieldName)
                value = source.(fieldName);
            else
                value = fallback;
            end
        end

        function unavailable(artifactId)
            error('flimgui:canonicalArtifactUnavailable', ...
                'Canonical artifact "%s" is absent or was not completed by the CLI.', artifactId);
        end
    end
end
