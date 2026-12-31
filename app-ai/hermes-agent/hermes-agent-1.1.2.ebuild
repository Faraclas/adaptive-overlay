# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{11..14} )

inherit distutils-r1 systemd

DESCRIPTION="The agent that grows with you"
HOMEPAGE="https://github.com/NousResearch/hermes-agent"

# Tag v1.1.2 commit for install-stamp.json provenance
HERMES_COMMIT="d8778557d325ba4ad5c7da02ec9717c7e7b72e66"
# github-copilot plugin (Copilot left core in 0.22.6): the sha the core's
# plugin-catalog/github-copilot.yaml pins. Bump together with that file.
HERMES_COPILOT_COMMIT="49f0c0fa124107ab6e672dfe187ddd669f648bd6"
HERMES_COPILOT_S="${WORKDIR}/hermes-labs-plugins-${HERMES_COPILOT_COMMIT}/github-copilot"
# Pinned pnpm version from pm/lock.json for building ui-tui and web frontends.
HERMES_PNPM_PV="12.15.0"

if [[ ${PV} == 9999 ]]; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/NousResearch/hermes-agent.git"
else
	SRC_URI="https://github.com/NousResearch/hermes-agent/archive/v${PV}.tar.gz -> ${P}.tar.gz"
	KEYWORDS="~amd64"
fi
SRC_URI+="
	https://registry.npmjs.org/pnpm/-/pnpm-${HERMES_PNPM_PV}.tgz
		-> hermes-pnpm-${HERMES_PNPM_PV}.tgz
	copilot? (
		https://github.com/NousResearch/hermes-labs-plugins/archive/${HERMES_COPILOT_COMMIT}.tar.gz
			-> hermes-labs-plugins-${HERMES_COPILOT_COMMIT}.tar.gz
	)
"

LICENSE="MIT"
SLOT="0"
IUSE="browser computer-use +copilot dashboard discord +mcp +webapp +websearch"
# Google Chrome providers are glibc-only. The elibc_glibc guard in
# RDEPEND is also needed: pkgcheck does not apply REQUIRED_USE elibc logic
# when solving deps on musl profiles.
REQUIRED_USE="
	browser? ( elibc_glibc )
	computer-use? ( mcp )
"

# Need network for npm install
RESTRICT="network-sandbox !test? ( test )"

