#!/bin/bash
set -u
export LC_ALL=C
ps3cli /c1 /v1 show all
ps3cli /c1 /v1 delete help
ps3cli /c1 add vd help
ps3cli /c1 /e65 /s6 set jbod help
ps3cli /c1 /e65 /s6 set good help
ps3cli /c1 set jbod help
