import contextlib
import ctypes
import os

__all__ = ["start", "stop", "toggle"]

try:
    # Only finds the library when iprof has preloaded it; it is never loaded here.
    _lib = ctypes.CDLL("libThapiToggle.so", mode=os.RTLD_LAZY | os.RTLD_NOLOAD)
    _start = _lib._thapi_start
    _stop = _lib._thapi_stop
except (OSError, AttributeError):
    _start = _stop = None

def start():
    if _start:
        _start()

def stop():
    if _stop:
        _stop()

@contextlib.contextmanager
def toggle():
    start()
    try:
        yield
    finally:
        stop()
