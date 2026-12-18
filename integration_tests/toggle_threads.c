#include <mpi.h>
#include <thapi.h>

int main(int argc, char *argv[]) {
  int provided;
  MPI_Init_thread(&argc, &argv, MPI_THREAD_MULTIPLE, &provided);
  thapi_start();
#pragma omp parallel num_threads(4)
  {
    int size;
    MPI_Comm_size(MPI_COMM_WORLD, &size);
  }
  thapi_stop();
#pragma omp parallel num_threads(4)
  {
    int size;
    MPI_Comm_size(MPI_COMM_WORLD, &size);
  }
  MPI_Finalize();
  return 0;
}
