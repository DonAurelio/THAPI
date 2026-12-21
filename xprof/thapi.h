#ifndef THAPI_H
#define THAPI_H

#include <dlfcn.h>

#ifndef RTLD_DEFAULT
#define RTLD_DEFAULT ((void *)0)
#endif

/* Looks the symbol up in the running process: only found when iprof preloads libThapiToggle.so. */
static inline void _thapi_call(const char *name) {
  void (*fn)(void) = (void (*)(void))dlsym(RTLD_DEFAULT, name);
  if (fn)
    fn();
}

static inline void thapi_start(void) { _thapi_call("_thapi_start"); }

static inline void thapi_stop(void) { _thapi_call("_thapi_stop"); }

#endif
