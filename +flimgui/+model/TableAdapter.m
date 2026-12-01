classdef TableAdapter
    %TABLEADAPTER Schema-agnostic table/struct -> uitable rendering.
    %
    %   Every method here reads column/field names dynamically at render
    %   time (Properties.VariableNames / fieldnames) rather than
    %   hardcoding a metric name - this is what lets Results/Preview/Stats
    %   tabs keep working as FLIM_Pipeline's per-cell metric set (24
    %   fields Large_FOV, ~54 high-res) gains or loses columns over time.
    %
    %   groupedTable/meanGroupedTable are always read via
    %   Properties.RowNames, never .Row - a previously-confirmed bug
    %   elsewhere in this pipeline's history, kept here as a cautionary
    %   precedent (see FLIM_Pipeline's PROVENANCE_AND_REFACTORING_REPORT.md).

    methods (Static)
        function value = formatValue(raw)
            %FORMATVALUE Render one cell's raw value for uitable display.
            if isnumeric(raw) && isscalar(raw)
                value = raw;
            elseif isnumeric(raw) && isvector(raw) && numel(raw) > 1
                value = sprintf('mean=%.4g (n=%d)', mean(raw, 'omitnan'), numel(raw));
            elseif islogical(raw) && isscalar(raw)
                value = raw;
            elseif ischar(raw) || (isstring(raw) && isscalar(raw))
                value = char(raw);
            elseif iscellstr(raw)
                value = strjoin(raw, ', ');
            elseif isempty(raw)
                value = '';
            elseif isstruct(raw) && isscalar(raw)
                value = sprintf('<struct: %s>', strjoin(fieldnames(raw), ', '));
            elseif isa(raw, 'function_handle')
                value = func2str(raw);
            elseif isnumeric(raw) || islogical(raw)
                value = mat2str(raw);
            else
                value = sprintf('<%s>', class(raw));
            end
        end

        function [data, columnNames] = fromStructArray(structArray)
            %FROMSTRUCTARRAY struct array (e.g. cellRows) -> uitable data.
            if isempty(structArray)
                data = {};
                columnNames = {};
                return;
            end
            columnNames = fieldnames(structArray)';
            nRows = numel(structArray);
            data = cell(nRows, numel(columnNames));
            for r = 1:nRows
                for c = 1:numel(columnNames)
                    data{r, c} = flimgui.model.TableAdapter.formatValue(structArray(r).(columnNames{c}));
                end
            end
        end

        function tbl = drillDownVectorRow(rowStruct)
            %DRILLDOWNVECTORROW Expand a "one sample, vector-valued fields"
            %   row struct (as in the Large_FOV mainTable) into a per-cell
            %   table: rows = cells, columns = metric names.
            fields = fieldnames(rowStruct);
            n = 0;
            for i = 1:numel(fields)
                n = max(n, numel(rowStruct.(fields{i})));
            end
            data = cell(n, numel(fields));
            for c = 1:numel(fields)
                v = rowStruct.(fields{c});
                for r = 1:n
                    if iscell(v) && numel(v) >= r
                        data{r, c} = flimgui.model.TableAdapter.formatValue(v{r});
                    elseif ~iscell(v) && numel(v) >= r
                        data{r, c} = flimgui.model.TableAdapter.formatValue(v(r));
                    else
                        data{r, c} = [];
                    end
                end
            end
            tbl = cell2table(data, 'VariableNames', matlab.lang.makeValidName(fields));
        end

        function [data, columnNames] = fromRowNamedTable(tbl)
            %FROMROWNAMEDTABLE table with Properties.RowNames -> uitable
            %   data, RowNames prepended as a leading "Group" column.
            rowNames = tbl.Properties.RowNames;
            varNames = tbl.Properties.VariableNames;
            nRows = height(tbl);
            data = cell(nRows, numel(varNames) + 1);
            for r = 1:nRows
                if isempty(rowNames)
                    data{r, 1} = sprintf('Row %d', r);
                else
                    data{r, 1} = rowNames{r};
                end
            end
            for c = 1:numel(varNames)
                col = tbl.(varNames{c});
                for r = 1:nRows
                    if iscell(col)
                        raw = col{r};
                    else
                        raw = col(r);
                    end
                    data{r, c + 1} = flimgui.model.TableAdapter.formatValue(raw);
                end
            end
            columnNames = [{'Group'}, varNames];
        end

        function [data, columnNames] = fromPlainTable(tbl)
            %FROMPLAINTABLE A plain table (no RowNames, no leading group
            %   column) -> uitable data, every value passed through
            %   FORMATVALUE - safe for a column of any type UITABLE.DATA
            %   itself would reject (e.g. a STRING column, which
            %   TABLE2CELL leaves as a `string` scalar per cell -
            %   confirmed live: uitable.Data errors on that with "Values
            %   within a cell array must be numeric, logical, or char").
            varNames = tbl.Properties.VariableNames;
            nRows = height(tbl);
            data = cell(nRows, numel(varNames));
            for c = 1:numel(varNames)
                col = tbl.(varNames{c});
                for r = 1:nRows
                    if iscell(col)
                        raw = col{r};
                    else
                        raw = col(r);
                    end
                    data{r, c} = flimgui.model.TableAdapter.formatValue(raw);
                end
            end
            columnNames = varNames;
        end
    end
end
