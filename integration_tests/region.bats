#!/usr/bin/env bats

setup_file() {
  export THAPI_INCFLAGS="-I$(pkg-config --variable=includedir thapi)"
}

get_unique_jobid() {
  echo ${BATS_TEST_NAME}.${RANDOM}
}

# The first event of a process is the stop emitted when the library is loaded.
@test "region_api" {
  rm -rf region_traces 2>/dev/null

  cc ${THAPI_INCFLAGS} ./integration_tests/region_api.c -o region_api
  iprof --trace-output region_traces --no-analysis -- ./region_api

  events=$(babeltrace2 ./region_traces | grep -o 'lttng_ust_region:[a-z_]*' | tr '\n' ' ')
  [ "$events" = "lttng_ust_region:stop lttng_ust_region:start lttng_ust_region:stop " ]
}

# Without iprof (or with --no-region) the library is not found: no events, and
# the program runs.
@test "region_api_without_library" {
  cc ${THAPI_INCFLAGS} ./integration_tests/region_api.c -o region_api
  ./region_api

  rm -rf region_traces 2>/dev/null
  iprof --no-region --trace-output region_traces --no-analysis -- ./region_api
  [ "$(babeltrace2 ./region_traces | grep -c lttng_ust_region)" -eq 0 ]
}

# The library is loaded twice (dlopen, dlclose, dlopen): each load emits a stop.
@test "region_dlopen" {
  rm -rf region_traces 2>/dev/null

  cc ./integration_tests/region_dlopen.c -o region_dlopen -ldl
  iprof --trace-output region_traces --no-analysis -- ./region_dlopen

  [ "$(babeltrace2 ./region_traces | grep -c lttng_ust_region:start)" -eq 2 ]
  [ "$(babeltrace2 ./region_traces | grep -c lttng_ust_region:stop)" -eq 4 ]
}

# Run region_mpi variant $2 on $1 ranks with iprof ($3: extra iprof options).
# iprof prints the tally to stdout.
iprof_region_mpi() {
  rm -rf region_traces 2>/dev/null

  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_mpi.c -o region_mpi

  THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n $1 iprof $3 --trace-output region_traces -- ./region_mpi $2
}

# Count the tally of calls of API function $1, or of all functions with `Total`:
# the 4th `|`-separated column of that row (see general.bats `default_summary`).
count_calls() {
  awk -F'|' -v name="$1" '{n = $1; gsub(/ /, "", n)} n == name {c = int($4)} END {print c + 0}'
}

# Count the processes that emitted traced API calls: the `Processes` field of
# the header of the tally.
count_processes() {
  grep -oP '\d+(?= Processes)' || echo 0
}

@test "region_mpi_np_1" {
  [ "$(iprof_region_mpi 1 0 | count_calls Total)" -eq 2 ]
  [ "$(iprof_region_mpi 1 1 | count_calls Total)" -eq 1 ]
  [ "$(iprof_region_mpi 1 2 | count_calls Total)" -eq 0 ]
}

@test "region_mpi_np_2" {
  [ "$(iprof_region_mpi 2 0 | count_processes)" -eq 2 ]
  [ "$(iprof_region_mpi 2 1 | count_processes)" -eq 1 ]
  [ "$(iprof_region_mpi 2 2 | count_processes)" -eq 0 ]
}

# An application that never loads the library is traced in full, also with the
# region feature on (the default); --no-region traces in full too.
@test "region_mpi_without_calls" {
  [ "$(iprof_region_mpi 1 2 --no-region | count_calls Total)" -gt 0 ]
}

# The region filter consumes the lttng_ust_region events: the raw trace has
# them, the interval trace has none of them, while the MPI calls inside the
# region are kept.
@test "region_events_consumed" {
  rm -rf region_traces region_interval 2>/dev/null

  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_mpi.c -o region_mpi
  THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) timeout 40s \
    ${MPIRUN} -n 1 iprof --no-analysis --trace-output region_traces -- ./region_mpi 0

  run babeltrace_thapi trace --no-region ./region_traces
  [ "$status" -eq 0 ]
  [[ "$output" == *lttng_ust_region:start* ]]
  [[ "$output" == *lttng_ust_region:stop* ]]

  babeltrace_thapi to_interval --output region_interval -- ./region_traces
  run babeltrace2 ./region_interval/trace
  [ "$status" -eq 0 ]
  [[ "$output" == *MPI_Comm_rank* ]]
  [[ "$output" != *lttng_ust_region:* ]]
}

