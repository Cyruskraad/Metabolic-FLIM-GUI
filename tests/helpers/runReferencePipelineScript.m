function results = runReferencePipelineScript(pipelineRoot, datasetRoot, config)
%RUNREFERENCEPIPELINESCRIPT Execute the real run_flim_analysis.m script and
%   return its RESULTS variable - used ONLY by
%   testBatchRunServiceConsistency.m to compare BatchRunService's output
%   against the actual reference script, not by the app itself.
%
%   Scripts execute in the workspace of whoever calls them - DATASETROOT
%   and CONFIG are already local variables in this function's workspace
%   (they are its input arguments), matching exactly what
%   run_flim_analysis.m expects to find predefined; RESULTS becomes a
%   local variable here once the script finishes, which this function
%   then returns.
arguments
    pipelineRoot (1, :) char
    datasetRoot (1, :) char
    config (1, 1) struct
end
run(fullfile(pipelineRoot, 'run_flim_analysis.m'));
end
