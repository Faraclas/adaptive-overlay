# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.91.0"

CRATES="
	aho-corasick@1.1.5
	anstream@1.0.1
	anstyle-parse@1.0.1
	anstyle-query@1.1.6
	anstyle-wincon@3.0.12
	anstyle@1.0.15
	anyhow@1.0.105
	bitflags@2.13.2
	block2@0.6.2
	cfg-if@1.0.5
	cfg_aliases@0.2.2
	clap@4.6.10
	clap_builder@4.6.10
	clap_derive@4.6.9
	clap_lex@1.1.2
	colorchoice@1.0.6
	ctrlc@3.5.3
	dispatch2@0.3.1
	equivalent@1.0.3
	hashbrown@0.17.2
	heck@0.5.0
	indexmap@2.14.2
	is_terminal_polyfill@1.70.2
	itoa@1.0.19
	lazy_static@1.5.1
	libc@0.2.191
	log@0.4.35
	matchers@0.2.0
	memchr@2.8.3
	nix@0.32.0
	nu-ansi-term@0.50.3
	objc2-encode@4.1.0
	objc2@0.6.5
	once_cell@1.21.4
	once_cell_polyfill@1.70.2
	pin-project-lite@0.2.19
	proc-macro2@1.0.107
	quote@1.0.47
	regex-automata@0.4.19
	regex-syntax@0.8.12
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.154
	serde_spanned@0.6.9
	sharded-slab@0.1.7
	smallvec@1.16.6
	strsim@0.11.1
	syn@2.0.119
	syn@3.0.10
	thread_local@1.1.10
	toml@0.8.23
	toml_datetime@0.6.11
	toml_edit@0.22.27
	toml_write@0.1.2
	tracing-attributes@0.1.31
	tracing-core@0.1.36
	tracing-log@0.2.0
	tracing-subscriber@0.3.23
	tracing@0.1.44
	unicode-ident@1.0.27
	utf8parse@0.2.2
	valuable@0.1.1
	windows-link@0.101.0
	windows-link@0.2.1
	windows-sys@0.101.0
	windows-sys@0.61.2
	winnow@0.7.15
	zmij@1.0.23
"

inherit cargo linux-info systemd

DESCRIPTION="Dynamic host-side memory auto-scaler for libvirt/QEMU VMs"
HOMEPAGE="https://github.com/Faraclas/adaptive-src"

MY_TAG="vm-memscaler-v${PV}"
SRC_URI="
	https://github.com/Faraclas/adaptive-src/archive/refs/tags/${MY_TAG}.tar.gz -> ${P}.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/adaptive-src-${MY_TAG}/vm-memscaler"

LICENSE="MIT"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 MIT Unicode-3.0 Unlicense ZLIB
"
SLOT="0"
KEYWORDS="~amd64"
IUSE="test virtio-mem"
RESTRICT="!test? ( test )"

RDEPEND="
	!virtio-mem? ( app-emulation/libvirt )
	virtio-mem? (
		app-emulation/libvirt[qemu]
		app-emulation/qemu
	)
"

QA_FLAGS_IGNORED="usr/bin/vm-memscaler"

pkg_setup() {
	rust_pkg_setup
	if use virtio-mem && [[ ${MERGE_TYPE} != buildonly ]]; then
		CONFIG_CHECK="
			~KVM
			~TMPFS
			~HUGETLBFS
			~VFIO_PCI
		"
		WARNING_KVM="CONFIG_KVM is required on the host for QEMU/KVM virtual machines."
		WARNING_TMPFS="CONFIG_TMPFS (memfd/shmem hole-punching) is recommended for virtio-mem reclaim."
		WARNING_HUGETLBFS="CONFIG_HUGETLBFS is recommended when backing virtio-mem devices with hugepages."
		WARNING_VFIO_PCI="CONFIG_VFIO_PCI is recommended when using virtio-mem with PCIe device passthrough."
		linux-info_pkg_setup
	fi
}

src_configure() {
	local myfeatures=(
		$(usev virtio-mem)
	)
	cargo_src_configure
}

src_install() {
	dobin "$(cargo_target_dir)/vm-memscaler"
	systemd_dounit packaging/systemd/vm-memscaler.service

	insinto /etc
	doins packaging/vm-memscaler.toml

	dodoc README.md LICENSE

	docinto docs
	dodoc docs/theory_of_operation.md

	docinto docs/assets
	dodoc docs/assets/*
	docompress -x "/usr/share/doc/${PF}/docs"

	docinto examples
	dodoc examples/workstations.toml
	docompress -x "/usr/share/doc/${PF}/examples"
}

pkg_postinst() {
	elog "Configure domains in /etc/vm-memscaler.toml before starting the service."
	elog "Managed domains must configure <memballoon model='virtio'><stats period='5'/></memballoon>"
	elog "in libvirt XML so virsh dommemstat reports usable and last_update."
	elog "An example multi-VM configuration is installed at:"
	elog "  /usr/share/doc/${PF}/examples/workstations.toml"
	elog "Documentation: /usr/share/doc/${PF}/docs/theory_of_operation.md"
	elog "Validate and dry-run before enabling:"
	elog "  vm-memscaler check-config"
	elog "  vm-memscaler status"
	elog "  vm-memscaler run --dry-run"
	elog "Then enable the service:"
	elog "  systemctl enable --now vm-memscaler.service"
	if use virtio-mem; then
		elog "virtio-mem support is enabled. Guests also require viomem.sys (Windows)"
		elog "or CONFIG_VIRTIO_MEM + CONFIG_MEMORY_HOTPLUG/HOTREMOVE (Linux), plus"
		elog "a NUMA node and <memory model='virtio-mem'> device in domain XML."
	fi
}
