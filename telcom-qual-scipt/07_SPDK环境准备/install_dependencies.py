import sys
import time
from pathlib import Path

sys.path.insert(0, r"D:\working2\9月\zcode work space")
from deploy_ctyun_20261023 import connect, run

local = Path(__file__).resolve().parent / "install_spdk_deps.sh"
remote = "/root/tools/spdk_setup_20261029_1405"
client = connect("10.8.149.134")
try:
    sftp = client.open_sftp()
    sftp.put(str(local), remote + "/install_spdk_deps.sh")
    sftp.chmod(remote + "/install_spdk_deps.sh", 0o700)
    sftp.close()
    result = run(client,
        "bash -n " + remote + "/install_spdk_deps.sh && "
        "tmux new-session -d -s spdk_deps_20261029 \"bash "
        + remote + "/install_spdk_deps.sh\"")
    if result["exit"] != 0:
        raise RuntimeError(result)
    print("Installing the resolved SPDK dependency set.", flush=True)
    for turn in range(24):
        time.sleep(10)
        result = run(client,
            "if test -f " + remote + "/dependencies.exit; then cat " + remote
            + "/dependencies.exit; tail -40 " + remote
            + "/dependencies.log; else tail -8 " + remote
            + "/dependencies.log; echo INSTALL_RUNNING; fi")
        output = result["stdout"]
        if "DependencyInstallExit=" in output:
            print(output, flush=True)
            if "DependencyInstallExit=0" not in output:
                raise RuntimeError("SPDK dependency installation failed.")
            break
        if turn % 2 == 1:
            print(output, flush=True)
    else:
        raise TimeoutError("Dependency installation exceeds four minutes; tmux run remains inspectable.")
finally:
    client.close()
