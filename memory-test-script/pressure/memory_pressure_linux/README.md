# Linux memory pressure test package

Release 2026-11-25

Run each applicable case separately on an assigned Linux test server. The launcher checks the target, starts one case in tmux, and saves the workload, CPU and memory samples, and OS and BMC evidence in a new run folder.

## 1. Select the case

The mapping below comes from the `内存兼容性测试用例` sheet in `副本内存兼容性测试用例-国产-通用-V2.61.xlsx`.

| Worksheet row and case | Applies to | Package command | Formal workload |
| --- | --- | --- | --- |
| Row 49 · `HG&LX&ZX_SIT_Compatibility_Memory_00008.01` | General Linux memory pressure | `memtester` | 3 h with one worker per CPU in the selected core count |
| Row 51 · `HG_SIT_Compatibility_Memory_00009.01` | General / Sangfor where assigned | `eccmem` | 3 h with half the physical core count as vendor `--p_num` |
| Row 53 · `HG_SIT_Compatibility_Memory_00010.01` | Hygon general Linux | `stressapptest` | 3 h at full population. Use the 2 h supplement when an applicable insertion pattern runs at a higher rate |

Use the higher frequency supplement under row 51 as well when its condition applies. Set and record the actual high frequency DIMM population before that run. It has a separate result directory.

A 60 s smoke run checks startup, monitoring, and cleanup. The formal modes use 10,800 s or 7,200 s according to the row.

## 2. Extract and identify the target

Copy the compressed package to a dedicated directory on the assigned test host. Use a Linux path without spaces for eccmem and its kernel module build. Run from a root shell on the test host.

~~~bash
tar -xzf memory_pressure_linux_20261125.tar.gz
cd memory_pressure_linux
sha256sum --check SHA256SUMS
cp -n target.example.json target.json
${EDITOR:-vi} target.json
~~~

Set these values from the test assignment. The template count `0` must be replaced.

| Key | Value to enter |
| --- | --- |
| `expected_serial` | System serial number |
| `expected_memory_part` | Exact DIMM part number for the test population |
| `expected_dimm_count` | Number of populated DIMMs expected for this configuration |

Check the installed DIMMs, transfer rate, CPU topology, and available memory before starting. The wrapper checks the serial, part number and populated count. Compare configured speeds and slot population with the case sheet and the machine's insertion diagram.

~~~bash
dmidecode -s system-serial-number
dmidecode -t 17
lscpu
free -h
ipmitool sel elist
~~~

Common dependencies are Python 3.8 or newer, Bash, `tmux`, `dmidecode`, `lscpu`, `ps`, `top`, `ipmitool`, `dmesg`, `flock`, `sha256sum` and `tar`. The host needs a readable system journal or `/var/log/messages` / `/var/log/syslog`. Confirm the host is available for full system load.

When SEL is accessible in-band, `ipmitool sel elist` is sufficient. For remote BMC access, provide the assigned BMC address and credentials in the root shell. Match the BMC FRU to the test server before using it as evidence.

~~~bash
read -r -p 'BMC host: ' BMC_HOST
read -r -p 'BMC user: ' BMC_USER
read -r -s -p 'BMC password: ' IPMI_PASSWORD
printf '\n'
export BMC_HOST BMC_USER IPMI_PASSWORD
ipmitool -I lanplus -H "$BMC_HOST" -U "$BMC_USER" -E fru print 0
ipmitool -I lanplus -H "$BMC_HOST" -U "$BMC_USER" -E sel elist
~~~

The detached tmux server inherits the invoking environment. The suite uses `ipmitool -E` so no password is part of a recorded command. Use the same configured shell for further preflight or launch commands. Unset `IPMI_PASSWORD` when finished with that shell.

## 3. Apply and record the BIOS profile

For a formal run, use the case sheet's tightened memory error management settings before launching. Record the configured BIOS fields and the actual DIMM configuration with the run evidence.

| BIOS setting | Value |
| --- | --- |
| MCA error count control | `1` |
| Funnel time | `0` |
| Memory CE small storm time | `0` |

The formal flag `--bios-configured` records operator confirmation of this setup. Configure and verify the settings in BIOS first. Repeat the configuration checks after any change of DIMM population or BIOS profile.

## 4. Run memtester for row 49

