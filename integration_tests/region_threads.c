#include <mpi.h>
#include <pthread.h>

#include <thapi.h>

/* Regions are process-wide. The main thread turns tracing on, a worker thread
 * calls MPI_Comm_size inside the region, the main thread calls MPI_Comm_rank
 * and turns tracing off, and the worker calls MPI_Comm_size again outside the
 * region. Expected: one MPI_Comm_rank and one MPI_Comm_size traced. */

static pthread_barrier_t barrier;

static void *worker(void *arg) {
  (void)arg;
  int size;

  /* sync1: the main thread called thapi_start() */
  pthread_barrier_wait(&barrier);
  MPI_Comm_size(MPI_COMM_WORLD, &size);

  /* sync2: the main thread calls MPI_Comm_rank and thapi_stop() */
  pthread_barrier_wait(&barrier);
  /* sync3: the main thread called thapi_stop() */
  pthread_barrier_wait(&barrier);
  MPI_Comm_size(MPI_COMM_WORLD, &size);

  return NULL;
}

int main(int argc, char *argv[]) {
  int provided;
  MPI_Init_thread(&argc, &argv, MPI_THREAD_MULTIPLE, &provided);
  if (provided < MPI_THREAD_MULTIPLE)
    MPI_Abort(MPI_COMM_WORLD, 1);

  pthread_barrier_init(&barrier, NULL, 2);

  pthread_t thread;
  pthread_create(&thread, NULL, worker, NULL);

  thapi_start();
  pthread_barrier_wait(&barrier); /* sync1 */

  pthread_barrier_wait(&barrier); /* sync2 */
  int rank;
  MPI_Comm_rank(MPI_COMM_WORLD, &rank);
  thapi_stop();
  pthread_barrier_wait(&barrier); /* sync3 */

  pthread_join(thread, NULL);
  pthread_barrier_destroy(&barrier);

  MPI_Finalize();

  return 0;
}
