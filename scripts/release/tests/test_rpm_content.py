"""Regression tests for Gitea's signature-only mutation of Fedora RPMs."""
import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location(
    "compare_rpm_content", Path(__file__).resolve().parents[1] / "compare-rpm-content.py"
)
assert SPEC and SPEC.loader
rpm = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rpm)


def fixture(signature: bytes, payload: bytes) -> bytes:
    lead = b"\xed\xab\xee\xdb" + bytes(92)
    header = struct.pack(">8sII", rpm.HEADER, 0, len(signature)) + signature
    padded_header = header + bytes((-len(header)) % 8)
    return lead + padded_header + rpm.HEADER + payload


class RpmContentTests(unittest.TestCase):
    def test_only_signature_and_alignment_may_change(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "reader.rpm"
            file.write_bytes(fixture(b"", b"untouched payload"))
            original = rpm.content(file)
            file.write_bytes(fixture(b"new signature", b"untouched payload"))
            self.assertEqual(original, rpm.content(file))
            file.write_bytes(fixture(b"new signature", b"changed payload"))
            self.assertNotEqual(original, rpm.content(file))

    def test_header_cannot_point_beyond_the_package(self):
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / "reader.rpm"
            file.write_bytes(fixture(b"signature", b"payload")[:119])
            with self.assertRaises(ValueError):
                rpm.content(file)