The wrapper prefers `MEMTESTER_BIN`, then the installed `memtester`, then the supplied x86_64 4.3.0 binary. To compile the exact source version named in the case, build the included source in the test workspace. This requires a native C compiler and `make`.

~~~bash
mkdir -p build
tar -xzf tools/sources/memtester-4.3.0.tar.gz -C build
make -C build/memtester-4.3.0
export MEMTESTER_BIN="$PWD/build/memtester-4.3.0/memtester"
~~~

An installed compatible version at least 4.3.0 can be selected the same way. On a non-x86_64 host, use a native build or installed binary. Preflight records the chosen file, version evidence and hash.

The worksheet says CPU core count. The retained case-named shell script implements that count with `nproc`. To reproduce that method, the wrapper defaults to online logical CPUs for `formal`. If the test assignment specifies physical cores, use `--memtester-cpu-basis=physical` in the commands below. Record both hardware counts and the chosen basis. A dual socket host with 192 physical cores and 384 online logical CPUs therefore uses 384 workers for `logical` and 192 for `physical`.

~~~bash
python3 memory_suite.py preflight --case memtester --mode formal --memtester-cpu-basis logical
bash launch.sh memtester smoke --memtester-cpu-basis=logical
# Review the smoke result before starting the formal run.
bash launch.sh memtester formal --bios-configured --memtester-cpu-basis=logical
~~~

Without an explicit selection, smoke uses physical cores. Smoke assigns at most 64 MiB per worker. Formal memory is divided among workers from a target of about 94% of installed memory, capped by available memory minus a 1 GiB reserve. The wrapper stops before allocation if the plan cannot cover 90% of installed memory. Each worker invokes the selected binary with a MiB size and iteration count `0`. The runner supervises the full interval and then stops its process groups.

For review, check `process_results.json` for all expected workers and full duration. Check the `tool_*.log` files for successful buffer lock and tool failures. Use `usage.jsonl` and `top_*.txt` to confirm the worker count and steady CPU and memory utilization of at least 90%. Check OS, BIOS and BMC evidence and confirm the system remained responsive.

The unchanged case-named launcher is in `reference/Memtester_Stress_Test_Linux_HE.sh` for assignments requiring that exact entry point. Its `3` argument means three hours. It saves baselines and then clears OS logs, can clear SEL, and has a name-based fallback on interrupt. Use the supervised entry point above for the normal reusable workflow. If using the reference directly, follow the assignment's log handling authorization and confirm no other workload is present.

## 5. Run eccmem for row 51

The supplied `tools/eccmem/` is the retained vendor eccmem 1.2 tree used on the original x86_64 project. Its Python source and memtester binary are preserved. `Sangfor_loading_0830.tar.gz` is the distribution name in the case sheet. If the assignment requires that exact distribution, obtain it from the approved vendor source before replacing the tested tool version.

Create a virtual environment and install the vendor's dependencies. Use your approved Python repository or wheelhouse.

~~~bash
python3 -m venv .venv
.venv/bin/python3 -m pip install -r tools/eccmem/requirements.txt PyYAML
# For an offline repository containing compatible wheels, use this instead.
# .venv/bin/python3 -m pip install --no-index --find-links /path/to/wheelhouse -r tools/eccmem/requirements.txt PyYAML
~~~

If a working `kkmmap` is already loaded, record the current kernel and `/dev/kkmmap` and proceed to preflight. Otherwise install the build files for the exact running kernel and compile from the supplied sources. Keep the compile output outside the vendor tree. Run the identity and occupancy preflight for `memtester` before adding compile or module load work to the host.

~~~bash
python3 memory_suite.py preflight --case memtester
uname -r
lsmod | grep '^kkmmap' || true
ls -l /dev/kkmmap 2>/dev/null || true
~~~

Build and load only if needed. Check `vermagic` against the running kernel before `insmod`. Keep the module build and load output with the preparation evidence.

