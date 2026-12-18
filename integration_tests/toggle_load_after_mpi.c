#include <mpi.h>
#include <stddef.h>
#include <thapi.h>

/* Priority 101 runs before constructors without one, such as the toggle library's. */
static void __attribute__((constructor(101))) early_init(void) { MPI_Init(NULL, NULL); }
static void __attribute__((destructor)) early_fini(void) { MPI_Finalize(); }

int main(void) {
  thapi_start();
  thapi_stop();
  return 0;
}
