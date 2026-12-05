"""Retry and integrity checks on the two supplementary GitHub assets."""
import hashlib
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from publish_signed_rpm import ReleaseError, mirror


class SignedRpmMirrorTests(unittest.TestCase):
    tag = "v1.0.0-alpha.7"

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.rpm = Path(work.name) / "getbible-1.0.0-alpha.7-build.8-fedora44-x86_64-vdm-signed.rpm"
        self.rpm.write_bytes(b"signed RPM")
        self.sha = hashlib.sha256(self.rpm.read_bytes()).hexdigest()
        self.release = {"id": 1, "tag_name": self.tag, "draft": False, "immutable": False,
                        "upload_url": "https://uploads.github.com/example{?name,label}"}
        self.stored = {}
        self.client = Mock()
        self.client.assets.side_effect = lambda _: list(self.stored.values())
        self.client.call.side_effect = self.call

    def call(self, url, method="GET", raw=None):
        if method == "GET":
            return self.release
        self.assertEqual(method, "POST")
        self.assertNotIn(raw.name, self.stored)
        content = raw.read_bytes()
        self.stored[raw.name] = {"name": raw.name, "size": len(content), "state": "uploaded",
                                 "digest": "sha256:" + hashlib.sha256(content).hexdigest()}
        return self.stored[raw.name]

    def test_retries_complete_partial_publication_and_verify_existing_assets(self):
        mirror(self.client, self.tag, self.rpm, self.sha)
        checksum = self.rpm.name + ".sha256"
        del self.stored[checksum]
        mirror(self.client, self.tag, self.rpm, self.sha)
        self.release["immutable"] = True
        mirror(self.client, self.tag, self.rpm, self.sha)
        self.assertEqual(set(self.stored), {self.rpm.name, checksum})
        self.assertEqual(self.rpm.with_name(checksum).read_text(), f"{self.sha}  {self.rpm.name}\n")

    def test_checksum_conflict_blocks_upload_of_a_missing_rpm(self):
        mirror(self.client, self.tag, self.rpm, self.sha)
        del self.stored[self.rpm.name]
        self.stored[self.rpm.name + ".sha256"]["digest"] = "sha256:" + "0" * 64
        with self.assertRaises(ReleaseError):
            mirror(self.client, self.tag, self.rpm, self.sha)
        self.assertNotIn(self.rpm.name, self.stored)

    def test_tampering_and_immutable_release_are_rejected_before_upload(self):
        with self.assertRaisesRegex(ReleaseError, "attested"):
            mirror(self.client, self.tag, self.rpm, "0" * 64)
        self.release["immutable"] = True
        with self.assertRaisesRegex(ReleaseError, "immutable"):
            mirror(self.client, self.tag, self.rpm, self.sha)
        self.assertEqual(self.stored, {})
