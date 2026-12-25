天翼云重启循环脚本（密码卡版）

文件说明
- ctyun_cycle_launch.sh：循环测试主控，支持密码卡性能测试及重启后恢复。
- ctyun_system_check.sh：采集并检查系统日志、磁盘/RAID、网络和 PCIe 等状态。
- ctyun_system_info.sh：采集整机硬件信息，用于不同启动轮次之间比较。
- enccard_load.sh：加载密码卡内核驱动和 ioctl 接口模块。

运行依赖
- 密码卡性能测试由服务器已有的 /usr/local/bin/bench 执行，本压缩包不包含该程序。
- 密码卡驱动模块需已安装在当前内核对应的 /lib/modules 路径下。
- 主控脚本会按原有流程调整 tty1 自动登录和 /etc/profile，以便重启后续跑。
