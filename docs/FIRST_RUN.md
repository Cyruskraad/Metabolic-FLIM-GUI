# First run: Prepare → Run → Explore

After [cloning both repositories and checking out the pinned CLI](../README.md#install-and-launch),
start MATLAB R2025b and run:

```matlab
addpath('/absolute/path/to/Metabolic-FLIM-GUI');
setupFlimGui('/absolute/path/to/Metabolic-FLIM/src/FLIM_Pipeline');
launchFlimGui();
```

1. In **Prepare → Overview**, choose **New analysis** for a new in-memory run state,
   or **Open completed run** to inspect a canonical completed result. New keeps the
   editable scientific draft and does not delete output folders. Open does not replace
   that draft.
2. In **Dataset**, enter the dataset root and press **Discover & Validate** before
   editing settings; a typed path is registered only by this button. (A
   high-resolution dataset with the default U-Net route cannot be validated until
   the dataset root and either **classical** segmentation (Essential settings) or
   the U-Net folder, `segmentationDependencyDir` (Advanced settings or
   Capabilities), are set and applied.) Edit the complete unapplied configuration in
   **Essential settings** or searchable **Advanced settings**. Search and navigation do
   not apply settings or reset defaults; Advanced tooltips identify exact CLI paths.
3. Press **Apply settings**, then **Review applied settings**. Apply uses CLI
   configuration validation; Review is tied to the applied draft and selected
   dataset. A draft or dataset change makes Review stale. Press **Continue to Run**;
   Run validates again through the CLI.
4. In **Run**, press **Run Full Pipeline** and follow the stage, count-based sample
   progress, and bounded log. Cancel
   is cooperative at CLI safe checkpoints, so it is not immediate and a cancelled run
   is not a completed analysis.
5. In **Explore**, inspect canonical artifacts. Request image comparison or the
   Cell/QC/Provenance/Artifacts/Log drawers as needed. Use **Actions → Copy canonical
   table…** for an exact artifact plus manifest sidecar, or **Actions → Export
   single-cell table…** for the run's one-row-per-cell CSV with its data dictionary.
   If recorded by the backend, the Cell drawer and exported table identify the mask
   label and its path relative to the original run folder. The export does not copy
   mask files. Older runs or unavailable associations show `Not recorded`.

## Visual orientation

![Prepare overview](images/prepare-overview.png)

![Run before Review](images/run-before-review.png)

![Explore empty state](images/explore-empty.png)

Cell rows are not automatically independent replicates: a sample mean represents an
image/FOV, not necessarily a donor or animal. Configure and interpret the statistical
unit in the CLI-backed draft accordingly.

## Boundary and limitation

The GUI is a runtime interface to a separately installed backend; it does not bundle
scientific code, datasets, models, or a Python environment. Raw preview is
inspection-only, manual scientific segmentation editing is unavailable, and the GUI
does not recompute mixed-effects or other statistics.

When the valid backend setting `highRes.maxNucleusArea_px=Inf` is saved, its JSON
manifest value is `null` and the backend loader returns `[]`. The GUI preserves that
canonical loaded value rather than guessing an infinity. In-memory editable drafts are
exact; opening a completed run is not a universally lossless configuration replay.
