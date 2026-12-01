classdef SimulatedCapabilityGateway < flimgui.controller.PipelineGateway
    %SIMULATEDCAPABILITYGATEWAY Test-local capability-record override.
    %   The parent gateway still owns the real compatible backend root and
    %   scoped calls. Only getCapabilities() is replaced to exercise the
    %   GUI's unavailable-dependency presentation boundary.

    properties
        SimulatedCapabilities struct
    end

    methods
        function obj = SimulatedCapabilityGateway(pipelineRoot, capabilities)
            obj@flimgui.controller.PipelineGateway(pipelineRoot);
            obj.SimulatedCapabilities = capabilities;
        end

        function capabilities = getCapabilities(obj)
            capabilities = obj.SimulatedCapabilities;
        end
    end
end
