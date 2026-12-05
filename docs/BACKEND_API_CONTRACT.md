# GUI–CLI backend API and schema contract

## Compatibility

- GUI version: 1.1.0-rc2
- Required backend API major: 1
- Current backend API: 1.0.0
- Current manifest schema: 3
- Readable manifest schemas: 2 and 3; schema 2 requires explicit legacy opt-in and is
  not opened through the normal GUI previous-run workflow.
- Current in-memory run-result schema: 1

The backend advertises these values through `getFlimPipelineCapabilities`. Startup
fails on an incompatible API major. Capability discovery also provides the backend's
authoritative dependency record.

## Public entry points

| Function | Contract |
|---|---|
| `getFlimPipelineCapabilities()` | Data-only API/schema/features/dependencies record. |
| `getDefaultConfig()` | Complete scientific defaults. The GUI form originates here. |
| `validateConfiguration(config)` | Authoritative config validation. |
| `preflightFlimAnalysis(datasetRoot, config)` | Read-only discovery, scale/mode, token, lifetime-unit, input, dependency, model, environment, and effective-config validation. It must not create output. |
| `runFlimAnalysis(datasetRoot, config, Hooks=...)` | Authoritative complete workflow. Hooks are presentation-only progress, log, and cooperative cancellation callbacks. |
| `loadFlimRun(outputRoot, options)` | Manifest/schema/lifecycle/path/artifact validation and canonical MAT loading. |

Only `PipelineGateway` may name these or lower-level CLI functions. The gateway adds
the selected backend only for the duration of one call, verifies the resolved file is
beneath that root, blocks overlapping calls, and restores the exact incoming path.

## Hook schemas

Progress callback events contain versioned data including `phase`, `current`, `total`,
`fraction`, `message`, and optional `details.sampleLabel`. The GUI preserves the
authoritative count-valued `current`/`total` presentation and labels its gauge with
percentages only; it does not change hook data or scientific work. Log callback events
contain `level`, `identifier`, and `message`. Callback failures produce warnings but
cannot change the scientific workflow. Cancellation callbacks receive a checkpoint with
`name` and completed sample labels and must return one logical scalar.

Cancellation is checked only at safe boundaries. Partial runs save only fully completed
raw tables, never grouped statistics or optional aggregate analyses. Their manifest
status is `cancelled` and completion state is `partial`.

## Run result and manifest

For a completed run, the GUI immediately calls `loadFlimRun`; scientific tables shown
in the GUI are reloaded from disk rather than trusted from transient workspace state.
Canonical result fields include, as applicable: `mainTable`, `cellNetworkTable`,
`imageToCellMap`, `groupAssignments`, `groupedTable`, `meanGroupedTable`,
`statsResults`, `qcSummary`, `phasorCoordinates`, `clusterAssignments`,
`metricModules`, and `classificationReport`.

Manifest schema 3 records lifecycle, effective config, mode, API version, Git commit
when available, executable-source SHA-256 and file count, MATLAB/toolboxes, input-file
inventory/hashes, segmentation-model provenance, and an artifact index. Every artifact
entry declares `id`, relative `file`, `variable`, `required`, `state`, `reason`,
presentation `kind`, and an optional exact `sampleLabel`. Nested sample overlays are
indexed by the CLI; GUI views never infer them by scanning output folders.
Completed paths must remain under the run root and declared MAT variables must exist.

## GUI-only presentation and navigation contract

This release changes GUI presentation state only. Backend API remains major `1` and
current `1.0.0`; manifest schema remains `3`.

- The guided shell exposes **Prepare**, **Run**, and **Explore**. Logical workspace
  aliases remain valid for compatibility. `App.getTab(name)` still resolves those logical
  names and navigates to them, but intentionally returns a stable `uipanel`, not a
  `uitab`.
- Workspace views are lazy-built once and reused. Inactive views defer presentation
  writes only; they neither cache nor perform scientific computation. Interaction tests
  select visible phase and context controls rather than a retired native tab selection.
- The GUI starts with the complete exact CLI default configuration as its editable draft.
  Essential and Advanced are alternate views of that full draft; Advanced search and
  navigation do not apply settings or restore defaults. Unknown leaves remain preserved.
- Apply validates the complete draft through `validateConfiguration`. Review records the
  applied configuration with the validated dataset/preflight. Run invokes authoritative
  execution, which validates again. The GUI does not add a second validation rule.
- New analysis clears in-memory run presentation without deleting output folders and
  preserves the editable scientific draft. Opening a completed run binds immutable
  canonical artifacts for inspection without replacing that draft.

Discrete identifiers, schemas, strings, booleans, modes, file names, and row/column
names compare exactly. Floating-point comparisons use explicit test tolerances; the GUI
does not round stored values. Segmentation comparison uses masks/object identity where
ordering is not scientifically meaningful.

## Change procedure

Backward-compatible fields may be added within API major 1, but capability and contract
tests must be updated. Breaking signatures/semantics require a new API major. Artifact
layout changes require a new manifest schema and loader migration. Views must never
compensate by recomputing a missing metric.
