#!/usr/bin/env python3
#ddev-generated
"""Apache RewriteMap: verify the connection peer using Docker's router DNS."""
import socket
import sys

for line in sys.stdin:
    peer = line.rstrip("\n")
    try:
        trusted = any(
            result[4][0] == peer
            for result in socket.getaddrinfo("ddev-router", None, type=socket.SOCK_STREAM)
        )
    except OSError:
        trusted = False
    print("yes" if trusted else "no", flush=True)
