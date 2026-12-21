#include "btx_toggle_tracepoints.h"

void _thapi_start(void) { tracepoint(lttng_ust_toggle, start); }
void _thapi_stop(void) { tracepoint(lttng_ust_toggle, stop); }

static void __attribute__((constructor)) _thapi_init(void) { _thapi_stop(); }
