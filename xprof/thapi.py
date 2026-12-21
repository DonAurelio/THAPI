import contextlib
import ctypes

__all__ = ["start", "stop", "toggle"]

try:
    # Looks the symbols up in the running process: only found when iprof preloads libThapiToggle.so.
    _lib = ctypes.CDLL(None)
    _start = _lib._thapi_start
    _stop = _lib._thapi_stop
except AttributeError:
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
