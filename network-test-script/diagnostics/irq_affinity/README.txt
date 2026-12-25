测试方案一 （使用附件里的脚本。注意，附件中的3个脚本放在同一个文件夹下使用）：
1．	运行./show_irq_affinity.sh 网卡名； (如: ./show_irq_affinity.sh enp49s0f0； 该命名输出的网卡对应的是16进制数) ；或者找到网卡对应的numa上的core也可以；
2．	运行./set_irq_affinity_cpulist.sh  xxx  网卡； （xxx  是要绑的网卡所在numa上的核，如set_irq_affinity_cpulist.sh 0-16 enp33s0f0 ）
3．	说明common_irq_affinity.sh脚本是依赖脚本，不用执行；

测试方案二：
1．	查看网卡对应的numa；cat /sys/class/net/enp97s0f1网卡名/device/numa_node
2．	假设1中输出网卡对应numa值落在0~3范围，则在内核参数追加：isolcpus=32-63,96-127 (说明，如果开了SMT，则加上逗号后的96-127；如果SMT OFF的，则不需要【,96-127】) 
3．	假设1中输出网卡的对numa值落在4~7范围，则在内核参数追加：isolcpus=0-31,64-95 (说明，如果开了SMT，则加上逗号后的64-95；如果SMT OFF的，则不需要【,64-95】)
