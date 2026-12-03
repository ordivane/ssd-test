#!/usr/bin/env python3
"""Evict page cache on Windows by allocating anonymous memory and touching every page.

Usage: python evict.py 5      # touch 5 GB

The point is to force the OS to reclaim standby pages, which is what pushes a
memory-mapped model out of the cache. Hold the allocation until the process exits.

Result on the test machine: a 3B model at Q4_K_M dropped from 9.47 to 8.62 tok/s
generation (-9%). If your model is larger than the allocation, or the allocation
is smaller than your free RAM, the eviction will be incomplete.
"""
import ctypes
import sys
import time

GB = 1 << 30


def main() -> int:
    gb = int(sys.argv[1]) if len(sys.argv) > 1 else 5
    size = gb * GB
    buf = ctypes.create_string_buffer(size)
    # Touch one byte per 4 KiB page so the pages are actually committed.
    for offset in range(0, size, 4096):
        buf[offset] = b"\x01"
    print(f"committed and touched {gb} GB, holding. Ctrl+C to release.", flush=True)
    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        print("released")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
