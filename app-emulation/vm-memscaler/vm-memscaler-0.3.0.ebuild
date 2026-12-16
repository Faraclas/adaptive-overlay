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
	arc-swap@1.9.5
	async-broadcast@0.7.2
	async-channel@2.5.0
	async-executor@1.14.1
	async-io@2.6.0
	async-lock@3.5.0
	async-process@2.6.0
	async-recursion@1.2.0
	async-signal@0.2.15
	async-task@4.8.0
	async-trait@0.1.92
	atomic-waker@1.1.2
	autocfg@1.5.2
	bitflags@2.13.2
	block2@0.6.2
	blocking@1.7.0
	bumpalo@3.20.4
	cfg-if@1.0.5
	cfg_aliases@0.2.2
	clap@4.6.10
	clap_builder@4.6.10
	clap_derive@4.6.9
	clap_lex@1.1.2
	colorchoice@1.0.6
	concurrent-queue@2.5.0
	crossbeam-queue@0.3.14
	crossbeam-utils@0.8.23
	ctrlc@3.5.3
	dispatch2@0.3.1
	endi@1.1.1
	enumflags2@0.7.12
	enumflags2_derive@0.7.12
	equivalent@1.0.3
	errno@0.3.15
	event-listener-strategy@0.5.4
	event-listener@5.4.2
	fastrand@2.5.0
	futures-channel@0.3.34
	futures-core@0.3.34
	futures-io@0.3.34
	futures-lite@2.7.0
	futures-macro@0.3.34
	futures-task@0.3.34
	futures-util@0.3.34
	getrandom@0.4.4
	hashbrown@0.17.2
	heck@0.5.0
	hermit-abi@0.5.3
	hex@0.4.3
	indexmap@2.14.2
	is_terminal_polyfill@1.70.2
	itoa@1.0.19
	js-sys@0.3.107
	ksni@0.3.9
	lazy_static@1.5.1
	libc@0.2.191
	linux-raw-sys@0.12.1
	log@0.4.35
	matchers@0.2.0
	memchr@2.8.3
	memoffset@0.9.1
	nix@0.32.0
	nu-ansi-term@0.50.3
	objc2-encode@4.1.0
	objc2@0.6.5
	once_cell@1.21.4
	once_cell_polyfill@1.70.2
	ordered-stream@0.2.0
	parking@2.2.1
	pastey@0.2.3
	pin-project-lite@0.2.19
	piper@0.2.5
	polling@3.12.0
	proc-macro-crate@3.5.0
	proc-macro2@1.0.107
	quote@1.0.47
	r-efi@7.2.0
	regex-automata@0.4.19
	regex-syntax@0.8.12
	rustix@1.1.6
	rustversion@1.0.23
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.154
	serde_repr@0.1.21
	serde_spanned@0.6.9
	sharded-slab@0.1.7
	signal-hook-registry@1.4.9
	slab@0.4.12
	smallvec@1.16.6
	strsim@0.11.1
	syn@2.0.119
	syn@3.0.10
	task-local@0.1.1
	tempfile@3.27.0
	thread_local@1.1.10
	toml@0.8.23
	toml_datetime@0.6.11
	toml_datetime@1.1.3+spec-1.1.0
	toml_edit@0.22.27
	toml_edit@0.25.21+spec-1.1.0
	toml_parser@1.1.7+spec-1.1.0
	toml_write@0.1.2
	tracing-attributes@0.1.31
	tracing-core@0.1.36
	tracing-log@0.2.0
	tracing-subscriber@0.3.23
	tracing@0.1.44
	uds_windows@1.2.1
	unicode-ident@1.0.27
	utf8parse@0.2.2
	uuid@1.26.1
	valuable@0.1.1
	wasm-bindgen-macro-support@0.2.130
	wasm-bindgen-macro@0.2.130
	wasm-bindgen-shared@0.2.130
	wasm-bindgen@0.2.130
	windows-link@0.101.0
	windows-link@0.2.1
	windows-sys@0.101.0
	windows-sys@0.61.2
	winnow@0.7.15
	winnow@1.0.5
	zbus@5.19.0
	zbus_macros@5.19.0
	zbus_names@4.3.5
	zcheapstr@1.4.0
	zmij@1.0.23
	zvariant@5.15.1
	zvariant_derive@5.15.1
	zvariant_utils@4.2.0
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
IUSE="test tray virtio-mem"
RESTRICT="!test? ( test )"

RDEPEND="
	!virtio-mem? ( app-emulation/libvirt )
	virtio-mem? (
		app-emulation/libvirt[qemu]
		app-emulation/qemu
	)
"

QA_FLAGS_IGNORED="usr/bin/vm-memscaler.*"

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
		$(usev tray)
		$(usev virtio-mem)
	)
	cargo_src_configure
}

src_install() {
	dobin "$(cargo_target_dir)/vm-memscaler"
	systemd_dounit packaging/systemd/vm-memscaler.service

	if use tray; then
		dobin "$(cargo_target_dir)/vm-memscaler-tray"
		systemd_douserunit packaging/systemd/vm-memscaler-tray.service
	fi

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
	if use tray; then
		elog "System tray indicator enabled (vm-memscaler-tray). Enable per user:"
		elog "  systemctl --user enable --now vm-memscaler-tray.service"
	fi
	if use virtio-mem; then
		elog "virtio-mem support is enabled. Guests also require viomem.sys (Windows)"
		elog "or CONFIG_VIRTIO_MEM + CONFIG_MEMORY_HOTPLUG/HOTREMOVE (Linux), plus"
		elog "a NUMA node and <memory model='virtio-mem'> device in domain XML."
	fi
}
