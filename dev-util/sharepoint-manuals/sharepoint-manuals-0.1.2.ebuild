# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.91.0"

CRATES="
	anstream@1.0.1
	anstyle-parse@1.0.1
	anstyle-query@1.1.6
	anstyle-wincon@3.0.12
	anstyle@1.0.15
	bitflags@2.13.2
	cfg-if@1.0.5
	clap@4.6.10
	clap_builder@4.6.10
	clap_derive@4.6.9
	clap_lex@1.1.2
	colorchoice@1.0.6
	equivalent@1.0.3
	errno@0.3.15
	fastrand@2.5.0
	foldhash@0.2.0
	getrandom@0.4.3
	hashbrown@0.17.2
	heck@0.5.0
	indexmap@2.14.2
	is_terminal_polyfill@1.70.2
	itoa@1.0.19
	libc@0.2.191
	linux-raw-sys@0.12.1
	memchr@2.8.4
	once_cell@1.21.4
	once_cell_polyfill@1.70.2
	proc-macro2@1.0.107
	quote@1.0.47
	r-efi@6.0.0
	rustix@1.1.6
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.156
	strsim@0.11.1
	syn@3.0.10
	tempfile@3.27.0
	unicode-ident@1.0.27
	utf8parse@0.2.2
	windows-link@0.101.0
	windows-link@0.2.1
	windows-sys@0.101.0
	windows-sys@0.61.2
	zmij@1.0.23
"

inherit cargo

DESCRIPTION="Generate a utcp HTTP manual for SharePoint Online REST APIs"
HOMEPAGE="https://github.com/Faraclas/agent-misc"

MY_TAG="sharepoint-manuals-v${PV}"
SRC_URI="
	https://github.com/Faraclas/agent-misc/archive/refs/tags/${MY_TAG}.tar.gz -> ${P}.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/agent-misc-${MY_TAG}/sharepoint-manuals"

LICENSE="MIT"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 MIT Unicode-3.0 ZLIB
"
SLOT="0"
KEYWORDS="~amd64"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="
	app-misc/ca-certificates
	>=dev-util/utcp-0.2.8
"
BDEPEND="
	test? ( >=dev-util/utcp-0.2.8 )
"

QA_FLAGS_IGNORED="usr/bin/sharepoint-manuals"

src_test() {
	# The utcp load test stages the expected manual in a throwaway utcp
	# (temporary folders, no network). REQUIRE_UTCP=1 makes it fail
	# instead of skipping when utcp is missing.
	local -x UTCP_BIN="${BROOT}/usr/bin/utcp" REQUIRE_UTCP=1
	cargo_src_test
}

src_install() {
	dobin "$(cargo_target_dir)/sharepoint-manuals"
	dodoc README.md docs/operating.md docs/sharepoint-manuals-spec.md NOTICE ../LICENSE
}

pkg_postinst() {
	elog "Generate and stage the SharePoint manual for your tenant (per user):"
	elog "    sharepoint-manuals generate --host <tenant>.sharepoint.com --stage"
	elog "Then configure SHAREPOINT_TOKEN in ~/.config/utcp/oauth.toml (scope"
	elog "https://<tenant>.sharepoint.com/.default), run utcp auth login SHAREPOINT_TOKEN,"
	elog "check with sharepoint-manuals search-test --staged, and promote sharepoint."
	elog "Docs: /usr/share/doc/${PF}/operating.md* and README.md*"
}
