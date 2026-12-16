#!/usr/bin/env bats

setup_file() {
  export THAPI_INCFLAGS="-I$(pkg-config --variable=includedir thapi)"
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
