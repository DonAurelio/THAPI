#include "btx_toggle_tracepoints.h"

#ifndef LTTNG_UST_CONSTRUCTOR_PRIO
#error "LTTNG_UST_CONSTRUCTOR_PRIO is not defined."
#endif

#if LTTNG_UST_CONSTRUCTOR_PRIO >= 65535
#error "LTTNG_UST_CONSTRUCTOR_PRIO + 1 is not a valid constructor priority."
#endif

void _thapi_start(void) { tracepoint(lttng_ust_toggle, start); }

void _thapi_stop(void) { tracepoint(lttng_ust_toggle, stop); }

static void __attribute__((constructor(LTTNG_UST_CONSTRUCTOR_PRIO + 1))) _thapi_init(void) {
  _thapi_stop();
}
