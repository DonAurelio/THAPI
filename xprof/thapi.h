#ifndef THAPI_H
#define THAPI_H

#include <dlfcn.h>

static void (*_thapi_start_ptr)(void);
static void (*_thapi_stop_ptr)(void);

/* Found through LD_LIBRARY_PATH, which iprof sets; without it the calls do nothing. */
static void __attribute__((constructor)) _thapi_load(void) {
  void *lib = dlopen("libThapiToggle.so", RTLD_NOW);
  if (!lib)
    return;
  _thapi_start_ptr = (void (*)(void))dlsym(lib, "_thapi_start");
  _thapi_stop_ptr = (void (*)(void))dlsym(lib, "_thapi_stop");
}

static inline void thapi_start(void) {
  if (_thapi_start_ptr)
    _thapi_start_ptr();
}

static inline void thapi_stop(void) {
  if (_thapi_stop_ptr)
    _thapi_stop_ptr();
}

#endif
