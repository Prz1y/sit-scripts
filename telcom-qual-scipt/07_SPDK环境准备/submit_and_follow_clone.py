import sys
import time
from pathlib import Path

sys.path.insert(0, r"D:\working2\9月\zcode work space")
from deploy_ctyun_20261023 import connect, run

local = Path(__file__).resolve().parent / "clone_spdk.sh"
remote = "/root/tools/spdk_setup_20261029_1405"
client = connect("10.8.149.134")
try:
    result = run(client,
        "test ! -e /root/spdk && test ! -e " + remote
        + " && mkdir -p " + remote + " && echo paths_clear")
    if result["exit"] != 0:
        raise RuntimeError(result)
    sftp = client.open_sftp()
    sftp.put(str(local), remote + "/clone_spdk.sh")
    sftp.chmod(remote + "/clone_spdk.sh", 0o700)
    sftp.close()
    result = run(client, "bash -n " + remote + "/clone_spdk.sh && tmux new-session -d -s spdk_clone_20261029 \"bash " + remote + "/clone_spdk.sh\"")
    if result["exit"] != 0:
        raise RuntimeError(result)
    print("Clone launched: official SPDK v26.05, /root/spdk", flush=True)
    for turn in range(24):
        time.sleep(10)
        result = run(client,
            "if test -f " + remote + "/clone.exit; then cat " + remote
            + "/clone.exit; tail -25 " + remote + "/clone.log; else tail -5 "
            + remote + "/clone.log; echo CLONE_RUNNING; fi")
        output = result["stdout"]
        if "CloneExit=" in output or "Refusing to overwrite" in output:
            print(output, flush=True)
            break
        if turn % 2 == 1:
            print(output, flush=True)
    else:
        raise TimeoutError("Clone exceeded four minutes; tmux run remains inspectable.")
finally:
    client.close()
