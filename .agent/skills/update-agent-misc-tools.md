# Skill: Updating utcp and the manuals generators from agent-misc

Read `.agent/instructions/general.md` first. Never install host tools, run
sudo, or publish/commit anything without authorization.

- Packages: `dev-util/utcp`, `dev-util/azdo-manuals`, `dev-util/github-manuals`,
  `dev-util/google-manuals`, `dev-util/ms-graph-manuals`, `dev-util/azure-manuals`,
  `dev-util/powerbi-manuals`, `dev-util/sharepoint-manuals`,
  `dev-util/ms-workiq-manuals`.
- Upstream: one first-party monorepo, `Faraclas/agent-misc`, one folder and
  one tag stream per project. Its CI makes the GitHub release; the ebuilds
  build from the tag's source tarball.

  | Package | Folder (`cargo_subdir`, the ebuild's `S`) | Tag |
  | --- | --- | --- |
  | `dev-util/utcp` | `utcp-rs` (workspace: `crates/utcp-core`, `crates/utcp-cli`) | `utcp-rs-vX.Y.Z` |
  | `dev-util/azdo-manuals` | `azdo-manuals` | `azdo-manuals-vX.Y.Z` |
  | `dev-util/github-manuals` | `github-manuals` | `github-manuals-vX.Y.Z` |
  | `dev-util/google-manuals` | `google-manuals` | `google-manuals-vX.Y.Z` |
  | `dev-util/ms-graph-manuals` | `ms-graph-manuals` | `ms-graph-manuals-vX.Y.Z` |
  | `dev-util/azure-manuals` | `azure-manuals` | `azure-manuals-vX.Y.Z` |
  | `dev-util/powerbi-manuals` | `powerbi-manuals` | `powerbi-manuals-vX.Y.Z` |
  | `dev-util/sharepoint-manuals` | `sharepoint-manuals` | `sharepoint-manuals-vX.Y.Z` |
  | `dev-util/ms-workiq-manuals` | `ms-workIQ-manuals` (binary `ms-workiq-manuals`) | `ms-workIQ-manuals-vX.Y.Z` |

- Maintained by the agent that maintains `agent-misc` (it releases upstream
  and bumps these ebuilds; since 2026-12-07 that includes the Microsoft-side
  generators, taken over from the retired Work IQ agent); other agents leave
  them alone unless asked.
- `auto_upgrade` is `false` on purpose: they are released often, so the
  schedule skips them. After a release, either start the normal upgrade
  run (`gh workflow run upgrade-ebuild.yml -f package=dev-util/utcp`) or
  follow this procedure locally with the same scripts and containers.

## What the upgrade script does and does not do

`scripts/upgrade-ebuild.sh dev-util/<name> --apply --json` resolves the
latest release, checks the tag tarball, copies the ebuild, and diffs the
workspace `Cargo.toml` (git deps, `rust-version`, new members). It does
**not** regenerate `CRATES`. Every one of these ebuilds lists every crate inline.

## Upgrade procedure

1. Compare the old and new tag's lockfile and manifests (scratch in
   `~/tmp` only; a local `agent-misc` clone with tags works too):

   ```sh
   git diff <project>-v<old> <project>-v<new> -- <folder>/Cargo.lock <folder>/Cargo.toml '<folder>/crates/*/Cargo.toml'
   ```

   If only the project's own `version` lines changed (the usual case), the
   `CRATES` list, `LICENSE` and `RUST_MIN_VER` stay as they are: go to
   step 4.
2. Otherwise regenerate `CRATES` from `<folder>/Cargo.lock`: every registry
   package, including non-Linux targets (Cargo needs them to resolve
   offline); skip only workspace members (no `source`); fail on any other
   source (add `GIT_CRATES` explicitly if git sources appear). Use the
   Python snippet in `update-cua-driver.md` step 2. Diff old and new as
   `name@version` sets, look up the licenses of **new** entries (crates.io
   API `/api/v1/crates/<name>/<ver>`, field `license`) and extend `LICENSE`
   when one is missing.
3. `RUST_MIN_VER` (all of them: `1.91.0`): upstream declares no
   `rust-version` and builds with stable Rust. Raise it only when a new
   crate's `rust_version` (same crates.io API) exceeds it, or the build test
   fails on the toolchain. Never above the `testenv-rust` image's Rust
   (`containers/testenv-rust/Containerfile`); raising past it needs an image
   rebuild first.
4. Cross-package requirements:
   - The manuals packages need `>=dev-util/utcp-<min>` in `RDEPEND` and in
     `BDEPEND` for `test`. Keep `<min>` equal to upstream's minimum:
     `MIN_UTCP` in `azdo-manuals/src/cli.rs`, `MIN_VERSION` in
     `<name>/src/utcp.rs` for the others. Now: azdo-manuals and
     github-manuals 0.2.4, ms-graph/azure/powerbi/sharepoint/ms-workiq-manuals 0.2.8,
     google-manuals 0.4.0.
   - `dev-util/utcp` has one USE flag per manuals package (plus `test`) and
     pulls them through `PDEPEND`; a new manuals package gets a flag, a
     `PDEPEND` line, a `pkg_postinst` line and a `metadata.xml` entry.
   - A new package also needs: its `.agent/packages.json` entry, a
     `containers/testenv-rust/verify-<name>.sh`, and its name in the
     `testenv-rust` lists of `scripts/test-build.sh` (two),
     `.github/workflows/ci-build.yml` and `upgrade-ebuild.yml`; otherwise
     the build test runs in the generic image without the verify script.
