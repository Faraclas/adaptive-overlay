#!/bin/bash
# Verify a staged sharepoint-manuals image: binary, version, no libssl, docs.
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
match = re.fullmatch(r"sharepoint-manuals-(\d+\.\d+\.\d+)(?:-r\d+)?", package)
require(match, f"Cannot determine the expected version from {image.parent}")
version = match.group(1)

binary = image / "usr/bin/sharepoint-manuals"
require(binary.is_file() and os.access(binary, os.X_OK),
        f"Staged executable missing: {binary}")

ver_out = run([str(binary), "--version"]).strip()
require(ver_out == f"sharepoint-manuals {version}",
        f"Unexpected sharepoint-manuals --version output: {ver_out!r} (expected 'sharepoint-manuals {version}')")

ldd_out = run(["ldd", str(binary)])
require("libssl" not in ldd_out and "libcrypto" not in ldd_out,
        f"Unexpected OpenSSL linkage in sharepoint-manuals:\n{ldd_out}")

doc_dir = image / f"usr/share/doc/{package}"
require(any(doc_dir.glob("README.md*")), f"Missing README.md in {doc_dir}")
require(any(doc_dir.glob("operating.md*")), f"Missing operating.md in {doc_dir}")
require(any(doc_dir.glob("sharepoint-manuals-spec.md*")),
        f"Missing sharepoint-manuals-spec.md in {doc_dir}")

print(f"sharepoint-manuals {version} verification passed")
PY
