#!/bin/bash
# test-build.sh — build-test an ebuild inside the adaptive-overlay container.
#
# Runs `ebuild clean compile` for the given package inside the appropriate
# Gentoo test environment container. If a verify script exists for the
# package, it is run against the build image directory afterwards.
#
# Usage:
#   scripts/test-build.sh <category/package> <ebuild-file> [--no-clean] [--test]
#
#   scripts/test-build.sh media-sound/carla carla-2.5.10.ebuild
#   scripts/test-build.sh app-editors/zed zed-0.227.1.ebuild
#   scripts/test-build.sh dev-util/utcp utcp-0.2.9.ebuild --test
#
# Options:
#   --no-clean   Skip the `clean` phase and run `compile` only.
#                Useful when retrying after a compile failure without
#                changing the ebuild — reuses the already-unpacked source.
#   --test       Also run the ebuild's src_test: builds with USE=test and
#                FEATURES=test (so test-only dependencies are installed) and
#                runs the `test` phase before `install`.
#
# Must be run from the root of the adaptive-overlay repo, or set
# OVERLAY_DIR to point to it explicitly:
#   OVERLAY_DIR=~/code/repos/adaptive-overlay \
#     scripts/test-build.sh app-editors/zed zed-0.227.1.ebuild
#
# Image resolution order (per image type):
#   1. localhost/adaptive-overlay-testenv:local       (testenv)
#      localhost/adaptive-overlay-testenv-rust:local  (testenv-rust)
#   2. ghcr.io/faraclas/adaptive-overlay/testenv:latest
#      ghcr.io/faraclas/adaptive-overlay/testenv-rust:latest
#
# The shared headless Rust/Go image is used for D2 and its MCP adapter.

set -euo pipefail

# --- Parse arguments ---------------------------------------------------------
PACKAGE_DIR="${1:-}"
EBUILD_FILE="${2:-}"
NO_CLEAN=0
RUN_TESTS=0

for arg in "$@"; do
    case "${arg}" in
        --no-clean) NO_CLEAN=1 ;;
        --test) RUN_TESTS=1 ;;
    esac
done

# --- Validate arguments ------------------------------------------------------
if [ -z "${PACKAGE_DIR}" ] || [ -z "${EBUILD_FILE}" ]; then
    echo "Usage: $(basename "$0") <category/package> <ebuild-file> [--no-clean] [--test]" >&2
    echo "  e.g. $(basename "$0") media-sound/carla carla-2.5.10.ebuild" >&2
    echo "  e.g. $(basename "$0") app-editors/zed zed-0.227.1.ebuild" >&2
    exit 1
fi

if [[ "${EBUILD_FILE}" != *.ebuild ]]; then
    echo "error: ebuild file must end in .ebuild, got: ${EBUILD_FILE}" >&2
    exit 1
fi

# --- Resolve the overlay root ------------------------------------------------
OVERLAY_DIR="${OVERLAY_DIR:-$(pwd)}"

if [ ! -f "${OVERLAY_DIR}/metadata/layout.conf" ]; then
    echo "error: '${OVERLAY_DIR}' does not look like the adaptive-overlay repo root." >&2
    echo "  Run this script from the repo root, or set OVERLAY_DIR." >&2
    exit 1
fi

# --- Pick container runtime --------------------------------------------------
if command -v podman &>/dev/null; then
    RUNTIME="podman"
elif command -v docker &>/dev/null; then
    RUNTIME="docker"
else
    echo "error: neither podman nor docker found in PATH." >&2
    exit 1
fi

# --- Select image based on package -------------------------------------------
# Some packages need specialised images with extra build dependencies:
#   app-editors/zed, x11-misc/cua-driver → testenv-rust-desktop (Rust, LLVM, X/Wayland libs)
#   media-sound/*     → testenv-audio (Wine, JACK, multilib X, etc.)
# Everything else uses the base testenv image.
PACKAGE_CAT="${PACKAGE_DIR%%/*}"
if echo "${PACKAGE_DIR}" | grep -qE '^(app-ai|dev-python)/'; then
    LOCAL_IMAGE="localhost/adaptive-overlay-testenv-python-heavy:local"
    REMOTE_IMAGE="ghcr.io/faraclas/adaptive-overlay/testenv-python-heavy:latest"
