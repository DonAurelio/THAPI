# iprof CLI: TODO

State: the new `iprof` command line (`iprof/`) runs on the old engine (`xprof/xprof.rb.in`) through `Iprof::ThapiExecutor`.
Anything the engine cannot do yet stops with exit code 2 and "not implemented yet (see TODO.MD)".

## Not implemented yet (exit 2)

- `--tracing-off`: run the program with no tracing.
- `--trace-list`: list saved traces.
- Several trace folders as targets, merged into one summary or timeline.
- `--tracing-backends` with different modes per backend (one mode for all works).
- `--sampling-on` with `--sampling-backends` (a selection or a period). Bare `--sampling-on` works.
- `--summary-mangled-names`.
- `--summary-off` with no `--timeline` and no `--trace-save-*` (nothing to do).
- Several `--trace-save-*` flags in one run.
- `--trace-save-*` that does not match the reports asked for:
  - a summary with `--trace-save-raw` or `--trace-save-interval`
  - a timeline with `--trace-save-raw` or `--trace-save-aggreg`, without a summary
- `--trace-save-*` on a saved trace (conversion between stages).
- A summary and `--timeline` together on a saved trace.

## Known problems

- `--timeline` on a saved aggregated trace fails with a raw `babeltrace_thapi` message and exit 125. It needs a clear error.
- The CLI notes and warnings are printed once per MPI rank. They should be printed by rank 0 only.
- The note "No trace saved. To analyze this run again, rerun with --trace-save-raw" suggests the wrong flag: a raw trace cannot give a summary yet. `--trace-save-aggreg` would work.
- Summary plus timeline was tested on one node only. Several hosts should work (`to_aggreg` takes the whole folder), but it is untested.
- `--summary-backends-levels` does not check that N is in a valid range.
- `--tracing-backends pytorch:minimal` and `pytorch:full` are accepted but change nothing: `enable_events_pytorch` has no modes.
- The default sampling period (100 ms) in the CLI is not checked against THAPI's own default.

## Old features with no new equivalent (removed)

- `-t`, `--trace`: pretty-print the trace. Planned as `--pretty[=FILE]`.
- `--metadata`: display the trace metadata.
- `--archive`, `--no-archive`: on-the-fly analysis for large runs.

## Tests

- The prototype tests are not in the repository yet and `make check` does not run them (step 1.10).
- `integration_tests/*.bats` still use the old flags. They fail until they are updated: left as is on purpose.

## Phase 2 (planned)

- Replace the global `OPTIONS` of `xprof.rb` with a `Config` object, then remove the old option parsing in `xprof.rb`.
