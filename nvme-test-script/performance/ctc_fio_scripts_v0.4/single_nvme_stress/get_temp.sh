#!/bin/bash -e

diskName=$1

function getTemp() {
        while true
        do
                nvme smart-log /dev/${diskName} | grep temperature | awk '{print $(NF-1)}'
                sleep 10
        done
}

getTemp
