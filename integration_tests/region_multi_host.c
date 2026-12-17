#include <mpi.h>
#include <thapi.h>

int main(int argc, char *argv[]) {
  int rank;
  MPI_Init(&argc, &argv);
  thapi_start();
  MPI_Comm_rank(MPI_COMM_WORLD, &rank);
  thapi_stop();
  MPI_Finalize();
  return 0;
}