~~~bash
set -o pipefail
kernel_build="/lib/modules/$(uname -r)/build"
test -d "$kernel_build"
mkdir -p build
module_dir=$(mktemp -d "$PWD/build/kkmmap.XXXXXX")
cp tools/eccmem/kkmmap/{Makefile,kkmmap.c,kkmmap.h,memmap.c} "$module_dir/"
make -C "$kernel_build" M="$module_dir" modules 2>&1 | tee "$module_dir/build.log"
modinfo -F vermagic "$module_dir/kkmmap.ko" | tee "$module_dir/vermagic.txt"
# After confirming the kernel matches and the module is not already loaded:
insmod "$module_dir/kkmmap.ko"
test -c /dev/kkmmap
~~~

The launcher automatically uses `.venv/bin/python3` when present. Use that same interpreter for direct preflight.

~~~bash
.venv/bin/python3 memory_suite.py preflight --case eccmem
bash launch.sh eccmem smoke
# Review the smoke result before starting the formal run.
bash launch.sh eccmem formal --bios-configured
~~~

The runner passes `--p_num <half of physical cores> --always True`. With 192 physical cores it passes `96`. The wrapper uses a per-run vendor work directory and preserves `scan_time=1` so the memory allocation and physical scan stages run. A compatibility adapter in that work directory rounds a positive sub-page remainder request up to a single testable page and logs any change in `eccmem_memtester_fixups.jsonl`.

Review `eccmem_evidence.json` and `vendor_logs/`. Confirm the memtester stage ran and check planned, started, and completed chunk counts for a full physical scan. The vendor discards successful memtester stdout. Review the independent OS and BMC evidence for CE and UE. If a scan was incomplete, retain the full record for review.

After the case, restore the original module state within the authorized test scope. If you loaded `kkmmap` only for this test, confirm the runner and its children are gone and the device has no other users before `rmmod kkmmap`. Use the supported module build for the current kernel if loading is rejected.

## 6. Run stressapptest for row 53

Build the included upstream v1.0.11 source on the Linux target. The helper needs `gcc`, `g++`, `make`, `tar`, `sha256sum` and `flock`. It checks the assigned host and occupancy, verifies the source, then builds locally. Look in `build_logs/` for the complete compile output, version and return code. If a case-compatible binary already exists, set `SAT_BIN` to its absolute path.

~~~bash
bash build_stressapptest.sh
python3 memory_suite.py preflight --case stressapptest
bash launch.sh stressapptest smoke
# Review the smoke result before starting the formal run.
bash launch.sh stressapptest formal --bios-configured
~~~

The formal command is equivalent to `stressapptest -i <physical_cores> -C <physical_cores> -W -M <MiB> -s 10800`. The wrapper calculates about 94% of total memory for `-M`, verifies availability before launch, and uses up to 8 GiB for smoke. It keeps the tool's timer separate from startup and cleanup. On hosts with many cores and a large memory allocation, allow additional time for initialization.

For the required higher frequency supplement, first verify the new insertion pattern and configured rate, update `target.json`, and repeat preflight.

~~~bash
python3 memory_suite.py preflight --case stressapptest --mode highfreq
bash launch.sh stressapptest highfreq --bios-configured
~~~

Review the tool's `Status: PASS`, exit code, time and hardware incident counters together. A `User exiting early` marker needs review even if there is a `PASS` line. The case asks for CPU and memory utilization near 100%. Use `timed_utilization.json` for the actual timed portion and inspect dips rather than treating the wrapper's 90% alert threshold as the worksheet verdict. Confirm memory fell after exit in `memory_release.json` and review OS and BMC records.

## 7. Monitor, stop, and archive

`launch.sh` prints the tmux socket and the launcher log path. Use that exact log to find the run directory, then follow the utilization samples. The launcher directs stdout to the log, so an attached tmux pane may show no scrolling output.

~~~bash
session=memory_memtester_YYYYMMDD_HHMMSS    # Replace with the printed session name.
launcher_log="$PWD/launcher_logs/$session.log"
tail -n 30 "$launcher_log"
run_dir=$(sed -n 's/^Evidence: //p' "$launcher_log" | head -n 1)
test -d "$run_dir" && tail -n 10 "$run_dir/usage.jsonl"
~~~

Check that `usage.jsonl` is growing and that worker counts and capacity agree with the selected case. For stressapptest, `tool_01.log` shows the SAT countdown after startup.

To stop this run cleanly, send an interrupt to its own tmux session. Let the runner finish log collection and confirm cleanup before starting another case.

~~~bash
tmux -L "$session" send-keys -t "$session" C-c
tail -n 30 "$launcher_log"
cat "$run_dir/summary.json"
~~~

