classdef SpatialMetabolismAdapter
    %SPATIALMETABOLISMADAPTER Column selectors for high-res per-cell
    %   spatial/network analyses that already run unconditionally
    %   (capability-gated) inside every high-res batch, flattened into
    %   CellNetworkTable by COMPUTEHIGHRESMETRICS.m - but have no
    %   dedicated view anywhere in the GUI today. Stateless, no Gateway
    %   call (no FLIM_Pipeline function is invoked here) - this class
    %   only groups already-computed column names by which analysis
    %   sub-function produced them, matching CLUSTERDATAADAPTER's own
    %   "reshapes/pools already-resolved data" charter.
    %
    %   Every column list here is intersected against the table's actual
    %   VariableNames before use (never assumed present) - a future
    %   pipeline change that renames/drops a column degrades to "fewer
    %   columns shown," never an error.

    methods (Static)
        function names = zonalMetabolismColumns()
            %ZONALMETABOLISMCOLUMNS Perinuclear-vs-peripheral gradients
            %   from ANALYZEZONALMETABOLISM.m/ANALYZEMITOZONALDISTRIBUTION.m
            %   (both require the 'nucleus' capability - see
            %   ZonalDataAvailable).
            names = {'NADH_Perinuclear_intensity_au', 'NADH_Peripheral_intensity_au', ...
                'NADH_intensity_ZonalRatio_PeriNuc_to_Periph', ...
                'NADH_Perinuclear_lifetime_ns', 'NADH_Peripheral_lifetime_ns', ...
                'NADH_Lifetime_ZonalRatio_PeriNuc_to_Periph', ...
                'ZonalPerinuclearPixelCount', 'ZonalPeripheralPixelCount', 'ZonalOverlapPixelCount', ...
                'ZonalPerinuclearCoverage_Cytoplasm', 'ZonalPeripheralCoverage_Cytoplasm', ...
                'ZonalHasPerinuclearSupport', 'ZonalHasPeripheralSupport', ...
                'ZonalHasNonOverlappingPairedSupport', ...
                'FLIRR_Perinuclear', 'FLIRR_Peripheral', 'FLIRR_ZonalRatio_PeriNuc_to_Periph', ...
                'Mito_Perinuclear_density', 'Mito_Peripheral_density', 'Mito_density_ZonalRatio', ...
                'NADH_Mito_Perinuclear_intensity_au', 'NADH_Mito_Peripheral_intensity_au', 'NADH_Mito_ZonalRatio', ...
                'NADH_Mito_Perinuclear_lifetime_ns', 'NADH_Mito_Peripheral_lifetime_ns', 'NADH_Mito_Lifetime_ZonalRatio'};
        end

        function names = mitoNetworkColumns()
            %MITONETWORKCOLUMNS Per-cell mitochondrial network morphology
            %   from ANALYZEMITONETWORK.m (requires the 'mito' capability
            %   - see MitoDataAvailable).
            names = {'MitoNetworkLength_um', 'MitoBranchLength_mean_um', 'MitoFragmentationIndex', ...
                'MitoBranchCount', 'MitoJunctionCount', 'MitoEndpointCount', 'MitoArea_um2', ...
                'MitoDensity_cellArea'};
        end

        function names = colocalizationColumns()
            %COLOCALIZATIONCOLUMNS Per-cell NADH/FAD colocalization from
            %   ANALYZECOLOCALIZATION.m (always computed for a
            %   highres-branch cell, no capability gate).
            names = {'NADH_FAD_PearsonCorrelation', 'NADH_overlapping_FAD_MandersM1', ...
                'FAD_overlapping_NADH_MandersM2', 'NADH_overlapping_FAD_tMandersM1', ...
                'FAD_overlapping_NADH_tMandersM2', 'NADH_Mito_EnrichmentRatio', 'FAD_Mito_EnrichmentRatio'};
        end

        function names = availableColumnsFor(tbl, mode)
            %AVAILABLECOLUMNSFOR MODE's candidate column list, filtered to
            %   whichever of those columns TBL actually has (see class
            %   header - never assumes a column is present).
            switch mode
                case 'Zonal Metabolism'
                    % Older runs stored bounded redox derivatives. Keep their
                    % original names and values only if the saved table has them.
                    legacy = {'RedoxRatio_Perinuclear', 'RedoxRatio_Peripheral', ...
                        'RedoxRatio_ZonalIndex_PeriNuc_to_Periph', 'RedoxRatio_Mito_Perinuclear', ...
                        'RedoxRatio_Mito_Peripheral', 'RedoxRatio_Mito_ZonalIndex'};
                    candidates = [flimgui.model.SpatialMetabolismAdapter.zonalMetabolismColumns(), legacy];
                case 'Mitochondrial Network'
                    candidates = flimgui.model.SpatialMetabolismAdapter.mitoNetworkColumns();
                case 'Colocalization'
                    candidates = flimgui.model.SpatialMetabolismAdapter.colocalizationColumns();
                otherwise
                    candidates = {};
            end
            if isempty(tbl) || height(tbl) == 0
                names = {};
                return;
            end
            names = intersect(candidates, tbl.Properties.VariableNames, 'stable');
        end

        function outTbl = filterTable(cellNetworkTable, mode)
            %FILTERTABLE Identifier columns (CellID/ImageLabel, whichever
            %   are present) plus every column AVAILABLECOLUMNSFOR(MODE)
            %   finds - a plain read-only sub-table for display, never
            %   modifying CELLNETWORKTABLE itself.
            columns = flimgui.model.SpatialMetabolismAdapter.availableColumnsFor(cellNetworkTable, mode);
            if isempty(columns)
                outTbl = table();
                return;
            end
            idColumns = intersect({'CellID', 'ImageLabel'}, cellNetworkTable.Properties.VariableNames, 'stable');
            outTbl = cellNetworkTable(:, [idColumns, columns]);
        end
    end
end
