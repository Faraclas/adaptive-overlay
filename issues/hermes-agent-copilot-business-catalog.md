# hermes-agent: Copilot plan host in base_url hides the live model catalog

- Package: `app-ai/hermes-agent`
- Patch: `files/hermes-agent-1.1.2-copilot-plan-host-catalog.patch` (used by
  1.1.2; fresh context only),
  `files/hermes-agent-1.0.3-copilot-plan-host-catalog.patch` (used by 1.0.8).
  `hermes-agent-1.0.0-copilot-plan-host-catalog.patch`
  was retired with `hermes-agent-1.0.0.ebuild`. The 0.23.2 patch was
  rebuilt from the 0.22.7 patch, removed with the 0.23.1 ebuild: 0.23.2
  added an import above the first hunk.
  The 1.0.3 patch is #142481 head `c3b9a046` (rebased onto v1.0.3).
  The 0.22.5 backport went with the 0.22.5 ebuild (removed 2026-11-08).
- Upstream: issue <https://github.com/NousResearch/hermes-agent/issues/142480>,
  PR <https://github.com/NousResearch/hermes-agent/pull/142481>,
  plugin PR <https://github.com/NousResearch/hermes-labs-plugins/pull/143>
- Status: open (re-checked 2026-12-31: #142480, #142481 and
  hermes-labs-plugins#143 remain open; v1.1.2 still pins `49f0c0f`
  without #143)
- Drop when: a packaged release contains #142481, or contains #165971 together
  with a pinned `github-copilot` plugin sha containing hermes-labs-plugins#143,
  and the picker lists the live catalog with
  `base_url: https://api.business.githubcopilot.com`.

## Problem

Seen on panther after the first 0.22.5 install (2026-10-28): the model
picker shows the old curated Copilot list. Tomcat (0.21.5, tag `v2026.9.24`,
our `2026.9.24-r9` ebuild) shows the live
list (15 models) with the same dotfiles config:

```yaml
model:
  provider: copilot
  base_url: https://api.business.githubcopilot.com
```

`hermes_cli/models.py` `_configured_relay_base_url()` (added for #121387,
after 0.21.5) treats any `model.base_url` that differs from the profile or
registry endpoint (`https://api.githubcopilot.com`) as a custom relay.
`provider_model_ids()` then calls `_relay_model_catalog()`, which only
supports API-key profiles (Copilot's `auth_type` is `copilot`), and falls
back to the static list. `_copilot_catalog` never runs. No request is
made, so nothing is logged.

The business host is the account's real endpoint (the token exchange
reports it as `endpoints.api`); keep it in the config.

Not caused by our other patches: `hermes-agent-copilot-pat-discovery.patch`
only changes the catalog request headers.

## Upstream

- #142480 (open, P2, `provider/copilot`) reports it for a Business account.
- #142481 (BlueberryDuck, open, no reviews). On 2026-10-28 GitHub showed
  merge conflicts; on 2026-10-29 it shows "blocked" (no conflicts, waiting
  on review/checks). teknium1 asked for a generic rule after Copilot left
  core (#144788): a bare `https://<host>` root of a host the provider's
  profile claims (`providers.profile_for_host`, profile `hostnames`) is
  the provider's own endpoint. The plugin claims `githubcopilot.com`, so
  the plan hosts are covered. Path, query, user info, non-default port
  and plain http stay relays.
- The PR author tested a real Business account only with an earlier,
  Copilot-specific revision; the current revision with a stubbed catalog.
- SoraxOriginali (2026-10-29) tested the current revision plus the
  `github-copilot` plugin on a real Copilot Individual seat
  (`base_url: https://api.individual.githubcopilot.com`): the forced
  refresh returns the live catalog (25 models, `fallback=false`) instead
  of the 17-model fallback; the PR's 22 tests pass.
  <https://github.com/NousResearch/hermes-agent/pull/142481#issuecomment-6503180226>
- Post-v0.23.6 `main` merged #165971 (`relay_aware_catalog` opt-in on
  `ProviderProfile` and `_configured_relay_base_url(provider, *,
  respect_opt_in: bool = True)`), paired with
  <https://github.com/NousResearch/hermes-labs-plugins/pull/143> opting the
  `github-copilot` plugin in so its own host check handles plan hosts.
- On 2026-12-08 (`7283d053..c3b9a046`, 24 tests), #142481 rebased onto #165971:
  `is_claimed_root_route()` now runs only when the profile does not opt into
  `relay_aware_catalog` (`not opted_in`, preventing a core credentialed fetch
  when an opt-in catalog source explicitly declines a claimed root) and stays
  inside the `try / except Exception:` block so lookup failures stay relays.

## Our patch

1.0.7 and 1.0.8: `hermes-agent-1.0.3-copilot-plan-host-catalog.patch` is
#142481's code and test diff at head `c3b9a046` (24 tests, omitting
`website/` docs), rebased onto v1.0.3 and shared by v1.0.7 and v1.0.8
(both include #165971 while pinning `github-copilot` plugin `49f0c0f`
without #143).
`hermes-agent-1.0.0-copilot-plan-host-catalog.patch` was retired with
`hermes-agent-1.0.0.ebuild`, and
`hermes-agent-0.23.2-copilot-plan-host-catalog.patch` with 0.23.6.

0.22.7: `hermes-agent-0.22.7-copilot-plan-host-catalog.patch` (removed
with the 0.23.1 ebuild) is the PR's
diff at head `a9ed776`, unchanged (it applies cleanly to v0.22.7). The
claim comes from the github-copilot plugin's profile `hostnames`
(`githubcopilot.com`, `models.github.ai`) through `profile_for_host`, so
it needs USE=copilot to matter. Verified in the lab (2026-11-05): the
PR's 22 tests plus `test_models_relay_base_url.py` pass on v0.22.7 with
our patch stack; `verify-hermes-agent.sh` checks the business, individual
and trailing-slash roots are native and paths, ports and http stay relays.

0.22.5 (historical; that ebuild and its backport are gone): same helper name
(`hermes_cli/route_identity.is_claimed_root_route`), same rule and the same
one-line hook in `_configured_relay_base_url()` as the PR. 0.22.5 has no
`profile_for_host` or profile `hostnames`, so the claim is a table in
`route_identity.py`: `copilot` -> `githubcopilot.com`. It does not claim
`models.github.ai` (the upstream plugin does; we don't need it). Tests:
`tests/hermes_cli/test_models_claimed_host_route.py`, the PR's cases run
against the real Copilot profile.

Safe for credentials: the native Copilot catalog always fetches from
`api.githubcopilot.com/models`, whatever `base_url` says.

Verified in containers (2026-10-28): the new tests plus
`tests/hermes_cli/test_models_relay_base_url.py` pass (33 passed) on the
fully patched 0.22.5 tree; `verify-hermes-agent.sh` checks the helper and
that `_configured_relay_base_url("copilot")` is empty for the business
root. Verified live on panther (2026-10-28): after re-emerging, the picker
lists the live Copilot Business catalog.

## Notes

- Posted our live Business-account result on #142481 (2026-10-28):
  <https://github.com/NousResearch/hermes-agent/pull/142481#issuecomment-6475539403>
- When moving to a release with #144788 (Copilot as a plugin), check
  whether #142481 landed; if not, the patch must be redone against that
  core, using `profile_for_host`. Done for 0.22.7 (2026-11-05): the PR's
  current revision already uses `profile_for_host`, so it is carried as is.
- 1.0.7 and 1.0.8 share `hermes-agent-1.0.3-copilot-plan-host-catalog.patch`
  (#165971 is in core without #142481 or #143; the 1.0.0 patch was retired
  with `hermes-agent-1.0.0.ebuild`). On upgrades `> 1.0.8`:
  1. If the new release includes #142481 **or** its
     `plugin-catalog/github-copilot.yaml` (`HERMES_COPILOT_COMMIT`) includes
     hermes-labs-plugins#143 alongside #165971: drop the core plan-host
     patch from the new ebuild and verify live Business catalog discovery.
  2. Otherwise carry `hermes-agent-1.0.3-copilot-plan-host-catalog.patch`
     (or rebase onto the latest #142481 head if context shifts).
