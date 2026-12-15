#ifndef BTX_REGION_H
#define BTX_REGION_H

#include <dlfcn.h>

static void (*thapi_start_ptr)(void);
static void (*thapi_stop_ptr)(void);

static void __attribute__((constructor)) thapi_load(void) {
  void *lib = dlopen("libThapiRegion.so", RTLD_NOW);
  if (!lib)
    return;
  thapi_start_ptr = (void (*)(void))dlsym(lib, "thapi_start");
  thapi_stop_ptr = (void (*)(void))dlsym(lib, "thapi_stop");
}

static inline void thapi_start(void) {
  if (thapi_start_ptr)
    thapi_start_ptr();
}

static inline void thapi_stop(void) {
  if (thapi_stop_ptr)
    thapi_stop_ptr();
}

#endif
