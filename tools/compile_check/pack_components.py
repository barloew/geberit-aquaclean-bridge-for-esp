#!/usr/bin/env python3
"""Static copy of the ESP component registry, for compile checks where the registry is unreachable.

Called by setup.sh: pack_components.py <work dir>. Reads the components' own GitHub repositories cloned into
<work dir>/git and writes <work dir>/store, which the IDF component manager reads through
IDF_COMPONENT_LOCAL_STORAGE_URL. Needs the pip package idf-component-manager.
"""
import json
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

import yaml
from idf_component_tools.file_tools import filtered_paths
from idf_component_tools.hash_tools.calculate import hash_dir
from idf_component_tools.hash_tools.checksums import ChecksumsManager

ROOT = Path(sys.argv[1]).resolve()
GIT, SRC, STORE = ROOT / "git", ROOT / "src", ROOT / "store"
IEC = GIT / "idf-extra-components"


def idf(spec):
    return {"name": "idf", "source": "idf", "spec": spec}


def svc(ns, name, spec):
    return {"name": name, "namespace": ns, "source": "service", "spec": spec}


def rev(comp, prefix):
    """Newest commit of idf-extra-components that has this version of a component."""
    path = f"{comp}/idf_component.yml"
    for h in subprocess.check_output(["git", "log", "--format=%h", "--", path], cwd=IEC, text=True).split():
        if yaml.safe_load(subprocess.check_output(["git", "show", f"{h}:{path}"], cwd=IEC))["version"].startswith(prefix):
            return (h, comp)
    raise SystemExit(f"{comp} {prefix} not found")


# namespace, name, source (directory, or revision and directory), version (None: from the manifest), dependencies.
# The versions follow ESPHome (components mdns, mqtt, json, web_server_idf, noise) and
# homekit_sdk/esp_hap_core/idf_component.yml; a build that misses one says so at the CMake step.
SPECS = [
    *(("espressif", "mdns", d / "components/mdns", None, [idf(">=5.0")]) for d in sorted(GIT.glob("mdns-*"))),
    *(("espressif", "mqtt", d, None, [idf(">=5.3")]) for d in sorted(GIT.glob("mqtt-*"))),
    ("zorxx", "multipart-parser", GIT / "multipart-parser", None, []),
    ("bblanchon", "arduinojson", GIT / "arduinojson", None, []),
    ("espressif", "libsodium", IEC / "libsodium", None, [idf(">=4.2")]),
    # ESPHome's own libsodium port has no public repository: Espressif's port under its name and version.
    # Good enough to compile and link, not to judge the behavior of API encryption or HomeKit.
    ("esphome", "libsodium", IEC / "libsodium", "1.10021.12", []),
    ("esphome", "noise-c", GIT / "noise-c", None, [svc("esphome", "libsodium", "1.10021.12")]),
    ("espressif", "json_generator", rev("json_generator", "1.1"), None, []),
    ("espressif", "json_parser", rev("json_parser", "1.0"), None, [svc("espressif", "jsmn", "~1.1")]),
    ("espressif", "jsmn", rev("jsmn", "1.1"), None, [idf(">=4.3")]),
]

shutil.rmtree(STORE, ignore_errors=True)
for ns, name, src, ver, deps in SPECS:
    d = SRC / ns / name
    shutil.rmtree(d, ignore_errors=True)
    d.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(src, tuple):
        d.mkdir()
        tar = subprocess.check_output(["git", "archive", *src], cwd=IEC)
        subprocess.run(["tar", "x", "--strip-components=1", "-C", str(d)], input=tar, check=True)
    else:
        shutil.copytree(src, d, ignore=shutil.ignore_patterns(".git", ".github"))
    for junk in ("test_apps", "test_app", "host_test", "tests", "test", "examples", "extras"):
        if name != "libsodium":
            shutil.rmtree(d / junk, ignore_errors=True)
    manifest = d / "idf_component.yml"
    m = yaml.safe_load(manifest.read_text(encoding="utf-8"))
    ver = m["version"] = str(ver or m["version"])
    m["dependencies"] = {(f"{x['namespace']}/{x['name']}" if "namespace" in x else "idf"): x["spec"] for x in deps}
    m.pop("files", None)
    m.pop("sbom", None)
    manifest.write_text(yaml.safe_dump(m, allow_unicode=True), encoding="utf-8")
    # the hash is checked again after unpacking, without the default excludes: pack only what was hashed
    for f in sorted(d.rglob(".*"), reverse=True):
        shutil.rmtree(f) if f.is_dir() else f.unlink()
    keep = {Path(p).resolve() for p in filtered_paths(d)}
    for f in list(d.rglob("*")):
        if f.is_file() and f.resolve() not in keep:
            f.unlink()
    files = STORE / "files" / ns / name
    files.mkdir(parents=True, exist_ok=True)
    with tarfile.open(files / f"{name}_{ver}.tgz", "w:gz", compresslevel=1) as t:
        t.add(d, arcname=".")
    with tempfile.TemporaryDirectory() as td:
        ChecksumsManager(d).dump(Path(td))
        shutil.copy(Path(td) / "CHECKSUMS.json", files / f"{name}_{ver}_CHECKSUMS.json")
    index = STORE / "components" / ns / f"{name}.json"
    index.parent.mkdir(parents=True, exist_ok=True)
    versions = json.loads(index.read_text())["versions"] if index.exists() else []
    base = f"files/{ns}/{name}/{name}_{ver}"
    versions.append({"component_hash": hash_dir(d), "dependencies": deps, "url": f"{base}.tgz", "version": ver,
                     "targets": [], "checksums": f"{base}_CHECKSUMS.json", "docs": {}, "license": None, "examples": []})
    index.write_text(json.dumps({"name": name, "namespace": ns, "versions": versions}))
    print(f"{ns}/{name} {ver}")
