import contextlib
import ctypes

__all__ = ["start", "stop", "region"]

try:
    _lib = ctypes.CDLL("libThapiRegion.so")
    _start = _lib.thapi_start
    _stop = _lib.thapi_stop
except (OSError, AttributeError):
    _start = _stop = None


def start():
    if _start:
        _start()


def stop():
    if _stop:
        _stop()


@contextlib.contextmanager
def region():
    start()
    try:
        yield
    finally:
        stop()
