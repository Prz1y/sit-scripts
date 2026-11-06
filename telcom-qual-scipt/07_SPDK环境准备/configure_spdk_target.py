import sys
from pathlib import Path

sys.path.insert(0, r"D:\working2\9月\zcode work space")
from deploy_ctyun_20261023 import connect, run

local = Path(__file__).resolve().parent / "configure_spdk_target.sh"
remote = "/root/tools/spdk_setup_20261029_1405"
client = connect("10.8.149.134")
try:
    sftp = client.open_sftp()
    sftp.put(str(local), remote + "/configure_spdk_target.sh")
    sftp.chmod(remote + "/configure_spdk_target.sh", 0o700)
    sftp.close()
    result = run(client,
        "bash -n " + remote + "/configure_spdk_target.sh && "
        + "bash " + remote + "/configure_spdk_target.sh")
    print(result["stdout"])
    print("EXIT", result["exit"])
    if result["exit"] != 0:
        raise RuntimeError("Target-only SPDK setup did not complete.")
finally:
    client.close()
