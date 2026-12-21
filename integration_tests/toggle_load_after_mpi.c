#include <mpi.h>
#include <stddef.h>
#include <thapi.h>

/* An executable constructor runs after the preloaded toggle library's. */
static void __attribute__((constructor)) early_init(void) { MPI_Init(NULL, NULL); }
static void __attribute__((destructor)) early_fini(void) { MPI_Finalize(); }

int main(void) {
  thapi_start();
  thapi_stop();
  return 0;
}
