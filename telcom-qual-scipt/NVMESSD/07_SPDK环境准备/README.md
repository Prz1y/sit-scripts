# SPDK build and device preparation

Retained case helpers for retrieving, building and deploying SPDK. Read the fixed case paths and target definitions in the selected helpers before using them. Device binding and restoration change the OS driver's ownership of the specified devices.

## How to use

Start with the build prerequisites, source checkout and build scripts on the assigned test host. Then use the case configuration and bind/restore path selected by the workbook. Keep the build files and corresponding recorded evidence together.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [install_dependencies.py](install_dependencies.py) | Controller helper for the recorded dependency installation. | Review the assigned host and approved dependency action before use. |
| [install_python_build_deps.sh](install_python_build_deps.sh) | Installs Python prerequisites of the original SPDK build. | Run on the designated build machine with the expected package source. |
| [install_spdk_deps.sh](install_spdk_deps.sh) | Installs runtime/build dependencies for the recorded SPDK setup (`dnf`/`yum` on Fedora/RHEL/CTYOS, `apt-get` fallback on Debian/Ubuntu). | Use the build host and setup paths selected by the case. Logs to `$LOG_DIR/dependencies.log` and writes exit code to `$LOG_DIR/dependencies.exit`. |
| [clone_spdk.sh](clone_spdk.sh) | Retrieves SPDK source into the recorded checkout location. | Confirm the source revision and destination before running on the build host. |
| [submit_and_follow_clone.py](submit_and_follow_clone.py) | Submits and monitors the remote source checkout step. | Run from the case controller with its matching host settings if using remote checkout. |
| [build_spdk_perf.sh](build_spdk_perf.sh) | Builds the SPDK NVMe performance application and records build/hash evidence. | Run in the case's build environment after source and dependencies are ready. |
| [run_spdk_build.py](run_spdk_build.py) | Orchestrates the recorded SPDK build from the controller. | Configure the approved test host and output path before use. |
| [configure_spdk_target.sh](configure_spdk_target.sh) | Prepares the selected test host and SPDK layout. | Review the case-specific environment and BDF settings before using this setup step. |
| [configure_spdk_target.py](configure_spdk_target.py) | Drives the target configuration step from the controller. | Use with the matching remote shell step and assigned host settings. |
| [bind_spdk_target.sh](bind_spdk_target.sh) | Binds the recorded target to the selected userspace driver. | Resolve the target BDF live and use the matching SPDK build and driver. |
| [restore_spdk_target.sh](restore_spdk_target.sh) | Restores the recorded device binding after SPDK use. | Run on the same test host for the same identified target when the case is complete. |

## Distro packages (`install_spdk_deps.sh`)

- **Fedora/RHEL/CTYOS (`dnf` / `yum`)**: `CUnit-devel`, `json-c-devel`, `libcmocka-devel`, `meson`, `nasm`, `ninja-build`, `python3-pexpect`, `python3-pyelftools`, `uuid-devel`, `help2man` (keeps original `--exclude` list for `python3`/`openssl`/`ncurses`; `dnf` uses `--setopt=install_weak_deps=False`).
- **Debian/Ubuntu (`apt-get --no-install-recommends`)**: `libcunit1-dev`, `libjson-c-dev`, `libcmocka-dev`, `meson`, `nasm`, `ninja-build`, `python3-pexpect`, `python3-pyelftools`, `uuid-dev`, `help2man`.
