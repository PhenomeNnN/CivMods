"""Build three standalone Civ VI mod ZIPs from their manifests."""
import hashlib
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "packages"
BUILDS = {
    "InfinitePantheons": ("2", "1.1-beta"),
    "DistrictResourcesMP": ("2", "0.2.0"),
    "MultiplayerSyncGuard": ("6", "0.6.0"),
}


def package(folder, rev, version):
    root = ROOT / folder
    manifest = root / (folder + ".modinfo")
    mod = ET.parse(manifest).getroot()
    assert mod.get("version") == rev, "Review the release version"
    files = [manifest.name] + [e.text for e in mod.findall("./Files/File")]
    assert len(set(files)) == len(files)
    assert set(files) == {f.relative_to(root).as_posix() for f in root.rglob("*") if f.is_file()}
    for tag in ("File", "LuaReplace"):
        assert all(e.text in files for e in mod.iter(tag))
    output = OUT / (folder + "-" + version + ".zip")
    with ZipFile(output, "w") as archive:
        for name in sorted(files):
            source = root / name
            assert source.resolve().is_relative_to(root.resolve())
            if source.suffix == ".xml":
                ET.parse(source)
            info = ZipInfo(folder + "/" + name, (2026, 12, 14, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, source.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(output) as archive:
        assert archive.testzip() is None
        for name in files:
            assert archive.read(folder + "/" + name) == (root / name).read_bytes()
    print(hashlib.sha256(output.read_bytes()).hexdigest(), output.name)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    for mod_name, build in BUILDS.items():
        package(mod_name, *build)
