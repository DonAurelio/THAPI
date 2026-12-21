#!/usr/bin/env bats

setup_file() {
  export THAPI_INCFLAGS="-I$(pkg-config --variable=includedir thapi)"
}

get_unique_jobid() {
  echo ${BATS_TEST_NAME}.${RANDOM}
}

# Count the calls of API function $1 in the tally: the 4th `|`-separated column of its row.
count_calls() {
  awk -F'|' -v name="$1" '{n = $1; gsub(/ /, "", n)} n == name {c = int($4)} END {print c + 0}'
}

count_processes() {
  grep -oP '\d+(?= Processes)' || echo 0
}

iprof_toggle_mpi() {
  rm -rf toggle_traces 2>/dev/null

  mpicc ${THAPI_INCFLAGS} ./integration_tests/toggle_mpi.c -o toggle_mpi || return 1

  THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n $1 iprof $3 --trace-output toggle_traces -- ./toggle_mpi $2
}

@test "toggle_api" {
  rm -rf toggle_traces 2>/dev/null

  cc ${THAPI_INCFLAGS} ./integration_tests/toggle_api.c -o toggle_api
  iprof --toggle --trace-output toggle_traces --no-analysis -- ./toggle_api

  raw=$(babeltrace2 ./toggle_traces)

  # Exactly three toggle events: the constructor stop, then the program's start and stop.
  toggle_events=$(echo "${raw}" | grep -o 'lttng_ust_toggle:[a-z_]*' | tr '\n' ' ')
  [ "$(echo "${toggle_events}" | wc -w)" -eq 3 ]

  # In that order: the preloaded library's constructor emits the first event, a stop, when the process starts.
  [ "${toggle_events}" = "lttng_ust_toggle:stop lttng_ust_toggle:start lttng_ust_toggle:stop " ]

  # That stop is also the first event of the whole raw trace, before any other event.
  [[ "$(echo "${raw}" | head -n 1)" == *lttng_ust_toggle:stop* ]]
}

@test "toggle_mpi_np_1" {
  # Variant 0: start comes first, so MPI_Comm_rank and MPI_Comm_size are traced.
  tally=$(iprof_toggle_mpi 1 0 --toggle)
  [ "$(echo "${tally}" | count_calls Total)" -eq 2 ]
  # Variant 1: rank 0 starts after MPI_Comm_rank, so only MPI_Comm_size is traced.
  tally=$(iprof_toggle_mpi 1 1 --toggle)
  [ "$(echo "${tally}" | count_calls Total)" -eq 1 ]
  # Variant 2: no start is ever called, so nothing is traced.
  tally=$(iprof_toggle_mpi 1 2 --toggle)
  [ "$(echo "${tally}" | count_calls Total)" -eq 0 ]
  # Control: the same variant without --toggle traces MPI_Init, so the 0 above comes from the toggle.
  tally=$(iprof_toggle_mpi 1 2)
  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 1 ]
}

@test "toggle_mpi_np_2" {
  # Variant 0: both ranks call start first, so each rank traces MPI_Comm_rank and MPI_Comm_size.
  # Expected: 2 processes, 4 calls (2 per rank).
  tally=$(iprof_toggle_mpi 2 0 --toggle)
  [ "$(echo "${tally}" | count_processes)" -eq 2 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 4 ]

  # Variant 1: only rank 0 calls start, after MPI_Comm_rank, so only its MPI_Comm_size is traced.
  # Rank 1 never calls start, so none of its calls are traced.
  # Expected: 1 process, 1 call.
  tally=$(iprof_toggle_mpi 2 1 --toggle)
  [ "$(echo "${tally}" | count_processes)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 1 ]

  # Variant 2: no rank calls start, so nothing is traced.
  # Expected: 0 processes, 0 calls.
  tally=$(iprof_toggle_mpi 2 2 --toggle)
  [ "$(echo "${tally}" | count_processes)" -eq 0 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 0 ]
  # Control: the same variant without --toggle traces MPI_Init on both ranks, so the 0 above
  # comes from the toggle.
  tally=$(iprof_toggle_mpi 2 2)
  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 2 ]
}

@test "toggle_mpi_without_library" {
  # Without --toggle the library is not in LD_PRELOAD: start and stop do nothing and every
  # call is traced.
  # Expected: 4 calls, 1 each of MPI_Init, MPI_Comm_rank, MPI_Comm_size and MPI_Finalize.
  tally=$(iprof_toggle_mpi 1 0)
  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Comm_rank)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Comm_size)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Finalize)" -eq 1 ]
}

@test "toggle_threads" {
  # start and stop apply to the whole process: threads that never call them are traced inside
  # start and stop and not after stop.
  # Expected: 4 MPI_Comm_size calls, one per thread between start and stop (the 4 after stop are dropped).
  rm -rf toggle_traces 2>/dev/null
  mpicc ${THAPI_INCFLAGS} -fopenmp ./integration_tests/toggle_threads.c -o toggle_threads

  tally=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --toggle --trace-output toggle_traces -- ./toggle_threads)

  [ "$(echo "${tally}" | count_calls MPI_Comm_size)" -eq 4 ]
}

# Calls made by an executable constructor, such as the early MPI_Init below, run after the preloaded
# library's constructor emitted the first stop, so they are outside the window and dropped.
# The MPI_Finalize after the last stop is dropped too.
@test "toggle_load_after_mpi" {
  rm -rf toggle_traces 2>/dev/null
  mpicc ${THAPI_INCFLAGS} ./integration_tests/toggle_load_after_mpi.c -o toggle_load_after_mpi

  tally=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --toggle --trace-output toggle_traces -- ./toggle_load_after_mpi)

  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 0 ]
  [ "$(echo "${tally}" | count_calls MPI_Finalize)" -eq 0 ]
}

count_empty_streams() {
  find "$1" -type f -name 'stream*' -empty | wc -l
}

@test "toggle_no_empty_streams" {
  # No event in the window: aggreg gets no event. Without prune it saves trace/stream (interval_aggreg)
  # and trace/stream-0 (interval) with 0 bytes, and the tally of the same run segfaults on them.
  # Expected: iprof succeeds, no empty stream is saved, and the replay succeeds with nothing to show.
  iprof_toggle_mpi 1 2 "--toggle --analysis-output toggle_tally.txt"
  [ "$(count_empty_streams toggle_traces)" -eq 0 ]
  replay=$(iprof -r toggle_traces)
  [ "$(echo "${replay}" | count_calls Total)" -eq 0 ]

  # Events in the window: trace/stream (interval_aggreg) holds the 2 aggreg:host events. Without prune,
  # trace/stream-0 (interval) and trace-0/stream (interval) are saved with 0 bytes: no lttng:device_name
  # or lttng_ust_thapi:metadata event came through. The tally does not crash, one stream has data.
  # Expected: iprof succeeds, no empty stream is saved, and the tally and the replay show the 2 calls.
  iprof_toggle_mpi 1 0 "--toggle --analysis-output toggle_tally.txt"
  [ "$(count_empty_streams toggle_traces)" -eq 0 ]
  [ "$(count_calls Total < toggle_tally.txt)" -eq 2 ]
  replay=$(iprof -r toggle_traces)
  [ "$(echo "${replay}" | count_calls Total)" -eq 2 ]
}
