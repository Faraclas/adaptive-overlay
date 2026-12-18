# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 systemd

DESCRIPTION="Host container lifecycle, chat CLI, and UTCP broker for Ouroboros"
HOMEPAGE="https://github.com/Faraclas/ouroboros-extras"
SRC_URI="https://github.com/Faraclas/ouroboros-extras/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/ouroboros-extras-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+habitat +skills systemd"
REQUIRED_USE="
	${PYTHON_REQUIRED_USE}
	systemd? ( habitat )
"

RDEPEND="
	${PYTHON_DEPS}
	dev-vcs/git
	dev-python/websockets[${PYTHON_USEDEP}]
	habitat? ( app-containers/podman )
	systemd? ( sys-apps/systemd )
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# Keep pytest tmp_path within UNIX_PATH_MAX (108 bytes) for AF_UNIX socket tests.
	epytest --basetemp="${T}/t"
}

python_install_all() {
	distutils-r1_python_install_all

	if use habitat; then
		dobin bin/ouroboros-home
		insinto /usr/share/ouroboros-host/containers/ouroboros-home
		doins containers/ouroboros-home/Containerfile
		exeinto /usr/share/ouroboros-host/containers/ouroboros-home
		doexe containers/ouroboros-home/home-check-system
	fi

	if use skills; then
		insinto /usr/share/ouroboros-host/skills/collaborate-with-viper
		doins skills/collaborate-with-viper/SKILL.md
	fi

	use systemd && systemd_douserunit systemd/ouroboros-home.service
}

pkg_postinst() {
	if use habitat; then
		elog "To start the Ouroboros habitat container: ouroboros-home up"
	fi
	if use systemd; then
		elog "To enable the per-user systemd service:   systemctl --user enable --now ouroboros-home.service"
	fi
	if use skills; then
		elog "Agent skill installed at:                 /usr/share/ouroboros-host/skills/collaborate-with-viper"
	fi
}