# Regions are process-wide: a worker thread is traced inside the region, not
# outside it, without calling thapi_start() itself.
@test "region_threads" {
  rm -rf region_traces 2>/dev/null

  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_threads.c \
    -o region_threads -pthread

  iprof_summary=$(THAPI_SYNC_DAEMON=fs THAPI_JOBID=$(get_unique_jobid) \
    timeout 40s ${MPIRUN} -n 1 iprof --trace-output region_traces \
    -- ./region_threads)

  [ "$(count_calls MPI_Comm_rank <<<"$iprof_summary")" -eq 1 ]
  [ "$(count_calls MPI_Comm_size <<<"$iprof_summary")" -eq 1 ]
}

# Python: importing thapi arms the process, start()/stop() and region() delimit
# the regions, and --no-region leaves a script that imports thapi running.
@test "region_python" {
  command -v python3 >/dev/null || skip "python3 not found"
  rm -rf region_traces 2>/dev/null

  # iprof does not set PYTHONPATH; the thapi module (or the user) does.
  export PYTHONPATH=$(pkg-config --variable=prefix thapi)/share/thapi/python:${PYTHONPATH}

  cat > region_py_api.py <<'PY'
import thapi
thapi.start()
thapi.stop()
with thapi.region():
    pass
PY
  iprof --trace-output region_traces --no-analysis -- python3 region_py_api.py
  events=$(babeltrace2 ./region_traces | grep -o 'lttng_ust_region:[a-z_]*' | tr '\n' ' ')
  [ "$events" = "lttng_ust_region:stop lttng_ust_region:start lttng_ust_region:stop lttng_ust_region:start lttng_ust_region:stop " ]

  rm -rf region_traces 2>/dev/null
  iprof --no-region --trace-output region_traces --no-analysis -- python3 region_py_api.py
  [ "$(babeltrace2 ./region_traces | grep -c lttng_ust_region)" -eq 0 ]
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

# Each rank must be matched against its own hostname, not the hostname of the
# last thapi_start() seen. Fake a two-host run: each rank registers with its own
# session daemon, which records its own hostname (see lttng_start).
@test "region_multi_host" {
  mpicc ${THAPI_INCFLAGS} ./integration_tests/region_multi_host.c -o \
    region_multi_host

  home0=$(lttng_start 0 context)
  home1=$(lttng_start 1 context)

  # We launch two programs below and each registers with the session daemon based
  # on its own LTTNG_HOME (set using -env).
  local prog=(env $(mpi_tracer_env ./region_multi_host) ./region_multi_host)
  timeout 40s ${MPIRUN} -n 1 -env LTTNG_HOME "${home0}" "${prog[@]}" : \
    -n 1 -env LTTNG_HOME "${home1}" "${prog[@]}"

  lttng_stop "${home0}"
  lttng_stop "${home1}"

  run babeltrace_thapi tally --backends mpi "${home0}" "${home1}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "2 Hostnames | 2 Processes" ]]
  # Both ranks called thapi_start() before MPI_Comm_rank.
  [ "$(count_calls MPI_Comm_rank <<<"$output")" -eq 2 ]
}

# Events without a vpid in their common context cannot be attributed to a
# process: the region filter must let them through, not crash.
@test "region_events_without_vpid" {
  mpicc ./integration_tests/mpi_helloworld.c -o mpi_helloworld

  home=$(lttng_start 0 no-context)
  env LTTNG_HOME="${home}" $(mpi_tracer_env ./mpi_helloworld) ./mpi_helloworld
  lttng_stop "${home}"

  # We use `trace` here instead of `tally` as `tally` won't show any counted MPI
  # API calls due to the lack of context (vpid and vtid). Without context, the MPI
  # interval filter can't match entry/exit events.
  run babeltrace_thapi trace "${home}"
  [ "$status" -eq 0 ]
  [[ "$output" == *lttng_ust_mpi:MPI_Init_entry* ]]
}
