classdef ConfigService < flimgui.controller.PipelineService
    %CONFIGSERVICE Wraps config creation/validation + UI field hints.
    %
    %   The "hints" map below is the ONLY hand-maintained knowledge this
    %   GUI has about individual config fields - it exists purely to
    %   render a nicer control (a dropdown instead of a free-text field,
    %   a folder-browse button) for fields whose *meaning* the struct
    %   shape alone can't express. A field with no hint entry still
    %   renders correctly via ConfigFormModel's generic type-based
    %   fallback (see StructFormBuilder) - hints only improve the UX, they
    %   are never required for correctness. If FLIM_Pipeline adds a new
    %   config field, it appears automatically with a generic control;
    %   add a hint here only to make its widget nicer.

    methods
        function obj = ConfigService(gateway, session)
            obj = obj@flimgui.controller.PipelineService(gateway, session);
        end

        function config = getDefaultConfig(obj)
            config = obj.Gateway.getDefaultConfig();
        end

        function validate(obj, config)
            %VALIDATE Throws (via the pipeline's own rules) if CONFIG is invalid.
            %   Deliberately never re-implements validation logic here -
            %   always defers to FLIM_Pipeline's own validateConfiguration
            %   so this stays correct even as that function's rules evolve.
            obj.Gateway.validateConfiguration(config);
        end

        function hints = fieldHints(~)
            %FIELDHINTS Dotted config path -> hint struct for special-case rendering.
            %   hint.kind one of: 'folder', 'enum', 'cellstrList', 'readonlyHandle'
            %   hint.options (enum only): cellstr of allowed values
            hints = containers.Map('KeyType', 'char', 'ValueType', 'any');
            hints('datasetRoot')               = struct('kind', 'folder');
            hints('outputRoot')                = struct('kind', 'folder');
            hints('segmentationDependencyDir') = struct('kind', 'folder');
            hints('resolutionMode')            = struct('kind', 'enum', ...
                'options', {{'auto', 'lowres', 'highres'}});
            hints('lowRes.segmentationMethod') = struct('kind', 'enum', ...
                'options', {{'auto', 'ai', 'classical'}});
            hints('highRes.segmentationMethod') = struct('kind', 'enum', ...
                'options', {{'auto', 'ai', 'classical'}});
            hints('stats.multipleComparisonCorrection') = struct('kind', 'enum', ...
                'options', {{'none', 'bonferroni', 'benjamini-hochberg'}});
            hints('grouping.controlKeyword')   = struct('kind', 'cellstrList');
            hints('grouping.treatmentKeyword') = struct('kind', 'cellstrList');
            hints('lowRes.segmentationFcn')    = struct('kind', 'readonlyHandle');
            hints('highRes.segmentationFcn')   = struct('kind', 'readonlyHandle');
            hints('stats.statisticalUnit') = struct('kind', 'enum', 'options', {{'cell', 'sample'}});
            paths = {'datasetRoot','outputRoot','resolutionMode','lowRes.segmentationMethod', ...
                'highRes.segmentationMethod','grouping.controlKeyword','grouping.treatmentKeyword', ...
                'stats.statisticalUnit','stats.multipleComparisonCorrection','qc.enabled', ...
                'phasor.enabled','clustering.enabled','classification.enabled'};
            labels = {'Dataset folder','Output folder','Resolution mode','Large_FOV segmentation', ...
                'High-resolution segmentation','Control keywords','Treatment keywords', ...
                'Statistical unit','Multiple-comparison correction','Enable quality control', ...
                'Enable phasor','Enable clustering','Enable classification'};
            for i = 1:numel(paths)
                h = struct();
                if isKey(hints, paths{i}), h = hints(paths{i}); end
                h.label = labels{i}; h.profile = 'essential';
                hints(paths{i}) = h;
            end
            h = hints('stats.statisticalUnit');
            h.description = 'cell = cells; sample = image/FOV. Neither automatically establishes donor or animal independence.';
            hints('stats.statisticalUnit') = h;
            hints('highRes.maxNucleusArea_px') = struct('label', 'Maximum nucleus area', 'unit', 'px', ...
                'description', 'The CLI permits Inf for no upper limit.');
        end
    end

end
