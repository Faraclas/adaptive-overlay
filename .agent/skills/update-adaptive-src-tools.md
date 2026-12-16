# Skill: Updating adaptive-src Tools (`vm-memscaler`)

Read `.agent/instructions/general.md` first. Never install host tools, run `sudo`, or
publish/commit anything without authorization.

- Package: `app-emulation/vm-memscaler`.
- Upstream: first-party monorepo `Faraclas/adaptive-src`, folder `vm-memscaler`
  (`cargo_subdir`, the ebuild's `S`), tag stream `vm-memscaler-vX.Y.Z`. Its CI tests both
  default features and `--features virtio-mem`, and the GitHub release/tag tarball is
  consumed by the ebuild.
- `auto_upgrade` is `false` on purpose: trigger manually via
  `gh workflow run upgrade-ebuild.yml -f package=app-emulation/vm-memscaler` or locally
  with `scripts/upgrade-ebuild.sh app-emulation/vm-memscaler --apply --json`.

## Upgrade Procedure

1. Compare the old and new tag's manifests and lockfile:

   ```sh
   git diff vm-memscaler-v<old> vm-memscaler-v<new> -- vm-memscaler/Cargo.lock vm-memscaler/Cargo.toml
   ```

   If only `vm-memscaler`'s own `version` changed, keep `CRATES`, `LICENSE`, and
   `RUST_MIN_VER`. Otherwise regenerate `CRATES` from `vm-memscaler/Cargo.lock` (see the
   Python snippet in `.agent/skills/update-cua-driver.md` step 2) and extend `LICENSE` with
   any new crates.io SPDX licenses.
2. Verify `USE="tray"` and `USE="virtio-mem"` wiring:
   - `IUSE="test tray virtio-mem"` stays default off.
   - `src_configure` passes `$(usev tray)` and `$(usev virtio-mem)` via `myfeatures` to
     `cargo_src_configure`.
   - `pkg_setup` runs non-fatal `linux-info_pkg_setup` (`~KVM`, `~TMPFS`, `~HUGETLBFS`,
     `~VFIO_PCI`) only when `use virtio-mem`.
3. Check installed paths in `src_install`:
   - Binary `/usr/bin/vm-memscaler`
   - Systemd unit `packaging/systemd/vm-memscaler.service`
   - Optional tray binary `/usr/bin/vm-memscaler-tray` and user unit
     `packaging/systemd/vm-memscaler-tray.service` (when `USE="tray"`)
   - Default config `packaging/vm-memscaler.toml` -> `/etc/vm-memscaler.toml`
   - Docs: `README.md`, `LICENSE`, `docs/theory_of_operation.md`, `docs/assets/*`
     (uncompressed via `docompress -x`), `examples/workstations.toml` (uncompressed).
4. Run `scripts/manifest.sh app-emulation/vm-memscaler`,
   `scripts/lint.sh app-emulation/vm-memscaler`, and verify USE modes with
   `containers/testenv-rust/verify-vm-memscaler.sh`:
   - CI builds and verifies `app-emulation/vm-memscaler` with
     `use_flags: "tray virtio-mem"` in `.github/workflows/ci-build.yml`.
   - Local verification tests `USE="tray virtio-mem"` and default `-tray -virtio-mem`,
     plus `USE="test"` unit tests.
5. Ensure `metadata/md5-cache` is updated when keeping up to two versions.