RDEPEND="
	acct-group/hermesagent
	acct-user/hermesagent
	sys-apps/ripgrep
	dev-python/openai[${PYTHON_USEDEP}]
	dev-python/python-dotenv[${PYTHON_USEDEP}]
	dev-python/rich[${PYTHON_USEDEP}]
	dev-python/pyyaml[${PYTHON_USEDEP}]
	dev-python/ruamel-yaml[${PYTHON_USEDEP}]
	dev-python/requests[${PYTHON_USEDEP}]
	dev-python/jinja2[${PYTHON_USEDEP}]
	dev-python/tenacity[${PYTHON_USEDEP}]
	dev-python/tomli-w[${PYTHON_USEDEP}]
	dev-python/truststore[${PYTHON_USEDEP}]
	dev-python/fire[${PYTHON_USEDEP}]
	dev-python/prompt-toolkit[${PYTHON_USEDEP}]
	dev-python/certifi[${PYTHON_USEDEP}]
	dev-python/httpx2[${PYTHON_USEDEP}]
	dev-python/pydantic[${PYTHON_USEDEP}]
	dev-python/croniter[${PYTHON_USEDEP}]
	dev-python/snowballstemmer[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	dev-python/defusedxml[${PYTHON_USEDEP}]
	dev-python/markdown[${PYTHON_USEDEP}]
	dev-python/pyjwt[${PYTHON_USEDEP}]
	dev-python/urllib3[${PYTHON_USEDEP}]
	dev-python/cryptography[${PYTHON_USEDEP}]
	dev-python/psutil[${PYTHON_USEDEP}]
	dev-python/websockets[${PYTHON_USEDEP}]
	dev-python/pathspec[${PYTHON_USEDEP}]
	dev-python/fastapi[${PYTHON_USEDEP}]
	dev-python/uvicorn[${PYTHON_USEDEP}]
	dev-python/httptools[${PYTHON_USEDEP}]
	dev-python/watchfiles[${PYTHON_USEDEP}]
	dev-python/python-multipart[${PYTHON_USEDEP}]
	dev-python/ptyprocess[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	dev-python/aiohttp[${PYTHON_USEDEP}]
	dev-python/qrcode[${PYTHON_USEDEP}]
	dev-python/firecrawl-anydoc[${PYTHON_USEDEP}]
	net-libs/nodejs
	browser? ( >=dev-python/browser-harness-0.1.16[${PYTHON_USEDEP}] )
	elibc_glibc? (
		browser? (
			|| (
				www-client/google-chrome
				www-client/google-chrome-beta
			)
		)
	)
	mcp? (
		dev-python/mcp[${PYTHON_USEDEP}]
	)
	websearch? (
		dev-python/ddgs[${PYTHON_USEDEP}]
	)
	computer-use? (
		>=x11-misc/cua-driver-0.76.3
		>=dev-python/quickjs-ng-0.18.0.2[${PYTHON_USEDEP}]
		dev-python/starlette[${PYTHON_USEDEP}]
	)
	discord? (
		dev-python/discord-py[${PYTHON_USEDEP}]
	)
"
DEPEND="${RDEPEND}"
BDEPEND="
	net-libs/nodejs
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

hermes_agent_prepare_node_deps() {
	if [[ -d node_modules ]]; then
		return
	fi
	local workspaces=(
		apps/shared
		ui-tui
		ui-tui/packages/hermes-ink
	)
	if use dashboard; then
		workspaces+=( web )
	fi
	if use webapp; then
		workspaces+=( apps/desktop )
	fi
	cat > "${T}/prepare-node-deps.mjs" <<- 'EOF' || die
	import { resolve } from "node:path";
	import { pathToFileURL } from "node:url";

	const { prepareNodeDependencies } = await import(
		pathToFileURL(resolve("scripts/build/node-deps.mjs")).href
	);
	prepareNodeDependencies({
		source: ".",
		workspaces: process.argv.slice(2),
		electron: false,
	});
	EOF
	PATH="${WORKDIR}/package:${PATH}" \
	PNPM_HOME="${T}/pnpm" \
	npm_config_store_dir="${T}/pnpm-store" \
	pnpm_config_ignore_scripts=true \
		node "${T}/prepare-node-deps.mjs" "${workspaces[@]}" || die
}

hermes_agent_build_tui() {
	hermes_agent_prepare_node_deps
	rm -rf ui-tui/dist || die
	node scripts/build/tui.mjs || die
}

hermes_agent_build_web() {
	hermes_agent_prepare_node_deps
	rm -rf hermes_cli/web_dist || die
	node scripts/build/web.mjs || die
}

hermes_agent_build_webapp() {
	hermes_agent_prepare_node_deps
	rm -rf "${T}/webapp_dist" || die
	RAYON_NUM_THREADS=4 \
	NODE_OPTIONS="${NODE_OPTIONS:---max-old-space-size=4096}" \
		node scripts/build/webapp.mjs --source . --out "${T}/webapp_dist" || die
}

PATCHES=(
	# computer_use: reconnect after mcp 2.x MCPError(CONNECTION_CLOSED) (a dead
	# cua-driver otherwise breaks every later call until restart), and add
	# action="release" to end this session's desktop connection cleanly, and
	# revive a dead private (yolo/bounded) cua-driver daemon on reconnect.
	"${FILESDIR}/${PN}-1.1.2-computer-use-release-reconnect.patch"
	# Find install-stamp.json in hermes_cli/, where python_install puts it.
	"${FILESDIR}/${PN}-0.22.5-install-stamp-path.patch"
	# Live catalog for a plan host (api.business.githubcopilot.com) in
	# model.base_url instead of the static fallback list.
	"${FILESDIR}/${PN}-1.1.2-copilot-plan-host-catalog.patch"
	# The bundled github-copilot plugin counts as installed: no "Copilot is
	# off" notice and no catalog fetch of a second copy on every start.
	"${FILESDIR}/${PN}-0.23.6-bundled-left-core-plugin.patch"
)

src_prepare() {
	sed -i -e "/^\[project\]$/,/^\[/ s/^version = \".*\"$/version = \"${PV}\"/" pyproject.toml || die
	grep -qxF "version = \"${PV}\"" pyproject.toml || die "Failed to set pyproject.toml version to ${PV}"
	export HERMES_NIX_BUILD=1

	cat >> hermes_bootstrap.py <<- 'EOF' || die

	# Gentoo Portage defaults: use system binaries without requiring env.d reload
	if "PYTEST_CURRENT_TEST" not in os.environ and "pytest" not in sys.modules:
	    if os.path.isfile("/usr/bin/node"):
	        os.environ.setdefault("HERMES_NODE", "/usr/bin/node")
	    if os.path.isfile("/usr/bin/cua-driver"):
	        os.environ.setdefault("HERMES_CUA_DRIVER_CMD", "/usr/bin/cua-driver")
	    if os.path.isfile("/usr/share/hermes-agent/webapp_dist/index.html"):
	        os.environ.setdefault("HERMES_WEBAPP_DIST", "/usr/share/hermes-agent/webapp_dist")
	EOF

	cat > "${T}/install-stamp.json" <<- EOF || die
	{
	  "schemaVersion": 2,
	  "commit": "${HERMES_COMMIT}",
	  "commitDate": null,
	  "branch": null,
	  "builtAt": null,
	  "dirty": false,
	  "source": "build",
	  "distribution": "portage",
	  "updateMechanism": "external",
	  "baseVersion": "${PV}",
	  "displayVersion": "${PV}",
	  "distance": 0,
	  "payload": "bootstrap",
	  "tag": "v${PV}"
	}
	EOF

	distutils-r1_src_prepare
}

src_compile() {
	distutils-r1_src_compile

	hermes_agent_build_tui
	if use dashboard; then
		hermes_agent_build_web
	fi
	if use webapp; then
		hermes_agent_build_webapp
	fi
}

python_test() {
	hermes_agent_build_tui
	if use dashboard; then
		hermes_agent_build_web
	fi
	epytest
}

python_install() {
	distutils-r1_python_install

	python_domodule skills optional-skills plugins locales

	if use copilot; then
		# Next to core's own providers, where provider discovery loads it for
		# every profile; not in ${S}, whose tests expect no bundled Copilot.
		python_moduleinto plugins/model-providers/github-copilot
		python_domodule "${HERMES_COPILOT_S}"/{__init__.py,plugin.yaml,copilot,copilot_acp}
	fi

	python_moduleinto hermes_cli
	python_domodule "${T}/install-stamp.json"

	printf '{"type":"module"}\n' > ui-tui/dist/package.json || die
	# dist/ holds entry.js plus scripts/*.py helpers that the TUI resolves
	# next to entry.js (gateway bootstrap, clipboard images).
	python_moduleinto hermes_cli/tui_dist
	python_domodule ui-tui/dist/*
	if use dashboard; then
		python_moduleinto hermes_cli/web_dist
		python_domodule hermes_cli/web_dist/*
	fi
}

src_install() {
	distutils-r1_src_install
	newconfd "${FILESDIR}/hermesagent.confd" "hermesagent"
	newinitd "${FILESDIR}/hermesagent.initd" "hermesagent"
	if use browser; then
		exeinto /usr/libexec/hermes-agent
		doexe "${FILESDIR}/hermes-agent-browser"
		# browser_exec launches this Chromium when no CDP endpoint is set
		# (read by hermes_cli/browser_runtime.py, else it wants pm's own).
		insinto /etc/hermes
		echo /usr/libexec/hermes-agent/hermes-agent-browser \
			| newins - chromium-executable-path
		systemd_douserunit "${FILESDIR}/hermes-chrome.service"
	fi
	if use dashboard; then
		systemd_douserunit "${FILESDIR}/hermes-dashboard.service"
	fi
	if use webapp; then
		insinto /usr/share/${PN}
		doins -r "${T}/webapp_dist"
	fi
}

pkg_postinst() {
	elog " "
	elog "===== Hermes: config for Portage installs (do once, as your user) ====="
	elog "  Hermes cannot pip-install optional deps into a Portage install;"
	elog "  make missing features fail fast instead:"
	elog "    1. hermes config set security.allow_lazy_installs false"
	if use copilot; then
		elog "  GitHub Copilot (left Hermes core in 0.22.6) ships as the bundled"
		elog "  github-copilot plugin; it loads without plugins.enabled. Do not run"
		elog "  'hermes plugins install github-copilot'."
	fi

	elog " "
	elog "===== Hermes gateway (messaging, cron, kanban dispatcher) ====="
	elog "  systemd (as your user):"
	elog "    1. hermes gateway install"
	elog "    2. systemctl --user enable --now hermes-gateway"
	elog "  OpenRC (system service, runs as user hermesagent):"
	elog "    1. rc-update add hermesagent default"
	elog "    2. rc-service hermesagent start"
	elog "  After every Hermes upgrade, restart the service (the old gateway"
	elog "  can hang in 'hermes gateway restart' on the new version's files):"
	elog "    systemd: systemctl --user restart hermes-gateway"
	elog "    OpenRC:  rc-service hermesagent restart"

	if use dashboard; then
		elog " "
		elog "===== Hermes web dashboard (127.0.0.1:9119, not on the network) ====="
		elog "  Enable (as your user):"
		elog "    1. systemctl --user enable --now hermes-dashboard"
		elog "  Optional, keep running while logged out:"
		elog "    loginctl enable-linger <user>"
		elog "  Remote access: ssh -L 9119:127.0.0.1:9119 <user>@<host>"
		elog "    then open http://localhost:9119"
		elog "  After every Hermes upgrade: systemctl --user restart hermes-dashboard"
	fi

	if use webapp; then
		elog " "
		elog "===== Hermes webapp (browser-hosted Desktop, 127.0.0.1:9120) ====="
		elog "  Served by the gateway; enable and open (as your user):"
		elog "    1. hermes webapp"
		elog "  Or enable headlessly in ~/.hermes/config.yaml:"
		elog "    1. hermes config set webapp.enabled true"
		elog "    2. systemctl --user restart hermes-gateway"
		elog "  Remote access: ssh -L 9120:127.0.0.1:9120 <user>@<host>"
	fi

	if use browser; then
		elog " "
		elog "===== Hermes browser tools ====="
		elog "  browser_exec (dev-python/browser-harness) drives your system Chrome"
		elog "  (prefers google-chrome-beta, then -stable, then google-chrome, then"
		elog "  chromium; see /etc/hermes/chromium-executable-path). From 0.22.6 the"
		elog "  built-in browser_* tools and agent-browser are gone; config migration"
		elog "  52 drops browser.backend."
		elog "  Optional, persistent headless Chrome shared by all sessions"
		elog "  (CDP on 127.0.0.1:9222, profile ~/.hermes/chrome-debug), as your user:"
		elog "    1. systemctl --user enable --now hermes-chrome"
		elog "    2. hermes config set browser.cdp_url http://127.0.0.1:9222"
		elog "    3. hermes gateway restart"
		elog "  Undo: systemctl --user disable --now hermes-chrome"
		elog "        hermes config set browser.cdp_url ''"
		elog "  Warning: any local program can drive that browser through the"
		elog "  port. Never put real passwords into its profile."
	fi

	if use computer-use; then
		elog " "
		elog "===== Hermes computer use ====="
		elog "  Setup (as your user, on Wayland):"
		elog "    1. hermes config set computer_use.native_wayland true"
		elog "  GNOME also needs the WinRects extension (x11-misc/cua-driver[gnome])"
		elog "  and accessibility enabled; see the cua-driver postinst messages."
	fi
}
