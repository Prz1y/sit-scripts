import sys
import time
from pathlib import Path

sys.path.insert(0, r"D:\working2\9月\zcode work space")
from deploy_ctyun_20261023 import connect, run

local = Path(__file__).resolve().parent / "build_spdk_perf.sh"
remote = "/root/tools/spdk_setup_20261029_1405"
client = connect("10.8.149.134")
try:
    result = run(client,
        "if test ! -e " + remote + "/configure_attempt1.exit; then cp "
        + remote + "/configure.exit " + remote + "/configure_attempt1.exit; cp "
        + remote + "/configure.log " + remote + "/configure_attempt1.log; fi")
    if result["exit"] != 0:
        raise RuntimeError(result)
    result = run(client,
        "if test ! -e " + remote + "/build_attempt1.exit; then cp "
        + remote + "/configure.exit " + remote + "/configure_attempt2.exit; cp "
        + remote + "/configure.log " + remote + "/configure_attempt2.log; cp "
        + remote + "/build.exit " + remote + "/build_attempt1.exit; cp "
        + remote + "/make_perf.log " + remote + "/make_perf_attempt1.log; fi; "
        + "rm -f " + remote + "/configure.exit " + remote + "/build.exit")
    if result["exit"] != 0:
        raise RuntimeError(result)
    sftp = client.open_sftp()
    sftp.put(str(local), remote + "/build_spdk_perf.sh")
    sftp.chmod(remote + "/build_spdk_perf.sh", 0o700)
    sftp.close()
    result = run(client,
        "bash -n " + remote + "/build_spdk_perf.sh && tmux new-session -d -s spdk_build_retry_20261029 \"bash "
        + remote + "/build_spdk_perf.sh\"")
    if result["exit"] != 0:
        raise RuntimeError(result)
    print("SPDK configure and targeted perf build launched (16 jobs).", flush=True)
    for turn in range(90):
        time.sleep(10)
        result = run(client,
            "if test -f " + remote + "/build.exit; then cat " + remote
            + "/build.exit; tail -30 " + remote
            + "/make_perf.log; else tail -10 " + remote
            + "/build.log; tail -5 " + remote
            + "/make_perf.log 2>/dev/null; echo BUILD_RUNNING; fi")
        output = result["stdout"]
        if "BuildExit=" in output:
            print(output, flush=True)
            if "BuildExit=0" not in output:
                raise RuntimeError("SPDK perf build failed; full output is in build logs.")
            break
        if turn % 3 == 2:
            print(output, flush=True)
    else:
        raise TimeoutError("Build exceeds fifteen minutes; tmux process remains inspectable.")
    result = run(client,
        "test -x /root/spdk/build/bin/spdk_nvme_perf && "
        "cat " + remote + "/perf_file.txt " + remote + "/perf_ldd.txt "
        + remote + "/perf_sha256.txt " + remote + "/perf_help.exit "
        + remote + "/perf_case_options.txt")
    if result["exit"] != 0:
        raise RuntimeError(result)
    print("BINARY SUMMARY\n" + result["stdout"], flush=True)
finally:
    client.close()
