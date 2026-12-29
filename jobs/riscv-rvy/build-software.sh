#!/usr/bin/env bash
set -euo pipefail

cheribuild_revision=c7cc57c3c40259d491c8682cc4f332762dcce164
llvm_revision=d7b9616b87e2c5a605a5cb3241d269f136a4a485
cheribsd_revision=bfaee654f98b2b68ffe550434c1153e8ac972712
opensbi_revision=03d9696f100369e8aca2eef65b24d137d3e43ab9

git clone --no-checkout https://github.com/CTSRD-CHERI/cheribuild.git cheribuild
git -C cheribuild checkout --detach "$cheribuild_revision"

mode=${1:?Expected llvm, cheribsd, or spec}
mkdir rvy-artifacts out
build=(python3 cheribuild/cheribuild.py --source-root "$PWD/src" --build-root "$PWD/build" --output-root "$PWD/out")
rootfs="$PWD/out/rootfs-rvy"
rootfs_option=(--cheribsd-riscv64y-purecap/install-directory "$rootfs")

case "$mode" in
    llvm)
        "${build[@]}" rvy-llvm --rvy-llvm/git-revision "$llvm_revision"
        tar -C out -cJf rvy-artifacts/rvy-sdk.tar.xz rvy-sdk
        printf 'cheribuild %s\nLLVM %s\n' "$cheribuild_revision" "$llvm_revision" > rvy-artifacts/llvm-revisions.txt
        ;;
    cheribsd)
        grep -Fx "cheribuild $cheribuild_revision" inputs/llvm-revisions.txt
        grep -Fx "LLVM $llvm_revision" inputs/llvm-revisions.txt
        tar -C out -xf inputs/rvy-sdk.tar.xz
        # The pinned cheribuild RVY target uses the right compiler and ABI but
        # inherits the generic firmware address. Link this firmware for GFE.
        python3 - <<'PY'
from pathlib import Path

path = Path("cheribuild/pycheribuild/projects/cross/opensbi.py")
source = path.read_text()
before, sep, rvy = source.partition("class BuildRVYOpenSBI(BuildAllianceOpenSBI):")
if not sep:
    raise SystemExit("Expected the pinned RVY OpenSBI target")
anchor = "    def _qemu_install_dir(self) -> Path:\n"
if anchor not in rvy:
    raise SystemExit("Could not locate the RVY OpenSBI setup")
rvy = rvy.replace(anchor, '    def setup(self):\n        super().setup()\n        self.make_args.set(FW_TEXT_START="0xC0000000")\n\n' + anchor, 1)
path.write_text(before + sep + rvy)
PY

        "${build[@]}" -d --no-include-toolchain-dependencies cheribsd-mfs-root-kernel-riscv64y-purecap \
            "${rootfs_option[@]}" --cheribsd/git-revision "$cheribsd_revision" \
            --cheribsd-mfs-root-kernel-riscv64y-purecap/kernel-config RVY-PURECAP-PRIME-NODEBUG
        "${build[@]}" rvy-opensbi-baremetal-riscv64y-purecap \
            --cheri-alliance-opensbi/git-revision "$opensbi_revision" \
            --rvy-opensbi/fw-jump-addr 0xC0200000

        kernels=(out/kernel-*.RVY-PURECAP-PRIME-NODEBUG)
        test "${#kernels[@]}" -eq 1
        cp "${kernels[0]}" rvy-artifacts/kernel.elf
        mapfile -t firmware < <(find out -type f -name fw_jump.elf)
        test "${#firmware[@]}" -eq 1
        cp "${firmware[0]}" rvy-artifacts/fw_jump.elf
        cp inputs/rvy-sdk.tar.xz rvy-artifacts/
        tar -C out -cJf rvy-artifacts/rvy-sysroot.tar.xz \
            rootfs-rvy/lib rootfs-rvy/usr/include rootfs-rvy/usr/lib rootfs-rvy/usr/libdata
        printf 'cheribuild %s\nLLVM %s\nCheriBSD %s\nOpenSBI %s\n' \
            "$cheribuild_revision" "$llvm_revision" "$cheribsd_revision" "$opensbi_revision" > rvy-artifacts/revisions.txt
        printf 'LLVM build %s\n' "$LLVM_BUILD" >> rvy-artifacts/revisions.txt
        (cd rvy-artifacts && sha256sum kernel.elf fw_jump.elf > boot.sha256)
        ;;
    spec)
        grep -Fx "cheribuild $cheribuild_revision" inputs/revisions.txt
        grep -Fx "LLVM $llvm_revision" inputs/revisions.txt
        grep -Fx "CheriBSD $cheribsd_revision" inputs/revisions.txt
        tar -C out -xf inputs/rvy-sdk.tar.xz
        tar -C out -xf inputs/rvy-sysroot.tar.xz

        [[ ${SPEC2006_ISO_URL:-} == https://* ]]
        # The pinned cheribuild working set. Keep Xalanc selectable for retesting.
        candidates=(401.bzip2 445.gobmk 456.hmmer 458.sjeng 462.libquantum 464.h264ref 471.omnetpp 473.astar 483.xalancbmk)
        exclusions="${SPEC_EXCLUDE-483.xalancbmk}"
        IFS=, read -r -a skipped <<< "${exclusions//[[:space:]]/}"
        for name in ${skipped[@]+"${skipped[@]}"}; do
            if [[ " ${candidates[*]} " != *" $name "* ]]; then
                echo "Unknown SPEC exclusion: $name" >&2
                exit 1
            fi
        done
        benchmarks=()
        for name in "${candidates[@]}"; do
            if [[ " ${skipped[*]-} " != *" $name "* ]]; then
                benchmarks+=("$name")
            fi
        done
        if [[ -z ${benchmarks[*]-} ]]; then
            echo 'SPEC_EXCLUDE removes all benchmarks' >&2
            exit 1
        fi
        printf 'Building SPEC benchmarks: %s\n' "${benchmarks[*]}"
        curl --fail --silent --show-error --proto '=https' --output spec2006.iso -- "$SPEC2006_ISO_URL"
        spec_build=("${build[@]}" --no-include-toolchain-dependencies spec2006-riscv64y-purecap
            "${rootfs_option[@]}" --spec2006/iso-path "$PWD/spec2006.iso" --spec2006/workload test
            --spec2006-riscv64y-purecap/install-directory "$PWD/spec2006-rvy" --with-libstatcounters)
        # The pinned test suite configures all targets. Pass only the selected targets to CMake.
        "${spec_build[@]}" --skip-build --skip-install
        cmake --build build/spec2006-riscv64y-purecap-build --target "${benchmarks[@]}" --parallel
        "${spec_build[@]}" --skip-build
        tar -C spec2006-rvy -cJf rvy-artifacts/spec2006-rvy.tar.xz "${benchmarks[@]}"
        (cd rvy-artifacts && sha256sum spec2006-rvy.tar.xz > spec2006.sha256)
        cp inputs/boot.sha256 rvy-artifacts/spec-boot.sha256
        cp inputs/revisions.txt rvy-artifacts/spec-revisions.txt
        {
            printf 'cheribsd-rvy #%s\n' "$CHERIBSD_BUILD"
            printf 'benchmark %s\n' "${benchmarks[@]}"
        } > rvy-artifacts/spec-build.txt
        ;;
    *)
        echo "Unknown RVY software build mode: $mode" >&2
        exit 1
        ;;
esac
