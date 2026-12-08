# Handoff: FLIM Analysis Workbench (GUI)

Repository `Cyruskraad/Metabolic-FLIM-GUI`, private. Version 1.1.0-rc2.
State on 7 December 2026; on 8 December only the backend pin and documentation changed (branch `submission/20261208`).

## Where things stand

| | |
|---|---|
| Working branch | Local `submission/20261208` (from `codex/traceable-workflow`, based on the unmerged GUI PR #1) |
| Revision | See the local git log for the segmentation provenance, mask trace and QC presentation fixes |
| Pinned backend | `Cyruskraad/Metabolic-FLIM` at `d86f734bea40b677864a38068c7d7a965be7757b` (see README) |
| MATLAB | R2025b Update 4 (macOS, Apple M3 Max) |

The Workbench does no science. It calls the backend through one gateway
(`flimgui.controller.PipelineGateway`), shows the artifacts the backend
saved and copies them byte for byte. Keep it that way: any new analysis
belongs in the backend, with provenance and an equivalence test.

The 6 December local revision displays a selected cell's backend-recorded
mask label and run-relative path. Missing or ambiguous associations stay
unrecorded. Explore maps QC flags to the canonical cell-table row and says
`Not flagged` for a false flag, which alone does not establish assessment.
The earlier `bda7076` evidence below remains historical.

On 7 December the Explore provenance drawer was extended to display the
selected canonical sample's low-resolution segmentation details or selected
cell's high-resolution details. Blank and absent values remain `Not recorded`;
the GUI does not infer them from configuration or aggregate manifest summaries.

## What PR #1 adds

- **Preview and Manual Segmentation** show the input NAD(P)H and FAD
  `tau_Av_Amp` maps, not photon-count images.
- **Explore, Preview and Compare** open on the overlay that the backend's
  `<sample>_Overlay_display.json` lists first.
- **Explore → Statistics** shows `AcquisitionAwareStatistics.csv` above the
  legacy panel.
- **Tables and figure choices** hide the per-channel intensity and
  photon-count columns listed in the manifest's `reporting` record.
- **Explore → Actions → Export single-cell table…** (`922c8be`) copies
  `SingleCellTable.csv`, `<name>_dictionary.csv` and
  `<name>_RunManifest.json`. Nothing is written unless all three names are
  free.
  - The service methods are `CanonicalExportService.hasSingleCellTable` and
    `copySingleCellTable`.
  - The callback is `ResultsTab.onExportSingleCellTable`.
- **Documentation** (README, `docs/FIRST_RUN.md`, CHANGELOG) follows the
  working first-run order: Discover & Validate first, U-Net folder in
  Advanced settings.

## How to run

```matlab
setupFlimGui('/path/to/Metabolic-FLIM/src/FLIM_Pipeline')   % records the backend in the FLIM_GUI pipelineRoot preference
app = launchFlimGui();
```

**Backend preference on the author's laptop.** The `FLIM_GUI` `pipelineRoot`
preference holds the text "(not set)". `PipelineLocator` therefore falls
back to `FLIM_Cluade_Optimized/FLIM_Pipeline`, two folders above the GUI
clone. That is an older backend, with 90 settings fields instead of 107. Run `setupFlimGui` with the revision backend
before using the Workbench or the tests that need a real backend.

## Tests

- Run them with `runtests('tests')` from the repository root, with the
  preference set as above.
- At `922c8be` with backend `bda7076`: 242 tests, 220 passed, 0 failed, 22
  skipped by assumption (they need the original study datasets, which are
  not distributed).
- Under `-batch`, MATLAB's uifigure renderer sometimes stalls a test file.
  - Rerun the file; three files needed one retry on 6 December.
  - `testExploreWorkspace` never finishes in one session. Run its 13 tests
    one at a time (all pass).

The resumable runner with a watchdog is on the author's laptop, under
`revision_20261205/validation/workbench_bda7076/scripts/`
(`suite_watchdog2.sh`, `run_gui_suite_resumable.m`, `run_one_test.m`,
`isolate_explore.sh`, `collect_suite.m`).

## Matched runs, command line vs Workbench

The same folder holds the driver for the visible-Workbench sessions:
- `run_specs.m` defines the sessions;
- `run_session.m` points the preference at the revision backend for the
  session and restores it afterwards;
- `gui_driver.m` makes the gestures, with `matlab.uitest`, and a stub for
  the native save dialog;
- `cli_runs.m` makes the matched command-line runs, and `compare_runs.m`
  compares them.

Results:
- **6 December**, single-cell export: the shipped synthetic Large_FOV set
  gave 31 compared files identical (workbooks cell for cell), and 48 driver
  checks passed.
- **Earlier sessions** (GUI `3b60fef` to `43e3606`) are recorded in the
  manuscript's `supplementary/tables/TableS4_workbench_comparison.csv`.

## Known limitations

- Validating a high-resolution dataset before the U-Net folder is set stops
  with a message asking for it.
- Live segmentation preview, manual mask editing and re-analysis in the
  interface are disabled until the backend exposes them with provenance.
- The native save and folder dialogs were stubbed in the matched runs and
  not exercised by gesture.

## Decisions left to the authors

- Merge PR #1 after the backend stack (`Metabolic-FLIM` #1–#3).
- Public release.
- Whether to keep `FLIM_Cluade_Optimized` as a fallback location in
  `PipelineLocator`.
