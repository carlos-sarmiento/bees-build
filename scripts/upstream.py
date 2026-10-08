"""Select the newest stable numeric upstream release tag, pinned to its commit."""
import json
from pathlib import Path
import re
from urllib.request import Request, urlopen


def version_key(name):
    if re.search(r"alpha|beta|rc", name, re.IGNORECASE):
        return None
    match = re.fullmatch(r"[vV]?(\d+(?:\.\d+)+)", name)
    if not match:
        return None
    parts = tuple(int(part) for part in match[1].split("."))
    return parts + (0,) * max(0, 3 - len(parts))


def select_latest(tags):
    stable = [tag for tag in tags if version_key(tag["name"]) is not None]
    if not stable:
        raise ValueError("No stable numeric upstream release tag found")
    tag = max(stable, key=lambda item: (version_key(item["name"]), item["name"]))
    commit = tag["commit"]["sha"]
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError("Upstream tag has an invalid commit SHA")
    return {"tag": tag["name"], "commit": commit}


def main():
    config = Path("upstream.env").read_text().strip()
    prefix = "UPSTREAM_REPOSITORY="
    if not config.startswith(prefix):
        raise ValueError("Expected UPSTREAM_REPOSITORY configuration")
    repository = config[len(prefix):]
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repository):
        raise ValueError("Invalid upstream repository")
    tags = []
    for page in range(1, 101):
        request = Request(f"https://api.github.com/repos/{repository}/tags?per_page=100&page={page}",
                          headers={"Accept": "application/vnd.github+json", "User-Agent": "bees-build"})
        with urlopen(request, timeout=30) as response:
            batch = json.load(response)
        if not isinstance(batch, list):
            raise ValueError("Unexpected upstream tags response")
        tags.extend(batch)
        if len(batch) < 100:
            break
    else:
        raise ValueError("Upstream tag pagination exceeded safety limit")
    selection = dict(select_latest(tags), repository=repository)
    Path("selection.json").write_text(json.dumps(selection) + "\n")
    print(f"Selected {repository} {selection['tag']} at {selection['commit']}")


if __name__ == "__main__":
    main()
