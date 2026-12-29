# RVY software jobs

Configure the jobs under the Jenkins folder `riscv-rvy` as **Pipeline script
from SCM**, using the same branch of `CTSRD-CHERI/jenkins-scripts` for all three.
Use the paths below as the Jenkins script paths.

| Job | Script path | Input | Downloadable outputs |
| --- | --- | --- | --- |
| `llvm-rvy` | `jobs/riscv-rvy/llvm-rvy.groovy` | Pinned LLVM revision | Ubuntu 24.04 RVY toolchain, `rvy-sdk.tar.xz` |
| `cheribsd-rvy` | `jobs/riscv-rvy/cheribsd-rvy.groovy` | Exact `LLVM_BUILD` | CheriBSD kernel, OpenSBI, SDK and sysroot |
| `spec-rvy` | `jobs/riscv-rvy/spec-rvy.groovy` | Exact `CHERIBSD_BUILD`, licensed `SPEC2006_ISO_URL`, and `SPEC_BENCHMARK` | Purecap `spec2006-rvy.tar.xz` for the selected benchmark |

Build LLVM first, then use that build number for CheriBSD. SPEC reuses the
compiler and sysroot archived together by the selected CheriBSD build. Download
the archives directly from each job's build page under **Build Artifacts**.
Extract the SDK to obtain `rvy-sdk/bin/clang`.

SPEC builds the test workload with stat counters, defaulting to
`462.libquantum`. The single-benchmark default follows the earlier FPGA trial.
The full-suite build hit a compile error in `483.xalancbmk`. The licensed ISO
is used as a build input and is never archived.

The existing `cheribsd-gfe-run-fpga-rvy` job takes its bitstream from the GFE
synthesis Pipeline. Its boot-only path can consume the same kernel and firmware
artifact names from this `cheribsd-rvy` job. Its current SPEC path still reads a
combined historical software build. Switching that path to a separate
`spec-rvy` build requires an additional GFE Pipeline change. The SPEC build
archives the selected CheriBSD build's `boot.sha256` as `spec-boot.sha256` for
that check.
