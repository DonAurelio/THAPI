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

# The tests below trace with hand-made LTTng sessions instead of iprof, to
# control what iprof always sets up. Session name ($1, MPI rank id in these
# tests) gets its own session daemon, with LTTNG_HOME set to
# ${BATS_TEST_TMPDIR}/lttng_home/$1, and writes its trace to
# ${BATS_TEST_TMPDIR}/lttng_home/$1/trace. $2 is context or no-context: whether
# events carry the vpid/vtid context. Prints the session's LTTNG_HOME, which
# the traced application and lttng_stop need to reach its session daemon, and
# babeltrace_thapi to find its trace.
#
# The body is a subshell with `set -e`: callers capture the output with $(...),
# where bats would otherwise not stop on a failing command.
lttng_start() (
  set -e
  local home=${BATS_TEST_TMPDIR}/lttng_home/$1
  local out=${home}/trace
  local context=$2

  # Store pipe's write end (fd 1) to fd 3 and point fd 1 (stdout) to
  # fd 2 (stderr).
  exec 3>&1 1>&2

  local hostname_so=${BATS_TEST_TMPDIR}/region_multi_host_gethostname.so
  if [ ! -f "${hostname_so}" ]; then
    cc -shared -fPIC ./integration_tests/region_multi_host_gethostname.c -o \
      "${hostname_so}"
  fi

  mkdir -p "${home}"
  # The session daemon takes the trace's hostname from gethostname() when
  # the session is created, and LTTng has no option to set it. Preloading
  # region_multi_host_gethostname.c overrides gethostname() in this daemon
  # to return the value of THAPI_FAKE_HOSTNAME when it is set.
  LTTNG_HOME="${home}" LD_PRELOAD="${hostname_so}" \
    THAPI_FAKE_HOSTNAME="host$1" lttng-sessiond --daemonize --quiet
  LTTNG_HOME="${home}" lttng create region_test -o "${out}"
  LTTNG_HOME="${home}" lttng enable-channel --userspace --blocking-timeout=inf \
    chan
  if [ "${context}" = context ]; then
    LTTNG_HOME="${home}" lttng add-context --userspace --channel=chan \
      -t vpid -t vtid
  fi
  LTTNG_HOME="${home}" lttng enable-event --userspace --channel=chan \
    'lttng_ust_mpi:*,lttng_ust_region:*'
  LTTNG_HOME="${home}" lttng start

  # echo lttng_home to pipe's write end.
  echo "${home}" >&3
)

# Stop and destroy the session of the LTTNG_HOME $1 printed by lttng_start.
lttng_stop() {
  LTTNG_HOME="$1" lttng stop
  LTTNG_HOME="$1" lttng destroy
}

# Kill the session daemons started by lttng_start, even if the test failed.
teardown() {
  for pid_file in "${BATS_TEST_TMPDIR}"/lttng_home/*/.lttng/lttng-sessiond.pid; do
    if [ -f "${pid_file}" ]; then
      kill "$(cat "${pid_file}")" || true
    fi
  done
}

# Environment preloading THAPI's MPI tracer into binary $1 (as tracer_mpi.sh
# does).
mpi_tracer_env() {
  local pkglibdir
  pkglibdir=$(pkg-config --variable=libdir thapi)/thapi
  echo LTTNG_UST_ALLOW_BLOCKING=1 \
    LTTNG_UST_MPI_LIBMPI="$(ldd "$1" | awk '/libmpi\.so/ {print $3; exit}')" \
    LD_LIBRARY_PATH="${pkglibdir}/mpi:${pkglibdir}/region:${LD_LIBRARY_PATH}" \
    LD_PRELOAD="${pkglibdir}/mpi/libmpi.so"
}

@test "region_multi_host" {
  # Each rank runs on its own fake host and must be matched against its own (hostname, vpid).
  # Expected: 2 hostnames, 2 processes, 2 MPI_Comm_rank calls (one per rank).
  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_multi_host.c -o region_multi_host

  home0=$(lttng_start 0 context)
  home1=$(lttng_start 1 context)

  local prog=(env $(mpi_tracer_env ./region_multi_host) ./region_multi_host)
  timeout 40s ${MPIRUN} -n 1 -env LTTNG_HOME "${home0}" "${prog[@]}" : \
    -n 1 -env LTTNG_HOME "${home1}" "${prog[@]}"

  lttng_stop "${home0}"
  lttng_stop "${home1}"

  run babeltrace_thapi tally --backends mpi "${home0}" "${home1}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "2 Hostnames | 2 Processes" ]]
  [ "$(count_calls MPI_Comm_rank <<<"$output")" -eq 2 ]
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
