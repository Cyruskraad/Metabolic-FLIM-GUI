classdef CanonicalExportService < handle
    %CANONICALEXPORTSERVICE Copy exact CLI artifacts with provenance.
    %   This service deliberately does not serialize MATLAB data. It
    %   resolves a completed entry from the CLI manifest, copies that file
    %   byte-for-byte, and places the exact RunManifest.json beside it.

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
            manifestDestination = fullfile(destinationFolder, ...
                [destinationStem, '_RunManifest.json']);
            if isfile(destinationPath) || isfile(manifestDestination)
                error('flimgui:canonicalExportExists', ...
                    'The destination artifact or manifest sidecar already exists. Choose a new name.');
            end

            manifestSource = fullfile(sourceRoot, 'RunManifest.json');
            if ~isfile(manifestSource)
                error('flimgui:canonicalRunUnavailable', ...
                    'RunManifest.json is missing from the canonical run folder.');
            end
            [artifactCopied, artifactMessage] = copyfile(canonicalSource, destinationPath);
            if ~artifactCopied
                error('flimgui:canonicalExportFailed', ...
                    'Could not copy the canonical artifact: %s', artifactMessage);
            end
            [manifestCopied, manifestMessage] = copyfile(manifestSource, manifestDestination);
            if ~manifestCopied
                delete(destinationPath);
                error('flimgui:canonicalExportFailed', ...
                    'Could not copy the manifest sidecar: %s', manifestMessage);
            end

            receipt = struct( ...
                'artifactId', char(string(artifactId)), ...
                'sourcePath', canonicalSource, ...
                'artifactPath', destinationPath, ...
                'manifestPath', manifestDestination);
        end
    end

    methods (Static, Access = private)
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
