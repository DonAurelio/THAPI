#ifndef THAPI_H
#define THAPI_H

#include <dlfcn.h>
#include <stddef.h>

#ifndef RTLD_NOLOAD
#define RTLD_NOLOAD 0x00004
#endif

/* Only finds the library when iprof has preloaded it; it is never loaded here. */
static inline void _thapi_call(const char *name) {
  void *handle = dlopen("libThapiToggle.so", RTLD_LAZY | RTLD_NOLOAD);
  if (!handle)
    return;
  void (*fn)(void) = (void (*)(void))dlsym(handle, name);
  if (fn)
    fn();
  dlclose(handle);
}

static inline void thapi_start(void) { _thapi_call("_thapi_start"); }

static inline void thapi_stop(void) { _thapi_call("_thapi_stop"); }

#endif
