#!/usr/bin/env python3
"""Attach the verified VDM-signed Fedora RPM and its checksum to a GitHub release."""
import argparse
import os
from pathlib import Path
import re
import sys
from urllib.parse import quote

from publish import GitHub, ReleaseError, digest, verify_remote_asset, version_key


def mirror(client, tag: str, rpm: Path, expected_sha: str) -> None:
    version = tag.removeprefix("v")
    version_key(version)
    name_pattern = rf"getbible-{re.escape(version)}-build\.[1-9]\d*-fedora44-x86_64-vdm-signed\.rpm"
    if tag != "v" + version or not re.fullmatch(name_pattern, rpm.name):
        raise ReleaseError("Signed RPM filename must match the release tag")
    if digest(rpm) != expected_sha:
        raise ReleaseError("Downloaded RPM differs from the attested VDM package")
    checksum = rpm.with_name(rpm.name + ".sha256")
    checksum.write_text(f"{expected_sha}  {rpm.name}\n", encoding="ascii")
    release = client.call("/releases/tags/" + quote(tag, safe=""))
    if not release or release["draft"] or release["tag_name"] != tag:
        raise ReleaseError(f"Expected a published GitHub release for {tag}")

    assets = {path.name: path for path in (rpm, checksum)}
    missing = dict(assets)
    for remote in client.assets(release["id"]):
        if remote["name"] in assets:
            verify_remote_asset(remote, assets[remote["name"]])
            missing.pop(remote["name"])
    if missing and release.get("immutable"):
        raise ReleaseError(f"GitHub marks {tag} immutable and the signed RPM or checksum is missing")

    upload_url = release["upload_url"].split("{", 1)[0]
    for name, path in missing.items():
        uploaded = client.call(upload_url + "?name=" + quote(name, safe=""), method="POST", raw=path)
        verify_remote_asset(uploaded, path)
    print(f"Verified GitHub assets {rpm.name} and {checksum.name}, RPM SHA-256 {expected_sha}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag")
    parser.add_argument("rpm", type=Path)
    parser.add_argument("expected_sha")
    args = parser.parse_args()
    try:
        mirror(GitHub(os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_TOKEN"]),
               args.tag, args.rpm, args.expected_sha)
    except (OSError, ReleaseError) as error:
        sys.exit(str(error))
