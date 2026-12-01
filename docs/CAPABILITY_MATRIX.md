# GUI-to-CLI capability matrix

Classification: **delegated** = authoritative CLI; **presentation** = GUI-only display;
**disabled** = intentionally unavailable until a stable CLI API exists.

## Audit classification crosswalk

The numbered categories below preserve the requested audit taxonomy; the main
matrix records the current disposition rather than leaving repaired defects marked
as active.

| Audit category | Identified components or behavior | Disposition |
|---|---|---|
| 1. Correctly delegated | ConfigService, PipelineGateway, BatchRunService, StatsService, ClusteringService | CLI calls or canonical artifact readers |
| 2. GUI-only presentation | App, theme, session, widgets, table/result adapters, spatial plots | Retained with schema/state tests |
| 3. Duplicated science | Former batch loop, phasor derivation, GUI statistics/grouping, segmentation and clustering | Removed or explicitly disabled; inventory below |
| 4. Stale API/schema assumptions | Gateway signatures, result units/columns, previous-run loading | Versioned gateway and manifest-backed adapters |
| 5. Missing CLI capability | Live preview, manual-mask input, selected-cell spatial-map output | Not invented in GUI; explained in views |
| 6. Partial GUI feature | Classification is accessible through canonical files, not a dedicated interactive trainer | Explicit scope limitation |
| 7. Broken/untested behavior | Stale preview/dependency state, cross-run figure provenance, small-window overflow | Regression repairs; see final validation evidence |
| 8. Unnecessary feature | Independent GUI recompute-statistics/robust-comparison controls | Disabled rather than offering divergent inference |
| 9. Professional-release blocker | Missing fresh evidence, stale provenance, unreachable small-screen content; public distribution metadata | Code defects addressed by validation plan; packaging/public release remains separately gated |

| Capability | Current boundary | Classification | Release state |
|---|---|---|---|
| Guided shell, aliases, lazy views | Prepare/Run/Explore panels; logical aliases resolve to stable `uipanel` containers | presentation | Functional; interactions use visible phase/context controls |
| Application shell/theme/session | GUI layout and state only | presentation | Functional |
| Pipeline discovery/version | Locator + capability negotiation | delegated | Functional |
| Prepare Overview / New / Open | GUI-only routing; New resets in-memory run presentation, Open binds immutable canonical artifacts | presentation/delegated | Functional; neither action silently replaces the editable draft |
| Config defaults/validation | CLI config and validator | delegated | Functional |
| Essential / Advanced / search | One full unapplied draft with exact CLI field-path tooltips; Advanced preserves/searches all leaves | presentation | Functional; navigation/search do not apply or restore defaults |
| Apply / Review readiness | Complete draft validation, then dataset-bound authoritative preflight | delegated/presentation | Functional; Run requires a current review and validates again |
| Config form rendering | Generic struct controls/hints | presentation | Functional |
| Dataset discovery/validation | `preflightFlimAnalysis` | delegated | Functional |
| Scale/mode/token/lifetime units | CLI preflight | delegated | Functional |
| Segmentation preview | Raw channels + saved canonical overlay only | disabled/presentation | Recompute disabled |
| Manual segmentation | Raw context only | disabled/presentation | Editing/saving disabled |
| Batch execution | `runFlimAnalysis` through thin hook adapter | delegated | Functional |
| Progress/logging | Versioned CLI callbacks rendered by GUI | delegated/presentation | Functional |
| Cancellation | CLI safe checkpoints; GUI request/lifecycle | delegated | Functional |
| Low/high metrics | CLI saved tables | delegated | Functional |
| Grouping | CLI `GroupAssignments.mat` | delegated | Functional |
| Statistics/correction/effects/CI | CLI `StatisticalResults.mat` and `Statistical_Results.xlsx` | delegated | Read-only functional |
| GUI robust/mixed-effects inference | No second implementation | disabled | Explicitly disabled |
| Linked Explore studio | Manifest-indexed rasters + canonical table rows + exact inspector | presentation | Functional |
| Spatial metabolism | Select/plot existing high-res columns | presentation | Functional |
| Phasor | Canonical `PhasorCoordinates.mat`; no G/S derivation | delegated/presentation | Functional when enabled |
| Clustering | Canonical assignments/embedding/profiles/silhouette | delegated/presentation | Functional when enabled |
| Classification | CLI artifacts/manifests; no separate trainer | delegated | No dedicated trainer view |
| QC | CLI artifacts/manifests | delegated | Available in run artifacts |
| Overlay comparison | Reads canonical saved overlays | presentation | Functional |
| Publication figures | CLI generator, GUI window/export | delegated/presentation | Functional; blocked if stale |
| Canonical export | Byte-for-byte artifact + manifest copy | presentation | Functional |
| Previous-run loading | CLI manifest loader | delegated | Functional; fails closed |
| Dependency report | CLI capability/preflight | delegated/presentation | Functional |
| Installation | GUI setup + external backend selection | presentation | Functional |
| `.mltbx` | GUI-only package after redistribution metadata | deferred | Documented |

## Duplicated-logic inventory and disposition

| Former/identified duplicate | Disposition |
|---|---|
| GUI batch discovery/segmentation/metric/group/stats loop | Removed; `BatchRunService` calls the CLI runner. |
| GUI-owned scientific config defaults/acquisition frequency | Removed; CLI config is authoritative. |
| GUI grouping during comparison | Removed; canonical group assignments are loaded. |
| GUI statistical inference and robust/mixed-effects path | Replaced with artifact reader; recomputation disabled. |
| GUI phasor G/S calculation and summary statistics | Removed; canonical coordinates only. |
| GUI clustering fit/k selection/projection | Removed; canonical artifacts only. |
| GUI segmentation preview computation | Disabled until a stable CLI preview API exists. |
| GUI manual-mask scientific mutation | Disabled until a stable CLI edit/provenance API exists. |
| Display-table-to-XLSX reconstruction | Removed; exact CLI artifact/manifest copy. |

`SpatialMetabolismAdapter`, `TableAdapter`, scatter/table widgets, and overlay comparison
perform schema selection, formatting, filtering, or plotting only. They do not define a
scientific formula or inference.
