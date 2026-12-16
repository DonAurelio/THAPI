#include <mpi.h>
#include <stddef.h>

/* Must run before the thapi.h constructor, so it gets an explicit priority: lower numbers run
 * first and a constructor without one runs last. Without it the order would depend on the
 * compiler. */
static void __attribute__((constructor(101))) early_init(void) { MPI_Init(NULL, NULL); }
static void __attribute__((destructor)) early_fini(void) { MPI_Finalize(); }
