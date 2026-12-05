#!/usr/bin/env python3
"""Check that Gitea RPM signing changed only the padded signature header."""
from __future__ import annotations

import hashlib
from pathlib import Path
import struct
import sys

HEADER = b"\x8e\xad\xe8\x01\0\0\0\0"


def content(path: Path) -> tuple[bytes, bytes]:
    with path.open("rb") as file:
        lead = file.read(96)
        magic, entries, data_size = struct.unpack(">8sII", file.read(16))
        if len(lead) != 96 or lead[:4] != b"\xed\xab\xee\xdb" or magic != HEADER:
            raise ValueError(f"Invalid RPM lead or signature header in {path}")
        signature_size = 16 + entries * 16 + data_size
        file.seek(96 + (signature_size + 7) // 8 * 8)
        if file.read(8) != HEADER:
            raise ValueError(f"Invalid RPM main header in {path}")
        file.seek(-8, 1)
        digest = hashlib.sha256()
        for block in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(block)
        return lead, digest.digest()


if __name__ == "__main__":
    if len(sys.argv) != 3 or content(Path(sys.argv[1])) != content(Path(sys.argv[2])):
        sys.exit("The registry changed the RPM lead, main header or payload.")