elif [ "${PACKAGE_DIR}" = "app-editors/zed" ] || [ "${PACKAGE_DIR}" = "x11-misc/cua-driver" ]; then
    LOCAL_IMAGE="localhost/adaptive-overlay-testenv-rust-desktop:local"
    REMOTE_IMAGE="ghcr.io/faraclas/adaptive-overlay/testenv-rust-desktop:latest"
elif [ "${PACKAGE_DIR}" = "media-gfx/d2" ] || [ "${PACKAGE_DIR}" = "media-gfx/d2-mcp" ] || [ "${PACKAGE_DIR}" = "dev-util/ast-grep" ] || [ "${PACKAGE_DIR}" = "dev-util/gitleaks" ] || [ "${PACKAGE_DIR}" = "dev-util/utcp" ] || [ "${PACKAGE_DIR}" = "dev-util/azdo-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/github-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/google-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/ms-graph-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/azure-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/powerbi-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/sharepoint-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/ms-workiq-manuals" ] || [ "${PACKAGE_DIR}" = "app-emulation/vm-memscaler" ] || [ "${PACKAGE_DIR}" = "sys-apps/sd" ]; then
    LOCAL_IMAGE="localhost/adaptive-overlay-testenv-rust:local"
    REMOTE_IMAGE="ghcr.io/faraclas/adaptive-overlay/testenv-rust:latest"
elif [ "${PACKAGE_CAT}" = "media-sound" ]; then
    LOCAL_IMAGE="localhost/adaptive-overlay-testenv-audio:local"
    REMOTE_IMAGE="ghcr.io/faraclas/adaptive-overlay/testenv-audio:latest"
else
    LOCAL_IMAGE="localhost/adaptive-overlay-testenv:local"
    REMOTE_IMAGE="ghcr.io/faraclas/adaptive-overlay/testenv:latest"
fi

if "${RUNTIME}" image exists "${LOCAL_IMAGE}" 2>/dev/null; then
    IMAGE="${LOCAL_IMAGE}"
else
    IMAGE="${REMOTE_IMAGE}"
fi

# --- Derive portage paths ----------------------------------------------------
EBUILD_STEM="${EBUILD_FILE%.ebuild}"
PKG_DIR="/var/db/repos/adaptive-overlay/${PACKAGE_DIR}"
BUILD_IMAGE="/var/tmp/portage/${PACKAGE_DIR%/*}/${EBUILD_STEM}/image"

# --- Resolve verify script ---------------------------------------------------
# Convention: containers/<image-dir>/verify-<package-name>.sh
# e.g. containers/testenv-rust/verify-zed.sh for app-editors/zed
PACKAGE_NAME="${PACKAGE_DIR##*/}"
if [ "${PACKAGE_DIR}" = "app-editors/zed" ]; then
    VERIFY_SCRIPT_REL="containers/testenv-rust-desktop/verify-${PACKAGE_NAME}.sh"
elif [ "${PACKAGE_DIR}" = "x11-misc/cua-driver" ]; then
    VERIFY_SCRIPT_REL="containers/testenv-rust-desktop/verify-${PACKAGE_NAME}.sh"
elif [ "${PACKAGE_DIR}" = "app-ai/hermes-agent" ] || [ "${PACKAGE_DIR}" = "app-ai/ouroboros" ]; then
    VERIFY_SCRIPT_REL="containers/testenv-python-heavy/verify-${PACKAGE_NAME}.sh"
elif [ "${PACKAGE_DIR}" = "media-gfx/d2" ] || [ "${PACKAGE_DIR}" = "media-gfx/d2-mcp" ] || [ "${PACKAGE_DIR}" = "dev-util/ast-grep" ] || [ "${PACKAGE_DIR}" = "dev-util/gitleaks" ] || [ "${PACKAGE_DIR}" = "dev-util/utcp" ] || [ "${PACKAGE_DIR}" = "dev-util/azdo-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/github-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/google-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/ms-graph-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/azure-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/powerbi-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/sharepoint-manuals" ] || [ "${PACKAGE_DIR}" = "dev-util/ms-workiq-manuals" ] || [ "${PACKAGE_DIR}" = "app-emulation/vm-memscaler" ]; then
    VERIFY_SCRIPT_REL="containers/testenv-rust/verify-${PACKAGE_NAME}.sh"
elif [ "${PACKAGE_CAT}" = "media-sound" ]; then
    VERIFY_SCRIPT_REL="containers/testenv-audio/verify-${PACKAGE_NAME}.sh"
