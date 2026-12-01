classdef LogEventData < event.EventData
    %LOGEVENTDATA Payload for RunSession's LogAppended event.

    properties
        Entry struct
    end

    methods
        function obj = LogEventData(entry)
            obj.Entry = entry;
        end
    end
end
