#!/bin/bash -e

BUSID=$1

function getSpeed() {
        while true
        do
                lspci -s ${BUSID} -vvv | grep Speed | grep LnkSta
                sleep 60
        done
}

getSpeed