else
    VERIFY_SCRIPT_REL="containers/testenv/verify-${PACKAGE_NAME}.sh"
fi
VERIFY_SCRIPT="${OVERLAY_DIR}/${VERIFY_SCRIPT_REL}"

# --- Determine build phases --------------------------------------------------
if [ "${NO_CLEAN}" -eq 1 ]; then
    PHASES="compile install"
else
    PHASES="clean compile install"
fi
# `test` runs after compile. Only the package under test gets USE=test (through
# package.use, so its test-only dependencies are installed without testing
# every dependency too), and only its `ebuild` run gets FEATURES=test.
TEST_SETUP=":"
EBUILD_ENV=""
if [ "${RUN_TESTS}" -eq 1 ]; then
    PHASES="${PHASES/compile/compile test}"
    TEST_SETUP="mkdir -p /etc/portage/package.use && echo '${PACKAGE_DIR} test' > /etc/portage/package.use/zz-under-test"
    EBUILD_ENV="FEATURES=test"
fi

# --- Print plan --------------------------------------------------------------
echo "==> Building ${PACKAGE_DIR}/${EBUILD_FILE}"
echo "    Runtime : ${RUNTIME}"
echo "    Image   : ${IMAGE}"
echo "    Phases  : ${PHASES}"
if [ "${RUN_TESTS}" -eq 1 ]; then
    echo "    Tests   : yes (USE=test for ${PACKAGE_DIR} only, FEATURES=test for its ebuild run)"
fi
echo "    Overlay : ${OVERLAY_DIR}"
if [ -f "${VERIFY_SCRIPT}" ]; then
    echo "    Verify  : ${VERIFY_SCRIPT_REL}"
else
    echo "    Verify  : (none — ${VERIFY_SCRIPT_REL} not found)"
fi
echo ""

# --- Run the build -----------------------------------------------------------
# The portage tmpdir must be writable, so it is NOT bind-mounted from the
# host. Portage writes its build tree inside the container, which is
# discarded when the container exits.
#
# The overlay is bind-mounted read-only so the ebuild and its files are
# visible to the container without copying.
#
# We run an inline bash script inside the container so we can:
#   1. Symlink the overlay to the portage-expected path
#   2. Run the ebuild from the correct package directory
#   3. Optionally run the verify script against the build image

"${RUNTIME}" run --rm \
    --user root \
    -e USE="${USE:-}" \
    -v "${OVERLAY_DIR}:/mnt/adaptive-overlay:ro" \
    "${IMAGE}" \
    bash -c "
        set -euo pipefail
        set -x

        # Mount overlay where portage expects it
        rm -rf /var/db/repos/adaptive-overlay
        ln -s /mnt/adaptive-overlay /var/db/repos/adaptive-overlay

        # Accept ~amd64 for overlay packages plus the few ::gentoo deps that
        # are testing-only (containers/package.accept_keywords).
        mkdir -p /etc/portage/package.accept_keywords
        cp /mnt/adaptive-overlay/containers/package.accept_keywords \\
            /etc/portage/package.accept_keywords/zz-adaptive-overlay
        mkdir -p /etc/portage/package.license
        cp /mnt/adaptive-overlay/containers/package.license \\
            /etc/portage/package.license/zz-adaptive-overlay
        ${TEST_SETUP}

        # Install dependencies. A failure here is a real failure: an ebuild
        # whose dependencies cannot be resolved is not buildable.
        echo '==> emerge --onlydeps ./${EBUILD_FILE}'
        cd '${PKG_DIR}'
        emerge -v -q --onlydeps --jobs \"./${EBUILD_FILE}\"

        # Run the build
        echo '==> ebuild ${EBUILD_FILE} ${PHASES}'
        ${EBUILD_ENV} ebuild './${EBUILD_FILE}' ${PHASES}
        BUILD_EXIT=\$?

        if [ \${BUILD_EXIT} -ne 0 ]; then
            echo ''
            echo 'Build FAILED.' >&2
            exit \${BUILD_EXIT}
        fi

        echo ''
        echo 'Build succeeded.'

        # Run verify script if present
        if [ -f '/mnt/adaptive-overlay/${VERIFY_SCRIPT_REL}' ]; then
            echo ''
            echo '==> Running verify script: ${VERIFY_SCRIPT_REL}'
            bash '/mnt/adaptive-overlay/${VERIFY_SCRIPT_REL}' '${BUILD_IMAGE}'
        fi
    "
