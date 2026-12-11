"""Start and stop THAPI tracing from Python.

Use together with ``iprof --toggle-on``::

    import thapi

    thapi.start()
    ...  # region to trace
    thapi.stop()

    with thapi.region():
        ...  # region to trace

``iprof --toggle-on`` loads ``libThapi.so`` into the traced process, so
``thapi_start()`` and ``thapi_stop()`` are already available when this module
is imported. Without it (no ``iprof``, or ``iprof`` without ``--toggle-on``)
the functions are not found and every call below does nothing, so the same
script runs unchanged anywhere.

Toggling is per thread: each thread that should be traced has to call
``start()`` itself.
"""

import contextlib
import ctypes

__all__ = ["start", "stop", "region"]


def _bind():
    """Return (thapi_start, thapi_stop) if libThapi.so is loaded, else (None, None)."""
    try:
        lib = ctypes.CDLL(None)  # symbols of the libraries already loaded in this process
        lib.thapi_start.restype = None
        lib.thapi_stop.restype = None
        return lib.thapi_start, lib.thapi_stop
    except (OSError, AttributeError):
        return None, None


_start, _stop = _bind()


def start():
    """Start tracing in the calling thread."""
    if _start:
        _start()


def stop():
    """Stop tracing in the calling thread."""
    if _stop:
        _stop()


@contextlib.contextmanager
def region():
    """Trace the body of the ``with`` block in the calling thread."""
    start()
    try:
        yield
    finally:
        stop()
