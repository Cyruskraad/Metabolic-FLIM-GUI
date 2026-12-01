classdef ControlledDependencyCheckService < handle
    %CONTROLLEDDEPENDENCYCHECKSERVICE Deterministic DependenciesTab double.
    %   This is GUI lifecycle coverage only; it never probes, installs, or
    %   changes any physical toolbox, Python environment, or model.

    properties
        DuringCellposeFcn = []
        CheckAllCount (1,1) double = 0
        TestCellposeCount (1,1) double = 0
        SetFolderCount (1,1) double = 0
        LastFolder (1,:) char = ''
    end

    methods
        function report = checkAll(obj)
            obj.CheckAllCount = obj.CheckAllCount + 1;
            report = struct( ...
                'toolboxes', struct('name', 'Synthetic Toolbox', 'ok', true, ...
                    'detail', 'Synthetic dependency available.'), ...
                'cellpose', struct('classPresent', true, ...
                    'pythonVersion', 'synthetic', 'pythonStatus', 'Loaded'), ...
                'segmentationDependency', struct('folder', '', ...
                    'source', 'synthetic', 'found', false, 'fileCount', 0, ...
                    'errorIdentifier', '', 'detail', 'Synthetic dependency state.'));
        end

        function info = testCellpose(obj)
            obj.TestCellposeCount = obj.TestCellposeCount + 1;
            if ~isempty(obj.DuringCellposeFcn)
                obj.DuringCellposeFcn();
            end
            info = struct('ok', false, 'detail', 'Synthetic Cellpose probe result.');
        end

        function changed = setSegmentationDependencyDir(obj, selectedFolder)
            obj.SetFolderCount = obj.SetFolderCount + 1;
            obj.LastFolder = char(selectedFolder);
            changed = true;
        end
    end
end
