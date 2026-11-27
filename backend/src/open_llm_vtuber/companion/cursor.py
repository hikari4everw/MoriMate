"""Read the macOS pointer in top-left global display points without an event tap."""
import ctypes
import sys
from functools import lru_cache


class Point(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]


@lru_cache(maxsize=1)
def _frameworks():
    cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
    cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    cg.CGEventCreate.argtypes = [ctypes.c_void_p]
    cg.CGEventCreate.restype = ctypes.c_void_p
    cg.CGEventGetLocation.argtypes = [ctypes.c_void_p]
    cg.CGEventGetLocation.restype = Point
    cf.CFRelease.argtypes = [ctypes.c_void_p]
    cf.CFRelease.restype = None
    return cg, cf


def cursor_location():
    if sys.platform != "darwin":
        return None
    cg, cf = _frameworks()
    event = cg.CGEventCreate(None)
    if event:
        try:
            point = cg.CGEventGetLocation(event)
            return point.x, point.y
        finally:
            cf.CFRelease(event)