| Output | What it records |
| --- | --- |
| `invocation.json`, `preflight.json`, `tool_versions.json`, `dimms.txt` | Command, target, CPU topology, DIMM inventory, tool versions and hashes |
| `process_results.json`, `tool_*.log`, `usage.jsonl`, `top_*.txt` | Full workload command and output, timing, exits, sampled utilization and process counts |
| `before/`, `after/`, `live_dmesg.log` | OS and SEL baseline, final records and continuous kernel capture |
| `error_candidates.txt`, `sel_new_events.txt`, `sel_missing_baseline_events.txt` | Review candidates, added/replaced SEL entries and continuity gaps |
| `eccmem_evidence.json`, `timed_utilization.json`, `memory_release.json` | Case-specific records described above |
| `summary.json` | Execution status, duration and outstanding issues |

`PREFLIGHT_COMPLETE` confirms readiness. `EXECUTION_COMPLETE` confirms the run finished with no issues found by the wrapper. `BLOCKED` identifies a setup issue. `INCOMPLETE` identifies an interrupted or prematurely ended run. `REVIEW_REQUIRED` identifies an evidence or workload deviation to examine. Apply the workbook verdict after reviewing the case evidence.

Keep the full result folder, launcher log, setup evidence and BIOS screenshots for the applicable run. Use a timestamped archive name. Transfer it to the workstation and compare SHA-256 against the server copy.

~~~bash
serial=$(dmidecode -s system-serial-number)
dimm_part=$(python3 -c 'import json; print(json.load(open("target.json", encoding="utf-8-sig"))["expected_memory_part"].strip())')
archive="$PWD/${serial}_${dimm_part}_$(basename "$run_dir")_$(date +%Y%m%d_%H%M%S).tar.gz"
test ! -e "$archive" &&
  tar -czf "$archive" -C "$PWD" "${run_dir#"$PWD/"}" "${launcher_log#"$PWD/"}" &&
  sha256sum "$archive" > "$archive.sha256"
~~~

## 8. Review exceptions and reruns

- **ECC event during tightened testing.** Preserve OS, BIOS and BMC evidence and stop subsequent cases. Follow the worksheet's default BIOS retest branch. If ECC persists at defaults, the worksheet specifies failure. If it clears at defaults, follow the worksheet's project escalation and trial production path.
- **Baseline lost, SEL entry change, or noise from another subsystem.** Inspect the original log, timestamp and device source. Retain the record and document attribution before the verdict.
- **Occupied host or identity mismatch.** Check the assignment, serial, DIMM part and count and active jobs. Resolve ownership before retrying.
- **`Cannot confirm memtester version` or insufficient memory.** Select the correct native build with `MEMTESTER_BIN`, verify host memory availability and worker count, then rerun preflight.
- **`Missing /dev/kkmmap` or import errors.** Verify the kernel-specific module, virtual environment, and vendor requirements, then repeat the eccmem preflight.
- **`BMC SEL read failed`.** Recheck in-band IPMI or use the assigned remote BMC and verify its product serial. Repeat preflight after SEL is readable.
- **Zero or stale utilization samples.** Check the launcher log and process evidence for startup failures. Keep the interrupted run separate from a new run.

## 9. Source and verification

The execution wrapper, launch method and vendor eccmem payload come from the local `memory_suite_20261118` used on the Hygon Linux test project. The archived November 19 runs record a full 3 h memtester run, a full 3 h eccmem run with one completed read scan, and a full 3 h stressapptest run. The stressapptest review retained one timed CPU sample below 90%. The historical runs establish tool execution on that platform, and the original evidence determines each run's result.

The package includes the [memtester 4.3.0 source hash from the OpenEmbedded recipe](https://raw.githubusercontent.com/openembedded/meta-openembedded/morty/meta-oe/recipes-benchmark/memtester/memtester_4.3.0.bb) and the [upstream stressapptest v1.0.11 release](https://github.com/stressapptest/stressapptest/releases/tag/v1.0.11). `tools/sources/*.provenance.json` records both source archives. `vendor_integrity.json` checks the included tool files before execution. `SHA256SUMS` covers the distributed files. `target.json` is created on the test host for its assigned configuration.
