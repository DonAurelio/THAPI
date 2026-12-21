import contextlib
import ctypes

__all__ = ["start", "stop", "toggle"]

# Found through LD_LIBRARY_PATH, which iprof sets; without it the calls do nothing.
try:
    _lib = ctypes.CDLL("libThapiToggle.so")
except OSError:
    _lib = None
start = getattr(_lib, "_thapi_start", lambda: None)
stop = getattr(_lib, "_thapi_stop", lambda: None)

@contextlib.contextmanager
def toggle():
    start()
    try:
        yield
    finally:
        stop()
