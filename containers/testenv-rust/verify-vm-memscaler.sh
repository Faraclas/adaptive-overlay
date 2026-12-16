#!/bin/bash
# Verify a staged vm-memscaler image: binary, version, config checks, linkage, docs, systemd unit.
set -euo pipefail

if [[ $# -ne 1 || ! -d $1 ]]; then
    echo "Usage: ${0##*/} <build-image-dir>" >&2
    exit 1
fi

exec python3 - "$1" <<'PY'
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(args, **kwargs):
    result = subprocess.run(args, capture_output=True, text=True,
                            timeout=60, **kwargs)
    require(result.returncode == 0,
            f"Command failed: {args}\n{result.stdout}\n{result.stderr}")
    return result.stdout


image = Path(sys.argv[1]).resolve(strict=True)
package = image.parent.name
match = re.fullmatch(r"vm-memscaler-(\d+\.\d+\.\d+)(?:-r\d+)?", package)
require(match, f"Cannot determine the expected version from {image.parent}")
version = match.group(1)

binary = image / "usr/bin/vm-memscaler"
require(binary.is_file() and os.access(binary, os.X_OK),
        f"Staged executable missing: {binary}")

ver_out = run([str(binary), "--version"]).strip()
require(ver_out == f"vm-memscaler {version}",
        f"Unexpected vm-memscaler --version output: {ver_out!r} (expected 'vm-memscaler {version}')")

default_cfg = image / "etc/vm-memscaler.toml"
require(default_cfg.is_file(), f"Missing default config: {default_cfg}")
check_out = run([str(binary), "--config", str(default_cfg), "check-config"])

example_cfg = image / f"usr/share/doc/{package}/examples/workstations.toml"
require(example_cfg.is_file(), f"Missing uncompressed example config: {example_cfg}")
run([str(binary), "--config", str(example_cfg), "check-config"])

# Verify feature gating for both USE="-virtio-mem" and USE="virtio-mem".
if "virtio-mem=disabled" in check_out:
    with tempfile.NamedTemporaryFile("w", suffix=".toml", delete=False) as tf:
        tf.write('[vms.testvm]\nmode = "virtio-mem"\n')
        tmp_cfg = Path(tf.name)
    try:
        res = subprocess.run(
            [str(binary), "--config", str(tmp_cfg), "check-config"],
            capture_output=True, text=True, timeout=60,
        )
        require(res.returncode != 0,
                "Expected check-config to reject mode='virtio-mem' when USE=-virtio-mem")
        require("virtio-mem" in res.stderr or "virtio-mem" in res.stdout,
                f"Expected virtio-mem diagnostic, got: {res.stdout}\n{res.stderr}")
    finally:
        tmp_cfg.unlink(missing_ok=True)
elif "virtio-mem=enabled" in check_out:
    with tempfile.NamedTemporaryFile("w", suffix=".toml", delete=False) as tf:
        tf.write('[vms.testvm]\nmode = "virtio-mem"\nvirtio_mem_base_gib = 8.0\n')
        valid_cfg = Path(tf.name)
    with tempfile.NamedTemporaryFile("w", suffix=".toml", delete=False) as tf:
        tf.write('[vms.testvm]\nmode = "virtio-mem"\n')
        invalid_cfg = Path(tf.name)
    try:
        enabled_out = run([str(binary), "--config", str(valid_cfg), "check-config"])
        require("vms=1" in enabled_out and "virtio-mem=enabled" in enabled_out,
                f"Expected vms=1 and virtio-mem=enabled in check-config output, got: {enabled_out!r}")

        res = subprocess.run(
            [str(binary), "--config", str(invalid_cfg), "check-config"],
            capture_output=True, text=True, timeout=60,
        )
        require(res.returncode != 0,
                "Expected check-config to reject mode='virtio-mem' missing virtio_mem_base_gib")
        require("virtio_mem_base_gib" in res.stderr or "virtio_mem_base_gib" in res.stdout,
                f"Expected virtio_mem_base_gib diagnostic, got: {res.stdout}\n{res.stderr}")
    finally:
        valid_cfg.unlink(missing_ok=True)
        invalid_cfg.unlink(missing_ok=True)
else:
    raise RuntimeError(f"Unexpected check-config output (missing virtio-mem status): {check_out!r}")

ldd_out = run(["ldd", str(binary)])
for forbidden in ("libssl", "libcrypto", "libvirt"):
    require(forbidden not in ldd_out,
            f"Unexpected {forbidden} linkage in vm-memscaler:\n{ldd_out}")

unit_candidates = [
    image / "usr/lib/systemd/system/vm-memscaler.service",
    image / "lib/systemd/system/vm-memscaler.service",
]
require(any(p.is_file() for p in unit_candidates),
        f"Missing systemd unit in {unit_candidates}")

tray_binary = image / "usr/bin/vm-memscaler-tray"
tray_unit_candidates = [
    image / "usr/lib/systemd/user/vm-memscaler-tray.service",
    image / "lib/systemd/user/vm-memscaler-tray.service",
]
if tray_binary.exists():
    require(os.access(tray_binary, os.X_OK), f"Tray binary not executable: {tray_binary}")
    tray_ver = run([str(tray_binary), "--version"]).strip()
    require(tray_ver == f"vm-memscaler-tray {version}",
            f"Unexpected vm-memscaler-tray --version output: {tray_ver!r}")
    tray_ldd = run(["ldd", str(tray_binary)])
    for forbidden in ("libssl", "libcrypto", "libvirt"):
        require(forbidden not in tray_ldd,
                f"Unexpected {forbidden} linkage in vm-memscaler-tray:\n{tray_ldd}")
    require(any(p.is_file() for p in tray_unit_candidates),
            f"Missing tray user systemd unit in {tray_unit_candidates}")

doc_dir = image / f"usr/share/doc/{package}"
require(any(doc_dir.glob("README.md*")), f"Missing README.md in {doc_dir}")
require(any(doc_dir.glob("LICENSE*")), f"Missing LICENSE in {doc_dir}")
require(any((doc_dir / "docs").glob("theory_of_operation.md*")),
        f"Missing docs/theory_of_operation.md in {doc_dir}")

assets_dir = doc_dir / "docs/assets"
for asset in (
    "multi-vm-host-overview.png",
    "balloon-vs-virtio-mem.png",
    "asymmetric-control-loop.png",
    "safety-state-machine.svg",
):
    asset_path = assets_dir / asset
    require(asset_path.is_file() and asset_path.stat().st_size > 0,
            f"Missing or empty doc asset: {asset_path}")

print(f"vm-memscaler {version} verification passed")
PY
