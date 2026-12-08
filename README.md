# FLIM Analysis Workbench

Version 1.1.0 is a MATLAB `uifigure` application for the Metabolic FLIM
Pipeline. The GUI is an interface to a separate, versioned `FLIM_Pipeline`
installation; it is not a second analysis pipeline.

The finalized CLI owns configuration, validation, scale and mode detection,
segmentation, metrics, grouping, statistics, QC, phasor analysis, clustering,
classification, figures, exports, and provenance. The GUI owns interaction,
presentation, navigation, and safe lifecycle handling. Scientific tables are
loaded from canonical run artifacts rather than recalculated by views.

## Requirements

- MATLAB R2025b with Desktop is the target. The previous GUI candidate was exercised
  on R2025b. See [verification scope](#verification-scope) for this checkout.
- The pinned Metabolic FLIM CLI revision below (version 1.0.0, API 1.0.0, manifest schema 3).
  Until the repositories are public, GitHub access to both is required.
- Image Processing Toolbox and Statistics and Machine Learning Toolbox.
- Deep Learning Toolbox when AI segmentation is selected.
- Wavelet Toolbox for configurations that request wavelet-based rendering.
- Medical Imaging Toolbox with its Interface for Cellpose support package when
  large-field Cellpose is selected (no separate Python installation was needed on the
  tested Mac).
- The trained high-resolution U-Net and its MATLAB adapter when high-resolution AI
  segmentation is selected. The model is not bundled here.

The **Prepare → Capabilities** workspace reads the backend's capability record; it
does not maintain a separate list of scientific dependencies.

## Install and launch

Clone the GUI and CLI as siblings, then check out the pinned backend revision.

```sh
git clone --branch submission/20261208 https://github.com/Cyruskraad/Metabolic-FLIM-GUI.git
git clone https://github.com/Cyruskraad/Metabolic-FLIM.git
git -C Metabolic-FLIM fetch origin submission/20261208
git -C Metabolic-FLIM checkout --detach ce38f006f2e57e676a737671ba93d932c14eeeb8
```

Both repositories are private until the authors publish them; until then these instructions require access to both. The backend tag `v1.0.0` marks the pinned backend commit, and the Workbench tag `v1.1.0` marks this release.

In MATLAB, point `guiRoot` to the root of this clone and `pipelineRoot` to the
backend folder under `src`:

```matlab
guiRoot = '/absolute/path/to/Metabolic-FLIM-GUI';
pipelineRoot = '/absolute/path/to/Metabolic-FLIM/src/FLIM_Pipeline';
addpath(guiRoot);
report = setupFlimGui(pipelineRoot);
app = launchFlimGui();
```

`setupFlimGui` validates API compatibility, remembers the external pipeline location,
and does not leave the backend on the MATLAB path. On later sessions:

```matlab
addpath('/absolute/path/to/Metabolic-FLIM-GUI');
app = launchFlimGui();
```

If the saved backend moves, call `setupFlimGui(newPipelineRoot)` again. The app can
also guide selection when automatic discovery fails.

For the extracted-source path and the exact GUI-only package boundary, see
[`docs/SOURCE_PACKAGE.md`](docs/SOURCE_PACKAGE.md). A short guided walkthrough is in
[`docs/FIRST_RUN.md`](docs/FIRST_RUN.md).

## Run the synthetic examples

The [current backend generator](https://github.com/Cyruskraad/Metabolic-FLIM/tree/main/src/SyntheticDataGenerator)
ships 16 paired synthetic fields with a mean target of 800 photons per pixel in each
channel. You can open these with the pinned Workbench. Select the folder containing
both `NADH` and `FAD`. For a freshly generated dataset, use its output directory in
place of `src/SyntheticDataGenerator/examples`.

| Scale | Dataset root in the current backend |
| --- | --- |
| Large field | `src/SyntheticDataGenerator/examples/LowRes_FLIM/Sample_Datasets` |
| High resolution | `src/SyntheticDataGenerator/examples/HighRes_FLIM/Sample_Datasets/P6_50P_00h` |

The Workbench loads fitted TIFFs. The optional simulated decay cubes stay in
`Reference`. The installation above pins the earlier release for reproducibility.
Use the same steps below with the appropriate dataset root for your checkout.

### Pinned release examples

1. In **Prepare → Dataset**, enter
   `src/SyntheticDataGenerator/examples/Synthetic_LargeFOV/RawData` (as an absolute
   path inside the backend repository) and press **Discover & Validate**. Do this
   before editing settings: a typed path is registered only by this button.
2. In **Essential settings**, set **Large_FOV segmentation** to **classical** for an
   installation check on a system without Cellpose, and choose an empty, writable
   output folder outside the example dataset. Press **Apply settings**.
3. Press **Review applied settings** to see the backend preflight, then **Continue to
   Run** and **Run Full Pipeline**. Open **Explore** after completion to inspect the
   artifacts and keep the generated `RunManifest.json`.

To exercise the high-resolution branch, start a separate run with
`src/SyntheticDataGenerator/examples/Synthetic_HighRes/RawData` and its
own output folder. The default high-resolution route needs the U-Net dependency, so
validating this dataset with default settings stops with a message asking for it.
First set, in **Essential settings**, the dataset root, the output folder and
**classical** high-resolution segmentation (a model-free check that returns
whole-cell masks only); for the U-Net instead, set its folder
(`segmentationDependencyDir`) in **Advanced settings** or **Capabilities**. Press
**Apply settings**, then **Discover & Validate** in **Dataset**, and continue as
above.
See the [backend example guide](https://github.com/Cyruskraad/Metabolic-FLIM/blob/ce38f006f2e57e676a737671ba93d932c14eeeb8/src/FLIM_Pipeline/README.md#synthetic-example-datasets) for the two pinned simulations.

## Expected data layout

```text
dataset-root/
  NADH/
    Sample_A/
      export_Events.tiff
      export_I_Sum.tiff
      ... fitting-output tokens required by the detected mode ...
  FAD/
    Sample_A/
      export_Events.tiff
      export_I_Sum.tiff
      ...
```

NADH and FAD sample labels must match. Required tokens and image-size compatibility
are validated by the CLI. Low versus high resolution is normally detected from
physical TIFF scale metadata; a scientific override must be made in configuration,
never inferred by the GUI.

## First-run workflow

The shell is organized as **Prepare**, **Run**, and **Explore**. Prepare Overview,
Dataset, Essential settings, and Review are navigable destinations rather than a
mandatory wizard.

1. In **Prepare → Overview**, choose **New analysis** to clear only in-memory run
   presentation and review state. It preserves the scientific draft and never deletes
   an output folder. Choose **Open completed run** only to inspect immutable canonical
   artifacts; it does not import or silently replace your editable settings.
2. In **Dataset**, enter the input root and press **Discover & Validate**. In
   **Essential settings**, edit the
   researcher-facing controls. **Advanced settings** is searchable and exposes the
   complete draft, including unknown leaves; tooltips use exact dotted CLI field paths.
3. Editing, changing context, or searching does not apply settings or restore defaults.
   **Apply settings** validates the entire unapplied draft with the CLI. **Review
   applied settings** is tied to
   that applied configuration and the selected dataset. Any later draft or dataset
   change makes the prior review stale.
4. Use **Review** to check the authoritative preflight summary, then **Continue to
   Run** and start it with **Run Full Pipeline**.
   Execution validates again through the CLI before scientific work begins.
5. **Run** shows the authoritative stage, sample progress, bounded log, and actions.
   Duplicate starts are blocked. Cancellation is cooperative at CLI safe checkpoints,
   not instantaneous; a partial cancelled run does not imply completed analysis.
6. In **Explore**, inspect one saved image and request comparison or the compact
   Cell, QC, Provenance, Artifacts, and Log drawers as needed. Raw preview is
   inspection-only. **Actions → Copy canonical table…** copies the exact CLI `.mat`
   artifact with its `RunManifest.json` sidecar. **Actions → Export single-cell
   table…** copies the run's `SingleCellTable.csv` (one row per cell, for R, Python,
   spreadsheets or table-based single-cell FLIM tools) with its data dictionary and
   manifest; it is available for runs from backend `bda7076` or later. The GUI never
   rebuilds display data into a new scientific export. When the backend recorded
   `mask_label` and `mask_path`, the Cell drawer shows those values for the selected
   cell. The path is relative to the original run folder; exporting the table does not
   copy the mask. An unavailable or ambiguous reference is shown as `Not recorded`,
   including for older runs without these columns.
   The **Provenance** drawer shows the segmentation method, adapter, version, fallback
   reason, and model details recorded for the selected sample or cell; hover over the
   table for complete long values. An empty or absent value is `Not recorded`, which
   does not establish that a fallback did or did not occur. Inspect saved masks and
   overlays, especially crowded boundaries and low-signal cells in Large_FOV data.
   Performance on simulated fields does not establish real-cell accuracy.

**Preview** and **Manual Segmentation** are intentionally read-only in this release.
They show the input NAD(P)H and FAD lifetime maps and canonical saved overlays; manual scientific editing
or a separate GUI segmentation path is unavailable.

Changing scientific configuration, the dataset, or the segmentation dependency folder
after loading results marks the displayed run as stale. Old canonical results remain
inspectable with a warning; saved-overlay actions, publication-figure generation, and
exports are blocked until a completed run is loaded or the pipeline is rerun.

## Results, units, and inference

- Lifetime inputs are validated by the CLI; result lifetime columns are reported in
  nanoseconds where specified by the backend schema.
- Physical dimensions carry the units recorded in their column names or backend
  documentation, commonly micrometres or square micrometres.
- Manders coefficients, redox/OMI indices, and network metrics retain the CLI names
  and definitions. The pinned backend reports ORR as the cell mean of pixelwise
  fitted NAD(P)H/FAD intensity. Historical results may contain both `ORR_0` and a
  bounded `ORR`. Check the run’s source revision before comparing those fields.
- Phasor G/S coordinates, cluster labels, embeddings, silhouette scores, and
  statistical results are loaded from saved CLI artifacts without recomputation.
- The experimental unit is a study-design decision. Cell rows are not automatically
  independent replicates; sample means represent an image/FOV and not necessarily a
  donor or animal. Review `config.stats.statisticalUnit`, the manifest, adjusted
  p-values, confidence intervals, and effect sizes before publication.

## Reproducibility and export

Every schema-3 run contains `RunManifest.json` with effective scientific config,
backend API version, executable-source SHA-256 fingerprint, environment, input
inventory, model provenance, lifecycle state, and an artifact index. Preserve the
manifest with exported artifacts. A cancelled or failed run is never accepted as a
completed previous run.

Saved-manifest configuration replay has one known backend limitation: the valid
`highRes.maxNucleusArea_px=Inf` setting is serialized as JSON `null` and loads as
`[]`. The GUI preserves the loaded manifest/configuration as supplied and does not
guess a scientific value. Editable Essential/Advanced drafts round-trip in memory, but
opening a completed run is artifact inspection, not a universally lossless import of
saved configuration.

Publication figures are generated by the CLI figure function from canonical grouped
data and canonical statistics. Figure raster/vector serialization is a presentation
operation; the underlying scientific values remain unchanged.

## Architecture

```text
GUI views
  -> GUI controllers and presentation adapters
  -> PipelineGateway (the only class that names CLI functions)
  -> FLIM_Pipeline public API
  -> canonical artifacts + RunManifest.json
```

Important boundaries:

- `PipelineLocator` discovers and negotiates a compatible external backend.
- `PipelineGateway` scopes paths around each call, rejects shadowed functions,
  serializes backend access, and restores the exact incoming path.
- `BatchRunService` is only a progress/log/cancellation hook adapter around
  `runFlimAnalysis`; it contains no scientific orchestration.
- `RunSession.bindLoadedRun` atomically replaces all backend-derived state so a second
  or previous-run load cannot retain stale optional artifacts.
- Result adapters format values for MATLAB controls but do not compute metrics.
- `CanonicalExportService` copies exact manifest-indexed artifacts and provenance.

The public backend contract and feature mapping are documented in
[`docs/BACKEND_API_CONTRACT.md`](docs/BACKEND_API_CONTRACT.md) and
[`docs/CAPABILITY_MATRIX.md`](docs/CAPABILITY_MATRIX.md).

## Failure handling

- Missing or incompatible pipeline: launch/setup fails with the expected API major.
- Missing required toolbox or model: shown in **Prepare → Capabilities**;
  authoritative preflight provides the final actionable error.
- Cellpose/Python or GPU unavailable: behavior follows the explicitly selected CLI
  fallback policy. The GUI never reports a fallback as the requested AI method.
- Malformed/empty/mismatched data: validation fails before a scientific run.
- No cells or no valid groups: optional artifacts are marked skipped, not fabricated.
- Permission-denied output: the backend error is logged and the session remains usable.
- Cancellation/interruption: manifest status is `cancelled`/`incomplete`; aggregate
  inference is not presented as completed.
- Corrupt or incompatible previous run: loading fails without replacing the current
  valid session. No partial fields from the rejected run are displayed; the error
  and rejected path are logged.

## Testing

After running setup, change MATLAB's current folder to the GUI clone. Run
the tests that need only the pinned backend and a MATLAB Desktop session.

```matlab
backendTests = runtests(fullfile('tests', 'testAuthoritativeBackendBoundary.m'));
setupTests = runtests(fullfile('tests', 'testSetupFlimGui.m'));
uiSuite = testsuite(fullfile('tests', 'testAppSmoke.m'));
uiSuite = uiSuite(contains({uiSuite.Name}, 'testAllNamedWorkspacesNavigateWithoutError'));
assert(~isempty(uiSuite), 'Expected the workspace launch test.');
uiTests = run(uiSuite);
results = [backendTests(:); setupTests(:); uiTests(:)];
assertSuccess(results);
assert(~any([results.Incomplete]), 'Expected all installation checks to run.');
```

The full suite uses `runtests('tests', 'IncludeSubfolders', true)`. Some tests
require the original study fixtures and a separately supplied U-Net. The GUI
repository contains the tests and omits those inputs. Review incomplete tests
as well as failures when interpreting a run.

## What the views show (1.1.0)

- **Preview** and **Manual Segmentation** show the selected sample's input NAD(P)H
  and FAD amplitude-weighted lifetime maps (`tau_Av_Amp`), unit-checked and converted
  to ns by the backend, with the colour range of `display.lifetimeRange_ns`. Per-channel
  photon-count (`Events`) and fitted-intensity (`I_Sum`) images are not displayed. The
  built-in segmenters receive the NAD(P)H `Events` image; that image is shown only in
  the backend's legacy overlays (`display.channelIntensityViews = true`), where it is
  titled as photon counts.
- **Explore → Results** and **Compare** show the backend's saved overlays: by default
  the NAD(P)H lifetime map inside the segmented cells with their outlines and, at high
  resolution, the cell, nucleus, cytoplasm and mitochondrial masks. Each sample's
  `<sample>_Overlay_display.json` records what an overlay shows, and the views open on
  the first overlay it lists (the lifetime figure); label masks and the ORR and OMI
  overlays remain selectable. Runs without the record keep the manifest order.
- **Explore → Statistics** shows, above the legacy cells-as-observations panel
  (`Statistical_Results.xlsx`), the backend's field- and dish-aware contrasts read from
  `AcquisitionAwareStatistics.csv`: field random-intercept model, ICC, design effect,
  Welch test on field medians, field-cluster bootstrap and, when
  `stats.acquisitionAware.dishPattern` is set, dish-level contrasts. Nothing is
  recomputed.
- **Explore**, **Spatial Metabolism** and **Publication Figure** omit the per-channel
  intensity and photon-count columns listed in the run manifest's `reporting` record
  unless that run set `stats.includeChannelIntensityEndpoints`; QC displays the
  backend's flag as `Flagged` or `Not flagged` and reports input availability. A
  false flag does not establish that all inputs were assessed for that cell. Availability describes the columns present in the run. The same limitation applies to qc_flagged in the exported CSV. The canonical `.mat`
  tables retain their columns; the single-cell CSV follows the backend reporting
  policy. Runs without the reporting record display as before.

## Verification scope

December 2026, MATLAB R2025b Update 4 on macOS (Apple M3 Max).

- GUI suite at `922c8be` with backend `bda7076` in `-batch` (45 files, 242 tests):
  220 passed, 0 failed, 22 skipped by assumption because they need the original
  study datasets, which are not distributed. Three files hung once when MATLAB's
  uifigure renderer stalled under `-batch` and passed in full on the retry;
  `testExploreWorkspace` does not finish inside one session for the same reason,
  and its 13 tests passed one at a time.
- Matched runs of the synthetic examples in the backend repository and of the real
  high-resolution example field, once with `runFlimAnalysis` in `-batch` and once
  through the visible Workbench (Prepare, Review, Run button, Explore, export, reopen)
  with the same settings and separate output folders (GUI `3b60fef` and later
  test-only changes; backend `6a7314d`, `df77a8d`, `6ed4ba4`, and in fresh-clone
  repeats on 6 December `4b46c45` and `4d7bea3`): every canonical MAT table,
  label mask, settings record, reporting record and JSON sidecar identical with zero
  tolerance (`isequaln`), workbooks equal cell for cell, exports byte-identical with
  their manifest sidecar, and reopened runs restored exactly.
- Single-cell export (GUI `922c8be`, backend `bda7076`): a matched run of the
  shipped Synthetic_LargeFOV example (model-free, QC and dish expression on) was
  identical in all 31 files, including `SingleCellTable.csv` and its dictionary, and
  **Actions → Export single-cell table…** copied the table, the dictionary and the
  manifest byte for byte (48 driver checks, 0 failed). See the backend repository and
  the manuscript's supplementary tables for the full record.
- Not exercised by gesture: the native save and folder dialogs (stubbed to fixed
  paths), and Manual Segmentation navigation (opened programmatically).
- The Workbench finds its backend through the `FLIM_GUI` `pipelineRoot` preference
  set by `setupFlimGui`. If that preference does not name a compatible backend, it
  falls back to sibling folders, which can be an older copy; run `setupFlimGui` with
  the backend you intend to use.

The September 2026 release check of 1.1.0-rc1 (backend `a64cd37`, R2025b Update 5)
is superseded by the above.

### Reviewing zone support

For a high-resolution run, select Spatial Metabolism → Zonal Metabolism.
The table includes the backend's perinuclear and peripheral pixel counts,
their overlap, cytoplasmic coverage and support flags when available.
Inspect these alongside the saved lifetimes. A pixel can belong to both
bands. Older files can include bounded zonal redox derivatives. They keep
their original names and values and are never mapped to the current ORR.

## Troubleshooting

- **Pipeline not found:** call `setupFlimGui('/absolute/path/to/FLIM_Pipeline')`.
- **API incompatible:** install a backend advertising API major 1; do not bypass the
  check by adding arbitrary pipeline folders to the path.
- **Function shadowed:** remove unrelated copies from the path. The gateway refuses a
  function that does not resolve beneath the selected backend.
- **AI dependency fails:** review **Prepare → Capabilities** and the backend log,
  then either repair the dependency or explicitly select an allowed classical
  method/fallback in Config.
- **Statistics absent:** check grouping, experimental unit, valid variables, and the
  artifact states/reasons in `RunManifest.json`.
- **Old results rejected:** schema-3 is the normal GUI contract. Use the CLI loader's
  explicit `AllowLegacy=true` only after independently trusting a schema-2 run.
- **A saved value differs after Open:** `highRes.maxNucleusArea_px=Inf` is currently
  serialized as JSON `null` and loads as `[]`. This is a disclosed backend replay
  limitation; inspect canonical artifacts and keep the editable draft separate.

## License, citation, and limitations

The GUI is MIT licensed; see `LICENSE`. Cite the versioned GUI and the separately
versioned CLI using `CITATION.cff`, plus the associated scientific publication when
available.

Limitations of version 1.1.0:

- Live segmentation preview and manual mask editing are disabled until the CLI exposes
  stable preview/edit APIs with provenance and equivalence tests.
- GUI-only robust/mixed-effects reanalysis is disabled. Configure statistics in the
  CLI and rerun the full workflow.
- Asynchronous workers are not used; MATLAB remains cooperative during long CLI calls,
  and cancellation occurs only at backend safe checkpoints.
- No private data, model, or external integration is redistributed by this source
  package.
- The backend manifest replay limitation for `highRes.maxNucleusArea_px=Inf` is
  described above; the GUI does not repair it.
- Some CLI-saved rasters retain light labels on white backgrounds or generic `data1`
  legends. The GUI preserves their canonical bytes; artifact equality does not certify
  publication-ready contrast or legends.

## Maintaining the GUI when the CLI changes

1. Change the CLI public API deliberately and update its semantic API/schema version.
2. Add or update CLI contract tests before implementation.
3. Update only `PipelineGateway` for renamed entry points/signatures.
4. Update explicit artifact/schema adapters; never add formulas to a view or callback.
5. Run low/high GUI-versus-CLI equivalence, loader, cancellation, path-restoration,
   export, full CLI, and full GUI tests.
6. Inspect the real app and outputs, then update the contract, capability matrix,
   README, version, and citation metadata.
