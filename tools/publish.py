"""Publish one verified GitHub release ZIP to the CurseForge WoW upload API."""

import hashlib
import io
import json
import os
import re
import subprocess
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

if __package__:
    from .package import ADDON, COMPANION, ROOT, archive, load_companion, load_source
else:
    from package import ADDON, COMPANION, ROOT, archive, load_companion, load_source

CF_API = "https://wow.curseforge.com/api"
FOREVER_TYPE_ID = 88568  # WoW flavor, distinct from the file version ID.
FOREVER_VERSION = "1.60.1"  # Interface 16001, checked by package.load_source.


def gh(*args):
    """Use the hosted runner's GitHub CLI, with no CurseForge credential."""
    env = os.environ.copy()
    env.pop("CF_API_TOKEN", None)
    return subprocess.check_output(["gh", *args], env=env, timeout=90)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class Rejected(RuntimeError):
    """The request was rejected before CurseForge accepted the file."""


def curseforge(path, token, data=None, content_type="application/json"):
    headers = {"X-Api-Token": token, "Content-Type": content_type, "User-Agent": f"{ADDON}-release"}
    req = urllib.request.Request(CF_API + path, data=data, headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=90) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        # Avoid printing any response text or forwarding the token on a redirect.
        if error.code in (400, 401, 403, 404, 413, 422):
            raise Rejected(f"CurseForge rejected {path} with HTTP {error.code}") from None
        raise RuntimeError(f"CurseForge {path} returned HTTP {error.code}") from None


def forever_id(versions):
    if not isinstance(versions, list) or not all(isinstance(v, dict) for v in versions):
        raise ValueError("Expected a CurseForge game version list")
    matches = [v.get("id") for v in versions if v.get("gameVersionTypeID") == FOREVER_TYPE_ID
               and v.get("name") == FOREVER_VERSION]
    if len(matches) != 1 or type(matches[0]) is not int or matches[0] <= 0:
        raise ValueError(f"Expected one live CurseForge version ID for Forever {FOREVER_VERSION}")
    return matches[0]


def multipart(metadata, filename, data):
    boundary = uuid.uuid4().hex
    body = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
        f'Content-Type: application/json\r\n\r\n{json.dumps(metadata)}\r\n'
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{filename}"\r\n'
        f'Content-Type: application/zip\r\n\r\n'
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    return body, f"multipart/form-data; boundary={boundary}"


def release_type(version, tag, prerelease):
    if "-local." in version:
        raise ValueError("Local builds cannot be published. Prepare a public version in both manifests.")
    if tag not in (version, "v" + version):
        raise ValueError("GitHub tag must match the version in both addon manifests")
    if "-alpha." in version:
        return "alpha"
    if "-beta." in version or "-rc." in version or prerelease:
        return "beta"
    return "release"


def verify_zip(data, files, companion):
    # Different zlib versions can encode identical source bytes differently.
    # Verify every entry before forwarding the original GitHub asset unchanged.
    expected = {f"{folder}/{name}": content
                for folder, entries in ((ADDON, files), (COMPANION, companion))
                for name, content in entries.items()}
    with zipfile.ZipFile(io.BytesIO(data)) as package:
        if sorted(package.namelist()) != sorted(expected):
            raise ValueError("Published ZIP does not match the addon manifests")
        for entry in package.infolist():
            source = expected[entry.filename]
            if (entry.external_attr != 0o100644 << 16 or entry.file_size != len(source)
                    or package.read(entry) != source):
                raise ValueError("Published ZIP differs from the tagged build")


def release_zip(repo, release, filename, files, companion):
    assets = [a for a in release["assets"] if a["name"].lower().endswith(".zip")]
    if not assets:
        data = archive(files, companion)
        path = ROOT / "dist" / filename
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(data)
        gh("release", "upload", release["tag_name"], str(path), "--repo", repo)
    elif len(assets) == 1 and assets[0]["name"] == filename and assets[0]["state"] == "uploaded":
        asset = assets[0]
        data = gh("api", f"repos/{repo}/releases/assets/{asset['id']}", "-H", "Accept: application/octet-stream")
        if asset.get("digest") and asset["digest"] != "sha256:" + hashlib.sha256(data).hexdigest():
            raise ValueError("Published ZIP digest mismatch")
    else:
        raise ValueError(f"The only release ZIP should be {filename}")
    verify_zip(data, files, companion)
    return data