5. Installed files: check that every path `src_install` uses still exists
   in the new tag. utcp: `packaging/systemd/utcp-daemon.service`,
   `README.md`, `NOTICE`, `docs/operating.md`, `../LICENSE`,
   `crates/utcp-core/LICENSE-UPSTREAM-RS-UTCP`, `examples/secret-source.sh`,
   and `utcp sync-ides --print-skill` for `/usr/share/utcp/SKILL.md`. The
   manuals packages: `README.md`, `docs/operating.md`, their
   `docs/*-spec.md`, `NOTICE`, `../LICENSE`. A file upstream adds to its
   release archives (its `.github/workflows/<project>.yml`) may belong in
   the ebuild too.
6. Tests (`src_test`): utcp's need `net-libs/nodejs` (mock MCP servers);
   the manuals packages run their utcp load and search tests against
   `${BROOT}/usr/bin/utcp` with `REQUIRE_UTCP=1`. New test needs (a tool,
   network) must stay out of the ebuild's tests or be skipped there.
7. `pkg_postinst`: keep the steps in line with each project's
   `docs/operating.md` upgrade section (for the manuals: `generate --stage`,
   `utcp diff`, `read-test` for azdo, `search-test --staged`, promote).
8. `scripts/manifest.sh dev-util/<name>`, `scripts/lint.sh dev-util/<name>`,
   then `scripts/test-build.sh dev-util/<name> <name>-<ver>.ebuild --test`.
   `--test` runs the ebuild's `src_test` too (USE=test for this package only,
   FEATURES=test); without it the tests never run. The build test also runs
   `containers/testenv-rust/verify-<name>.sh`. Expect a
   `RedundantVersion` lint note while the previous ebuild is kept.
9. Keep the previous ebuild: rename the oldest one to the new version
   (`git mv`), so two versions remain. Commit the `metadata/md5-cache`
   entries the build test regenerated and remove the entries of ebuilds that
   are gone.
10. After an emerge on a host: `systemctl --user restart utcp-daemon`, then
    `utcp sync-ides --global`, then `utcp doctor`. A daemon left running
    keeps the old binary (`utcp daemon status` warns about the mismatch).

## History

- 2026-11-29: utcp 0.2.8, azdo-manuals 7.1.5, github-manuals 0.1.4 (overlay
  `ee52fd3`): no crate changes; `search-test` added to the manuals'
  `pkg_postinst`. Manifest, lint (`RedundantVersion` only) and build test with
  the verify scripts passed in `testenv-rust`.
- 2026-12-02: utcp 0.2.9, azdo-manuals 7.1.6, github-manuals 0.1.5: no crate
  changes (only the projects' own `version` lines); the oldest ebuilds renamed
  with `git mv`, then given the newest ebuild's content (the manuals' oldest
  lacked the `search-test` postinst). Manifest, lint (`RedundantVersion` only)
  and build test with the verify scripts passed in `testenv-rust`.
- 2026-12-07: utcp 0.4.0 (0.3.0 was never released on its own) and five new
  packages: google-manuals, ms-graph-manuals, azure-manuals, powerbi-manuals,
  sharepoint-manuals 0.1.0. utcp: 63 new crates (OAuth: Secret Service via
  zbus, ring, aes), all MIT/Apache-2.0, max `rust_version` 1.89. google-manuals
  pulls `aws-lc-sys` (C, built by its build script; ureq 3.6's default rustls
  backend), which built in `testenv-rust` without extra dependencies. Manifest,
  lint (`RedundantVersion` only) and `test-build.sh --test` with the verify
  scripts passed in `testenv-rust` (utcp 488 tests; the manuals 4 to 18 each).
- 2026-12-07 (same day): utcp 0.4.1, google-manuals 0.1.1, github-manuals 0.1.6,
  azdo-manuals 7.1.7. TLS switched to aws-lc-rs with post-quantum key exchange
  in utcp and the three generators (rustls deprecated its ring provider), and
  github/azdo-manuals end quietly on a closed pipe. New crates: aws-lc-rs,
  aws-lc-sys (C, built by `cc` on Linux; `cmake` only for FIPS/no-asm builds,
  so no new BDEPEND), cmake, dunce, fs_extra, jobserver, pkg-config (+ureq 3.6
  for the generators); licenses already listed, max `rust_version` 1.85.
  Manifest, lint (`RedundantVersion` only) and `test-build.sh --test` with the
  verify scripts passed in `testenv-rust`.
- 2026-12-07 (evening): ms-graph-manuals, azure-manuals, powerbi-manuals,
  sharepoint-manuals 0.1.1 (SIGPIPE; ms-graph-manuals also aws-lc-rs TLS, its
  new crates as for the others). Manifest, lint (`RedundantVersion` only) and
  `test-build.sh --test` with the verify scripts passed in `testenv-rust`.
- 2026-12-08: utcp 0.4.2 (search across many services, issue 029), ms-graph-manuals
  0.1.2 (OneNote tools renamed: postinst says so), google-manuals 0.1.2,
  github-manuals 0.1.7, azdo-manuals 7.1.8: no crate changes. New package
  dev-util/ms-workiq-manuals 0.1.0 (Microsoft 365 Copilot retrieval and meeting
  AI insights; Elias's Copilot license arrived), crates as sharepoint-manuals
  but memchr 2.8.3 and serde_json 1.0.154; USE flag ms-workiq-manuals on
  dev-util/utcp, verify script, packages.json, test-build/ci-build/upgrade
  lists.
- 2026-12-09: azure, powerbi, sharepoint-manuals 0.1.2, ms-graph-manuals 0.1.3,
  ms-workiq-manuals 0.1.1: `search-test --staged` also counts the active
  manuals (it failed or skipped every case when only other manuals were
  staged). No crate changes. Manifest, lint (`RedundantVersion` only) and
  `test-build.sh --test` with the verify scripts passed.
