#include "btx_region_tracepoints.h"

#ifndef LTTNG_UST_CONSTRUCTOR_PRIO
#error "LTTNG_UST_CONSTRUCTOR_PRIO is not defined."
#endif

#if LTTNG_UST_CONSTRUCTOR_PRIO >= 65535
#error "LTTNG_UST_CONSTRUCTOR_PRIO + 1 is not a valid constructor priority."
#endif

void thapi_start(void) { tracepoint(lttng_ust_region, start); }

void thapi_stop(void) { tracepoint(lttng_ust_region, stop); }

static void __attribute__((constructor(LTTNG_UST_CONSTRUCTOR_PRIO + 1))) thapi_init(void) {
  thapi_stop();
}
