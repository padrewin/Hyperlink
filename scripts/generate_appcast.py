"""Creates a signed Sparkle appcast for one GitHub release.

The private key is read from the SPARKLE_PRIVATE_KEY environment variable. The signature is
checked against the public key inside the app, so a wrong key fails here and not for users.
"""
import argparse
import base64
import json
import os
import plistlib
import subprocess
import xml.etree.ElementTree as ET
import zipfile
from datetime import datetime
from email.utils import format_datetime
from pathlib import Path

import markdown
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
# Builds before this one have no public key, so they can't install updates by themselves.
# They only show the update, with a link to the download page.
FIRST_SELF_UPDATING_BUILD = "107"


def read_app_info(zip_path):
    with zipfile.ZipFile(zip_path) as archive:
        plists = [n for n in archive.namelist()
                  if n.endswith(".app/Contents/Info.plist") and n.count(".app/") == 1
                  and not n.startswith("__MACOSX")]
        if len(plists) != 1:
            raise SystemExit(f"Expected one app in {zip_path.name}, found {len(plists)}")
        return plistlib.loads(archive.read(plists[0]))


def sign(zip_path, sign_update, private_key):
    result = subprocess.run([sign_update, "--ed-key-file", "-", "-p", str(zip_path)],
                            input=private_key, text=True, capture_output=True)
    if result.returncode != 0:
        raise SystemExit(f"sign_update failed: {result.stderr.strip()}")
    return result.stdout.strip()


def verify(zip_path, signature, public_key):
    try:
        key = Ed25519PublicKey.from_public_bytes(base64.b64decode(public_key))
        key.verify(base64.b64decode(signature), zip_path.read_bytes())
    except InvalidSignature:
        raise SystemExit("SPARKLE_PRIVATE_KEY doesn't match SUPublicEDKey in the app") from None


def build_appcast(release, asset, info, signature, length):
    ET.register_namespace("sparkle", SPARKLE)
    rss = ET.Element("rss", version="2.0")
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "Hyperlink Updates"
    item = ET.SubElement(channel, "item")

    def add(tag, text):
        ET.SubElement(item, tag).text = text

    version = info["CFBundleShortVersionString"]
    published = datetime.fromisoformat(release["publishedAt"].replace("Z", "+00:00"))
    add("title", f"Version {version}")
    add("link", release["url"])
    add("pubDate", format_datetime(published))
    add(f"{{{SPARKLE}}}version", info["CFBundleVersion"])
    add(f"{{{SPARKLE}}}shortVersionString", version)
    add(f"{{{SPARKLE}}}minimumSystemVersion", info["LSMinimumSystemVersion"])
    add("description", markdown.markdown(release["body"] or "No release notes provided."))
    informational = ET.SubElement(item, f"{{{SPARKLE}}}informationalUpdate")
    ET.SubElement(informational, f"{{{SPARKLE}}}belowVersion").text = FIRST_SELF_UPDATING_BUILD
    ET.SubElement(item, "enclosure", {
        "url": asset["url"],
        "length": str(length),
        "type": "application/octet-stream",
        f"{{{SPARKLE}}}edSignature": signature,
    })
    ET.indent(rss)
    return ET.ElementTree(rss)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--release", type=Path, required=True, help="output of `gh release view --json`")
    parser.add_argument("--zip-dir", type=Path, required=True)
    parser.add_argument("--sign-update", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    private_key = os.environ.get("SPARKLE_PRIVATE_KEY", "").strip()
    if not private_key:
        raise SystemExit("The SPARKLE_PRIVATE_KEY secret is not set")
    zips = list(args.zip_dir.glob("*.zip"))
    if len(zips) != 1:
        raise SystemExit(f"Expected one .zip in the release, found {len(zips)}")
    zip_path = zips[0]

    release = json.loads(args.release.read_text(encoding="utf-8"))
    asset = next(a for a in release["assets"] if a["name"] == zip_path.name)
    info = read_app_info(zip_path)
    if info["CFBundleShortVersionString"] != release["tagName"].removeprefix("v"):
        raise SystemExit(f"The app is version {info['CFBundleShortVersionString']}, "
                         f"but the release is {release['tagName']}")
    if "SUPublicEDKey" not in info:
        raise SystemExit("The app has no SUPublicEDKey, so it couldn't install later updates")

    signature = sign(zip_path, args.sign_update, private_key)
    verify(zip_path, signature, info["SUPublicEDKey"])
    appcast = build_appcast(release, asset, info, signature, zip_path.stat().st_size)
    appcast.write(args.output, encoding="utf-8", xml_declaration=True)
    print(f"{args.output}: version {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})")


if __name__ == "__main__":
    main()
