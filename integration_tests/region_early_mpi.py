import ctypes

mpi = ctypes.CDLL("libmpi.so")
mpi.MPI_Init(None, None)
