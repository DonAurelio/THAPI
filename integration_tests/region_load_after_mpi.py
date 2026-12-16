import region_early_mpi
import thapi

thapi.start()
thapi.stop()
region_early_mpi.mpi.MPI_Finalize()
