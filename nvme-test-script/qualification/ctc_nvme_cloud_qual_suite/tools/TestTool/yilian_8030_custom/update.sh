#!/bin/bash

UPDATE_FLAG="/tmp/hddfw_script_update_flag"
#UPDATE_FLAG="/tmp/hddfw_script_update_dc_flag"

UPDATED_HDD="false"

HDD_COMMAND="./nvme"

DRIVE_LIST_LOG="/tmp/nvme_list.log"


#functions

#return 0 if need update
function is_hdd_need_update() {
	REV=$1
	REV_TARGET=$2

	if [ "$UPDATE_TYPE" = "$TYPE_UPDATE" ]; then
		if [ "$REV" \< "$REV_TARGET" ]; then
			return 0
		fi
	elif [ "$UPDATE_TYPE" = "$TYPE_UNEQUAL" ]; then
		if [ "$REV" != "$REV_TARGET" ]; then
			return 0
		fi
	elif [ "$UPDATE_TYPE" = "$TYPE_FORCE" ]; then
		return 0
	fi

	return 1
}

function do_nvme_reset() {
	nvmepath=$1

	#/dev/nvme0n1  ->/dev/nvme0
	controller=${nvmepath%n*}

	$HDD_COMMAND reset $controller

	if [ $? -ne 0 ]; then
		return 1
	fi

	#sleep 3
}

function do_update_nvme_hdd() {
	NAME=$1	
	FW=$2
	controller=${NAME%n*}
	UPDATED_HDD="true"
	sleep 3
	
	echo Y|$HDD_COMMAND fw-download $NAME -f $FW
	if [ $? -ne 0 ]; then
		return 1
	fi

	sleep 1

	echo Y|$HDD_COMMAND fw-commit $NAME -s 1 -a 3
	if [ $? -ne 0 ]; then
		return 1
	fi

	#do_nvme_reset $NAME

	#sleep 1
}

function process_nvme_hdd() {
	local_hdd=$1
	#echo $local_hdd

	OLD_IFS="$IFS"
	IFS=","
	array=($local_hdd)
	IFS="$OLD_IFS"
	
	hdd_name=${array[0]}
	hdd_model=${array[1]}
	hdd_fw=${array[2]}	

	FW_VER=""
	FW_BIN=""

	# if [[ "${TARGET_ARR_MODELS_UPDATE[@]}" =~ $hdd_model ]]; then
	if [[ "$TARGET_ARR_MODELS_UPDATE" =~ "$hdd_model" ]] || [[ "$hdd_model" =~ "$TARGET_ARR_MODELS_UPDATE" ]]; then
		FW_VER=$TARGET_FW_VER
		FW_BIN=$TARGET_FW_FILE
	else
		return 0
	fi

	is_hdd_need_update "$hdd_fw" "$FW_VER"
	if [ $? -eq 0 ]; then
		do_update_nvme_hdd $hdd_name $FW_BIN
		if [ $? -ne 0 ]; then
			return 1
		fi
	fi
}

function process_nvme_hdds() {

	$HDD_COMMAND list | tee $DRIVE_LIST_LOG

	values=$(awk '

	 /^\/dev\/nvme/{
		if(NF < 13) next;

		{
			printf("%s,%s,%s;",$1,$3,$NF);
		}
	}
	' $DRIVE_LIST_LOG)
	echo $values =================
	if [ -z "$values" ]; then
	    return 0
	fi

	#remove last char
	values=${values%?}
	echo $values

	OLD_IFS="$IFS"
	IFS=";"
	hddarray=($values)
	IFS="$OLD_IFS"
	
	for hdd in "${hddarray[@]}"
    do  
        process_nvme_hdd $hdd
		if [ $? -ne 0 ]; then
			return 1
		fi
    done
}

# main

#abspath="$(readlink -fn $0)"
#WORKDIR="${abspath%/*}"
#WORKDIR="${WORKDIR:-/}"
#cd $WORKDIR
#export LD_LIBRARY_PATH=$WORKDIR/libs:$LD_LIBRARY_PATH

#note
. $PWD/defs
TARGET_FW_FILE=$1
TARGET_FW_VER=$2
TARGET_ARR_MODELS_UPDATE=$3

chmod a+x $HDD_COMMAND


#process nvme hdds
process_nvme_hdds
if [ $? -ne 0 ]; then
	echo "Update failed"
	exit 1
fi

#if update hdd fw, write flag
if [ $UPDATED_HDD = "true" ]; then
	echo "Update success"
	#echo reboot >$UPDATE_FLAG 2>&1
	sleep 10
else
	echo "Not execute update."
fi

#cd - >/dev/null 2>&1
