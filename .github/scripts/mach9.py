"""Read the latest Mach9 release from stdin and print its tag only on an upgrade."""
import json
from pathlib import Path
import re
import sys


def version(tag):
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError(f"Unexpected Mach9 tag {tag!r}")
    return tuple(map(int, tag[1:].split(".")))


def update(sources, release):
    if release["draft"] or release["prerelease"]:
        return None
    tag = release["tag_name"]
    base = "https://github.com/athei/mach9/releases/download"
    current = sources["mach9"]["url"].split("/")[-2]
    if version(tag) <= version(current):
        return None

    for key, suffix in (("mach9", ""), ("mach9-dev", "-dev")):
        name = f"wine-{tag}-macos-arm64{suffix}.tar.xz"
        url = f"{base}/{tag}/{name}"
        asset, = (item for item in release["assets"] if item["name"] == name)
        digest = asset.get("digest") or ""
        if (asset["browser_download_url"] != url or asset["state"] != "uploaded"
                or asset["size"] <= 0 or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest)):
            raise ValueError(f"Missing or invalid release metadata for {name}")
        sources[key].update(url=url, sha256=digest.split(":")[1])
    return tag


if __name__ == "__main__":
    path = Path("sources.json")
    sources = json.loads(path.read_text())
    tag = update(sources, json.load(sys.stdin))
    if tag:
        path.write_text(json.dumps(sources, indent=2) + "\n")
        print(tag)
