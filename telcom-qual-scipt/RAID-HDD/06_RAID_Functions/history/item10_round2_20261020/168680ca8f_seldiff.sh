#!/bin/bash
S=${1:-4}
diff /root/raid10i_item10_os_20261020/final_verify/sel_final.txt /root/raid10i_item10_os_20261020/oob_s$S/sel_now.txt | grep "^>"
