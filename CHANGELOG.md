# Changelog

## 1.1.0, 2026-12-08

- Release of the Workbench described in the software article. The version
  label changes from `1.1.0-rc2`; the Workbench code is otherwise that of
  `48fa085`.
- The install pin is backend `ce38f006f2e57e676a737671ba93d932c14eeeb8`
  (branch `submission/20261208`, version 1.0.0). Its measurements equal those
  of `f963f80`. The backend commits after it change documentation, licences
  and the synthetic verifier, and make the run manifest index every produced
  file when the output folder is reached through a symbolic link. With earlier
  backends such runs lacked the `SingleCellTable.csv` entry, so Explore showed
  the mask label and path as `Not recorded` and the single-cell export was
  unavailable.

## Local revision — 2026-12-07

- Explore's Provenance drawer shows the selected sample or cell's saved
  segmentation method, adapter, version, fallback reason and model details.
  Missing and blank values remain `Not recorded`; full text is available in
  the table tooltip.
- Spatial Metabolism reads the saved zone sizes, overlap, coverage and
  support flags. It shows historical zonal redox derivatives only when
  those original columns exist in the loaded run.
- The install pin is backend `f963f80a10ce3402a28f7cb9573ca8c8235b14b9`.

## Local revision — 2026-12-06

- Explore shows the selected cell's recorded mask label and run-relative path
  from the backend's single-cell CSV, without guessing missing or ambiguous
  associations. The path tooltip remains readable for long file names.
- QC flags follow canonical cell-table row order even when fields are
  interleaved. A false flag is shown as `Not flagged`, not as an assessment.
- The install pin was backend `811d264893c163d1df7c3c777ae8211bae864e55`.

## 1.1.0-rc2 — 2026-12-05

- Preview and Manual Segmentation now show each sample's input NAD(P)H and FAD
  amplitude-weighted lifetime maps (`tau_Av_Amp`, converted to ns by the backend)
  instead of the per-channel photon-count (`Events`) images. The colour range follows
  the configuration's `display.lifetimeRange_ns`.
- Explore Results, Spatial Metabolism and Publication Figure omit the per-channel
  intensity and photon-count columns that the loaded run lists in its manifest
  `reporting` record, unless that run set `stats.includeChannelIntensityEndpoints`.
  The canonical tables and exports keep every column; runs without the record (older
  backends) display as before.
- Saved overlays shown in Explore and Compare come from the backend, which now draws
  them from lifetime maps and measurement masks by default.
- Explore, Preview and Compare open on the first overlay listed in the sample's
  `<sample>_Overlay_display.json` (the lifetime figure) instead of the first TIFF in
  the manifest (the label mask).
- Explore → Statistics shows the backend's field- and dish-aware contrasts
  (`AcquisitionAwareStatistics.csv`) above the legacy cells-as-observations panel.
- Explore details label `_ns` columns and `ORR_RatioOfSums` with their units.
- The Dataset button reads "Discover & Validate" (it showed a doubled ampersand).
- Three tests that need the original study datasets now skip by assumption when the
  data are absent, as the other data-dependent tests do.
- The gateway negotiates one optional backend function,
  `convertLifetimeImageToNanoseconds`; backends without it still connect.
- Explore → Actions → Export single-cell table… copies the run's
  `SingleCellTable.csv` (one row per cell) with its data dictionary and manifest,
  byte for byte, for analysis in other software. Enabled for completed, non-stale
  runs that list the table (backend `bda7076` or later).
- Pinned backend: `Cyruskraad/Metabolic-FLIM` branch `claude/workflow-display-revision` (`bda7076`).

## 1.1.0-rc1 — 2026-09-12

- Introduced the calmer Prepare → Run → Explore workspace with compatible logical
  aliases, lazy presentation views, and visible phase/context controls.
- Added Overview New/Open behavior, full unapplied Essential/Advanced configuration
  drafts, exact CLI field-path hints, search, Apply, and dataset-bound Review readiness.
- Kept execution authoritative: Run validates through the CLI, displays bounded
  stage/progress/log state, and supports cooperative cancellation at CLI checkpoints.
- Added compact percentage-labelled Run gauge ticks and preserved partial progress for
  cancelled active attempts; opened cancelled results now show neutral progress.
- Documented the GUI-only source-install path, external backend requirement, and known
  non-finite saved-manifest configuration replay limitation.
- This is release preparation only: final full-suite, native/visual, package, and
  independent-review gates remain pending.

## 1.0.0 release-candidate verification — 2026-09-12

- Invalidated stale saved previews when dataset/configuration/dependency changes.
- Corrected dependency guidance to describe the CLI's explicit fail-closed AI policy.
- Bound generated publication figures to their original run manifest; prevented
  cross-run provenance sidecars and invalidated obsolete GUI export actions.
- Cleared previously rendered clustering, phasor and comparison content when runs change.
- Added compact-window Results overflow handling and visible-layout regressions.
- Corrected dark scatter-series contrast and preserved literal scientific axis labels.
- Centralized presentation-listener teardown so closed views cannot receive late
  backend updates or be revived when the same session is reopened.
- Repeated both complete scientific branches against the current CLI and preserved
  fresh test/analyzer/equivalence/visual evidence in the repository.
- Documented a GUI-only source distribution and explicit public-release limitations.

## 1.0.0 — 2026-09-01

- Replaced duplicated GUI batch orchestration with the versioned CLI facade.
- Added capability negotiation, authoritative preflight/run/load APIs, scoped path
  restoration, shadow protection, progress/log callbacks, and safe cancellation.
- Made statistics, phasor, clustering, grouping, and result loading artifact-backed.
- Disabled unsupported GUI-only segmentation, manual-edit, and robust-statistics paths
  rather than allowing scientific drift or silent fallback.
- Added canonical group assignments, schema-3 manifests, artifact indexing, executable
  source fingerprints, and atomic session replacement.
- Added exact canonical artifact copying with manifest sidecars.
- Corrected Large_FOV clustering metric selection and constant-correlation module
  handling in the backend with regression tests.
- Added low/high CLI equivalence, loader, dependency, cancellation, repeated-state,
  interaction, and export tests; refreshed installation and user documentation.
