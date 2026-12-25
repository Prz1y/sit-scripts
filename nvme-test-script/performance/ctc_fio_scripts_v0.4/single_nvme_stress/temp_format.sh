#!/bin/bash -e

#因为采集温度数据时只有一列数据，给数据加上行号，并格式化，方便gnuplot绘图

fileName=`ls *_temp.log`

newFilename=`echo ${fileName} | sed 's/temp/temperature/'`
cat -n ${fileName} | awk '{print $1 ", " $2}' > ${newFilename}
