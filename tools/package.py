"""Build a deterministic ZIP with the primary addon and its optional DaylightUI plugin."""

import hashlib
import io
import re
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ADDON = "QuestieTogether"
COMPANION = ADDON + "_DaylightUI"
TEXTURES = {
    "ChatLogo.tga": ("chat compass", 64, 64),
    "ObjectMarkers.tga": ("quest object markers", 128, 128),
    "PartyFocus.tga": ("focused party symbol", 64, 64),
    "Pin.tga": ("pushpin", 64, 32),
    "ToastGlow.tga": ("toast glow", 128, 128),
    "ToastRim.tga": ("toast rim", 128, 128),
    "ToastShimmer.tga": ("toast shimmer", 64, 32),
}


def _read(path: Path) -> bytes:
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Missing or linked runtime file: {path}")
    data = path.read_bytes()
    if path.suffix == ".tga":
        # Uncompressed 32-bit BGRA, bottom-left origin, eight alpha bits.
        # Never perform text newline conversion on pixel data.
        label, width, height = TEXTURES[path.name]
        header = struct.pack("<2xB9xHHBB", 2, width, height, 32, 8)
        if len(data) != len(header) + width * height * 4 or not data.startswith(header):
            raise ValueError(f"Invalid {label} texture: {path}")
        return data
    data = data.replace(b"\r\n", b"\n")
    if not data.strip():
        raise ValueError(f"Empty runtime file: {path}")
    return data


def _manifest(root: Path, addon: str) -> tuple[dict[str, str], dict[str, bytes]]:
    folder = root if addon == ADDON else root / addon
    if addon != ADDON and (folder.is_symlink() or folder.resolve() != root.resolve() / addon):
        raise ValueError(f"Linked companion directory: {folder}")
    toc = f"{addon}.toc"
    # Both installed addons carry the same license from the project root.
    files = {toc: _read(folder / toc), "LICENSE": _read(root / "LICENSE")}
    if addon == ADDON:
        for name in TEXTURES:
            files[name] = _read(folder / name)
    metadata = {}
    seen = set()
    for raw in files[toc].decode("utf-8-sig").splitlines():
        line = raw.strip()
        if line.startswith("##"):
            key, sep, value = line[2:].partition(":")
            key = key.strip()
            if not sep or not key or key in metadata:
                raise ValueError(f"Invalid or duplicate metadata: {line}")
            metadata[key] = value.strip()
        elif line and not line.startswith("#"):
            # All runtime modules live alongside the TOC. This also excludes
            # absolute paths, parent traversal, tests and nested addon folders.
            if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*\.lua", line) or line.lower() in seen:
                raise ValueError(f"Invalid or duplicate runtime path: {line}")
            seen.add(line.lower())
            files[line] = _read(folder / line)
    return metadata, files


def _required(metadata: dict[str, str]) -> set[str]:
    return {
        dep.strip()
        for key in ("RequiredDeps", "Dependencies")
        for dep in metadata.get(key, "").split(",")
        if dep.strip()
    }


def load_source(root: Path = ROOT) -> tuple[str, dict[str, bytes]]:
    metadata, files = _manifest(root, ADDON)
    version = metadata.get("Version", "")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-(?:local|alpha|beta|rc)\.[0-9]+)?", version):
        raise ValueError(f"Invalid addon version: {version!r}")
    if metadata.get("Interface") != "16001" or not metadata.get("Title"):
        raise ValueError("Expected a titled WoW Forever 16001 manifest")
    if metadata.get("SavedVariables") != "QuestieTogetherAccountDB":
        raise ValueError("Expected account-wide QuestieTogetherAccountDB settings")
    if metadata.get("SavedVariablesPerCharacter") != "QuestieTogetherDB":
        raise ValueError("Expected legacy QuestieTogetherDB for character settings migration")
    required = _required(metadata)
    optional = {dep.strip() for dep in metadata.get("OptionalDeps", "").split(",")}
    if not {"Questie", "QuestieDB"} <= required | optional:
        raise ValueError("Declare the Questie and QuestieDB load order")
    if any(dep.lower().startswith("daylightui") for dep in required):
        raise ValueError("DaylightUI must remain optional")
    if any(dep.lower() == COMPANION.lower() for dep in required | optional):
        raise ValueError("The primary addon must load independently of its plugin")
    if next(reversed(files)) != "Core.lua":
        raise ValueError("Load Core.lua last so all modules are available")
    return version, files


def load_companion(version: str, root: Path = ROOT) -> dict[str, bytes]:
    metadata, files = _manifest(root, COMPANION)
    expected = {
        "Interface": "16001",
        "Title": "Questie Together (DaylightUI Plugin)",
        "Version": version,
        "LoadOnDemand": "1",
        "Category": "DaylightUI Plugins",
        "Group": COMPANION,
    }
    for key, value in expected.items():
        if metadata.get(key) != value:
            raise ValueError(f"Expected {COMPANION} {key}: {value}")
    if _required(metadata) != {ADDON, "DaylightUI"}:
        raise ValueError(f"{COMPANION} must depend on {ADDON} and DaylightUI")
    if set(files) != {f"{COMPANION}.toc", "Plugin.lua", "LICENSE"}:
        raise ValueError(f"{COMPANION} must load only Plugin.lua")
    return files


def archive(files: dict[str, bytes], companion: dict[str, bytes]) -> bytes:
    stream = io.BytesIO()
    entries = {
        f"{addon}/{name}": contents[name]
        for addon, contents in ((ADDON, files), (COMPANION, companion))
        for name in sorted(contents)
    }
    with zipfile.ZipFile(stream, "w") as package:
        for name, data in entries.items():
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            package.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)

    # Reading every file also checks its CRC. Only write a verified build.
    with zipfile.ZipFile(stream) as package:
        if package.namelist() != list(entries):
            raise ValueError("Archive layout differs from manifest")
        for name, data in entries.items():
            if package.read(name) != data:
                raise ValueError(f"Archive content mismatch: {name}")
    return stream.getvalue()


def main() -> None:
    version, files = load_source()
    companion = load_companion(version)
    data = archive(files, companion)
    output = ROOT / "dist" / f"{ADDON}-{version}.zip"
    output.parent.mkdir(exist_ok=True)
    output.write_bytes(data)
    count = len(files) + len(companion)
    print(f"{output.relative_to(ROOT)} ({count} files, SHA-256 {hashlib.sha256(data).hexdigest()})")


if __name__ == "__main__":
    main()
