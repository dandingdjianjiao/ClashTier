#!/usr/bin/env python3
"""Generate notices for native components in Linux and Android releases."""

import json
import os
import re
import subprocess
from collections import defaultdict
from itertools import chain
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/licenses/NATIVE_NOTICES.txt"
UPSTREAM = ROOT / "tool/licenses"
LICENSE_PATTERN = re.compile(r"^(LICENSE|LICENCE|COPYING|COPYRIGHT|NOTICE|UNLICENSE)(?:$|[._-])", re.I)
SOURCE_FILES = {".go", ".rs", ".dart", ".c", ".h", ".py", ".java", ".kt"}
RUST_UPSTREAM = {
    ("dart-sys", "4.1.5"): "dart-sys-4.1.5-LICENSE-*",
    ("flutter_rust_bridge", "2.13.0"): "flutter_rust_bridge-2.13.0.txt",
    ("flutter_rust_bridge_macros", "2.13.0"): "flutter_rust_bridge-2.13.0.txt",
    ("rquickjs-core", "0.12.2"): "rquickjs-0.12.2.txt",
    ("rquickjs-macro", "0.12.2"): "rquickjs-0.12.2.txt",
    ("rquickjs-sys", "0.12.2"): "rquickjs-0.12.2.txt",
}


def run(*command, directory=ROOT, environment=None):
    return subprocess.check_output(
        command, cwd=directory, env=environment, text=True,
    )


def json_stream(text):
    decoder = json.JSONDecoder()
    offset = 0
    while (offset := re.compile(r"\s*").match(text, offset).end()) < len(text):
        item, offset = decoder.raw_decode(text, offset)
        yield item


def notices_in(directory):
    return {
        path
        for path in directory.iterdir()
        if path.is_file()
        and LICENSE_PATTERN.match(path.name)
        and path.suffix not in SOURCE_FILES
        and not path.name.endswith("_test.go")
    }


def go_dependencies():
    config = (ROOT / "build_config.yaml").read_text()
    tags = re.search(r"^tags:\s*(.+)$", config, re.M).group(1).strip()
    for platform, arch, cgo, entry in (
        ("linux", "amd64", "0", "./cmd/core"),
        ("android", "arm64", "1", "./mobile"),
    ):
        environment = {**os.environ, "GOOS": platform, "GOARCH": arch, "CGO_ENABLED": cgo}
        packages = run("go", "list", "-deps", "-json", "-tags", tags, entry,
                       directory=ROOT / "core", environment=environment)
        for package in json_stream(packages):
            module = package.get("Module")
            if not module or module.get("Main"):
                continue
            module = module.get("Replace", module)
            if not module.get("Version"):
                continue
            component = f"Go {module['Path']}@{module['Version']}"
            module_root = Path(module["Dir"])
            folder = Path(package["Dir"])
            paths = notices_in(module_root)
            while folder != module_root and folder.is_relative_to(module_root):
                paths |= notices_in(folder)
                folder = folder.parent
            if module["Path"] == "github.com/metacubex/chacha":
                paths.add(UPSTREAM / "aead-chacha20-MIT.txt")
            yield component, paths


def rust_dependencies():
    for manifest, platform in (
        ("services/helper/Cargo.toml", "x86_64-unknown-linux-gnu"),
        ("plugins/rust_api/rust/Cargo.toml", "x86_64-unknown-linux-gnu"),
        ("plugins/rust_api/rust/Cargo.toml", "aarch64-linux-android"),
    ):
        data = json.loads(run(
            "cargo", "metadata", "--locked", "--format-version=1",
            "--manifest-path", manifest, "--filter-platform", platform,
        ))
        packages = {package["id"]: package for package in data["packages"]}
        nodes = {node["id"]: node for node in data["resolve"]["nodes"]}
        pending = [data["resolve"]["root"]]
        visited = set()
        while pending:
            package_id = pending.pop()
            if package_id in visited:
                continue
            visited.add(package_id)
            pending.extend(
                dependency["pkg"]
                for dependency in nodes[package_id]["deps"]
                if any(kind["kind"] is None for kind in dependency["dep_kinds"])
            )
            package = packages[package_id]
            if package["source"] is None:
                continue
            folder = Path(package["manifest_path"]).parent
            paths = notices_in(folder)
            if package["license_file"]:
                paths.add(folder / package["license_file"])
            upstream = RUST_UPSTREAM.get((package["name"], package["version"]))
            if upstream:
                paths.update(UPSTREAM.glob(upstream))
            if package["name"] == "rquickjs-sys":
                yield "QuickJS (embedded by rquickjs-sys)", notices_in(folder / "quickjs")
            if package["name"] == "dart-sys":
                yield "Dart SDK (headers bundled by dart-sys)", notices_in(folder / "dart-sdk")
            component = f"Rust {package['name']}@{package['version']}"
            if package["license"]:
                component += f" ({package['license']})"
            yield component, paths


def generate():
    texts = defaultdict(set)
    dependencies = defaultdict(set)
    for component, paths in chain(go_dependencies(), rust_dependencies()):
        dependencies[component].update(path for path in paths if path.is_file())
    go_root = Path(run("go", "env", "GOROOT").strip())
    dependencies["Go standard library"].update(
        path for path in (go_root / "LICENSE", Path("/usr/share/licenses/go/LICENSE"))
        if path.is_file()
    )
    dependencies["Mihomo faketcp (adapted from xtaci/tcpraw)"].update({
        ROOT / "core/Clash.Meta/transport/hysteria/conns/faketcp/LICENSE",
        UPSTREAM / "xtaci-tcpraw-MIT.txt",
    })
    missing = [component for component, paths in sorted(dependencies.items()) if not paths]
    if missing:
        raise SystemExit("Review licenses for " + ", ".join(missing))
    for component, paths in dependencies.items():
        for path in paths:
            content = path.read_text(errors="replace").strip()
            if content:
                texts[content].add(component)

    lines = [
        "ClashTier native third-party notices",
        "",
        "Generated by tool/release_notices.py from the Linux and Android",
        "runtime dependency graphs. Module versions and crate sources are",
        "pinned by the source release's go.mod, go.sum, and Cargo.lock files.",
        "Where multiple license texts are offered, the upstream terms determine",
        "whether they apply together or as licensing alternatives.",
    ]
    for text, components in sorted(texts.items(), key=lambda item: (sorted(item[1]), item[0])):
        lines += ["", "-" * 72, *sorted(components), "", text]
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text("\n".join(lines) + "\n")
    print(f"{len(dependencies)} components, {len(texts)} distinct notice texts")


if __name__ == "__main__":
    generate()
