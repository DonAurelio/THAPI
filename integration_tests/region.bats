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

iprof_region_mpi() {
  rm -rf region_traces 2>/dev/null

  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_mpi.c -o region_mpi

  THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n $1 iprof $3 --trace-output region_traces -- ./region_mpi $2
}

@test "region_api" {
  rm -rf region_traces 2>/dev/null

  cc ${THAPI_INCFLAGS} ./integration_tests/region_api.c -o region_api
  iprof --trace-output region_traces --no-analysis -- ./region_api

  raw=$(babeltrace2 ./region_traces)

  # Exactly three region events: the constructor stop, then the program's start and stop.
  region_events=$(echo "${raw}" | grep -o 'lttng_ust_region:[a-z_]*' | tr '\n' ' ')
  [ "$(echo "${region_events}" | wc -w)" -eq 3 ]

  # In that order: the library constructor emits the first event, a stop, when thapi.h loads it.
  [ "${region_events}" = "lttng_ust_region:stop lttng_ust_region:start lttng_ust_region:stop " ]

  # That stop is also the first event of the whole raw trace, before any other event.
  [[ "$(echo "${raw}" | head -n 1)" == *lttng_ust_region:stop* ]]
}

@test "region_mpi_np_1" {
  # Variant 0: start comes first, so MPI_Comm_rank and MPI_Comm_size are traced.
  [ "$(iprof_region_mpi 1 0 | count_calls Total)" -eq 2 ]
  # Variant 1: rank 0 starts after MPI_Comm_rank, so only MPI_Comm_size is traced.
  [ "$(iprof_region_mpi 1 1 | count_calls Total)" -eq 1 ]
  # Variant 2: no start is ever called, so nothing is traced.
  [ "$(iprof_region_mpi 1 2 | count_calls Total)" -eq 0 ]
}

@test "region_mpi_np_2" {
  # Variant 0: both ranks call start first, so each rank traces MPI_Comm_rank and MPI_Comm_size.
  # Expected: 2 processes, 4 calls (2 per rank).
  tally=$(iprof_region_mpi 2 0)
  [ "$(echo "${tally}" | count_processes)" -eq 2 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 4 ]

  # Variant 1: only rank 0 calls start, after MPI_Comm_rank, so only its MPI_Comm_size is traced.
  # Rank 1 never calls start, so none of its calls are traced.
  # Expected: 1 process, 1 call.
  tally=$(iprof_region_mpi 2 1)
  [ "$(echo "${tally}" | count_processes)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 1 ]

  # Variant 2: no rank calls start, so nothing is traced.
  # Expected: 0 processes, 0 calls.
  tally=$(iprof_region_mpi 2 2)
  [ "$(echo "${tally}" | count_processes)" -eq 0 ]
  [ "$(echo "${tally}" | count_calls Total)" -eq 0 ]
}

@test "region_mpi_without_library" {
  # --no-region keeps the library out of LD_LIBRARY_PATH: start and stop do nothing and every
  # call is traced.
  # Expected: 4 calls, 1 each of MPI_Init, MPI_Comm_rank, MPI_Comm_size and MPI_Finalize.
  tally=$(iprof_region_mpi 1 0 --no-region)
  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Comm_rank)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Comm_size)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Finalize)" -eq 1 ]
}

@test "region_threads" {
  # start and stop apply to the whole process: threads that never call them are traced inside
  # the region and not after stop.
  # Expected: 4 MPI_Comm_size calls, one per thread inside the region (the 4 after stop are dropped).
  rm -rf region_traces 2>/dev/null
  mpicc ${THAPI_INCFLAGS} -fopenmp ./integration_tests/region_threads.c -o region_threads

  tally=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --trace-output region_traces -- ./region_threads)

  [ "$(echo "${tally}" | count_calls MPI_Comm_size)" -eq 4 ]
}

# KNOWN LIMITATION, NOT SUPPORTED: a traced call made before the region library is loaded is kept.
# A process that has not seen a stop yet is traced in full, so MPI_Init below is traced although
# it is outside any region. These tests pin the current behaviour. When the limitation is fixed
# (such calls are dropped) they must fail: then update them to expect MPI_Init == 0.
# MPI_Init runs before the thapi.h constructor loads the library; the MPI_Finalize after the last
# stop is dropped.
@test "region_load_after_mpi" {
  rm -rf region_traces 2>/dev/null
  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_load_after_mpi.c -o region_load_after_mpi

  tally=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --trace-output region_traces -- ./region_load_after_mpi)

  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Finalize)" -eq 0 ]
}

# KNOWN LIMITATION, NOT SUPPORTED: same as above with Python, where `import thapi` can come after
# any traced call. When fixed this test must fail: expect MPI_Init == 0.
@test "region_python_load_after_mpi" {
  rm -rf region_traces 2>/dev/null
  export PYTHONPATH=$(pkg-config --variable=prefix thapi)/share/thapi/python:./integration_tests:${PYTHONPATH}

  tally=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --trace-output region_traces -- python3 ./integration_tests/region_load_after_mpi.py)

  [ "$(echo "${tally}" | count_calls MPI_Init)" -eq 1 ]
  [ "$(echo "${tally}" | count_calls MPI_Finalize)" -eq 0 ]
}