def publish(event, env):
    if env["GITHUB_EVENT_NAME"] != "release" or event["action"] != "published":
        raise ValueError("Publishing is restricted to published GitHub releases")
    repo, commit = env["GITHUB_REPOSITORY"], env["GITHUB_SHA"]
    tag = event["release"]["tag_name"]
    version, files = load_source()
    companion = load_companion(version)
    release = json.loads(gh("api", f"repos/{repo}/releases/{event['release']['id']}"))
    if release["draft"] or release["tag_name"] != tag or env["GITHUB_REF"] != "refs/tags/" + tag:
        raise ValueError("Release is no longer published at the triggering tag")
    channel = release_type(version, tag, release["prerelease"])
    if json.loads(gh("api", f"repos/{repo}/commits/{tag}"))["sha"] != commit:
        raise ValueError("The tag has moved since this release was published")
    filename = f"{ADDON}-{version}.zip"
    data = release_zip(repo, release, filename, files, companion)
    digest = hashlib.sha256(data).hexdigest()
    print(f"{filename} SHA-256 {digest}", flush=True)

    project = env.get("CURSEFORGE_PROJECT_ID", "").strip()
    token = env.get("CF_API_TOKEN", "").strip()
    if not token or not re.fullmatch(r"[1-9][0-9]*", project):
        raise ValueError("Set the CF_API_TOKEN secret and numeric CURSEFORGE_PROJECT_ID variable")
    toc = files[f"{ADDON}.toc"].decode("utf-8-sig")
    declared = re.search(r"^## X-Curse-Project-ID:[ \t]*(.*)$", toc, re.MULTILINE)
    if declared and declared[1].strip() != project:
        raise ValueError("CURSEFORGE_PROJECT_ID does not match the addon manifest")

    # The workflow serializes runs for this tag. Keep a durable receipt on
    # the tagged commit, including for immutable releases with locked assets.
    context = f"CurseForge / {version}"
    identity = f"{project} {channel} {digest}"
    pages = json.loads(gh("api", f"repos/{repo}/commits/{commit}/statuses?per_page=100", "--paginate", "--slurp"))
    # GitHub lists the newest status first. Only a definitive rejection is retryable.
    prior = next((s for page in pages for s in page if s["context"] == context), None)
    if prior:
        description = prior["description"] or ""
        if prior["state"] == "success" and description.endswith(" / " + identity):
            print("CurseForge upload already confirmed, skipping duplicate")
            return
        if prior["state"] != "failure" or description != "Rejected / " + identity:
            raise RuntimeError("A previous upload is unresolved or differs. Check CurseForge before recovery.")

    def record(state, description):
        gh("api", f"repos/{repo}/statuses/{commit}", "-f", f"context={context}", "-f", f"state={state}",
           "-f", f"description={description}", "-f", f"target_url=https://github.com/{repo}/actions/runs/{env['GITHUB_RUN_ID']}")

    game_id = forever_id(curseforge("/game/wow/versions", token))
    metadata = {
        "displayName": f"Questie Together {tag} (Forever)",
        "releaseType": channel,
        "gameVersions": [game_id],
        "changelogType": "markdown",
        "changelog": release["body"] or f"[{tag} release on GitHub](https://github.com/{repo}/releases/tag/{tag})",
        "relations": {"projects": [{"slug": slug, "type": "requiredDependency"} for slug in ("questie", "questiedb")]},
    }
    body, content_type = multipart(metadata, filename, data)
    record("pending", identity)
    try:
        result = curseforge(f"/projects/{project}/upload-file", token, body, content_type)
    except Rejected:
        record("failure", "Rejected / " + identity)
        raise
    if not isinstance(result, dict) or type(result.get("id")) is not int or result["id"] <= 0:
        raise RuntimeError("No confirmed file ID. Inspect CurseForge before retrying.")
    print(f"CurseForge accepted {channel} file {result['id']} for Forever {FOREVER_VERSION}", flush=True)
    record("success", f"File {result['id']} / {identity}")


if __name__ == "__main__":
    publish(json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8")), os.environ)
