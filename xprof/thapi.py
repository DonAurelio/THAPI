import contextlib
import ctypes

__all__ = ["start", "stop", "toggle"]

# Looks the symbols up in the running process: only found when iprof preloads libThapiToggle.so.
_lib = ctypes.CDLL(None)
start = getattr(_lib, "_thapi_start", lambda: None)
stop = getattr(_lib, "_thapi_stop", lambda: None)

@contextlib.contextmanager
def toggle():
    start()
    try:
        yield
    finally:
        stop()
