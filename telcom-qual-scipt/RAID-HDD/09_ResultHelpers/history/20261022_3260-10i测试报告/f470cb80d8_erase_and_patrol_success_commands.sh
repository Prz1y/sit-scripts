#!/bin/bash
# Executed successful CLI commands. Prepare and identify the temporary VD first.
# Erase destroys data. This list does not recreate fixtures or substitute for completion checks.
ps3cli /c1 /v0 start erase simple
ps3cli /c1 /v0 show erase
ps3cli /c1 pause patrolread
ps3cli /c1 show patrolread
ps3cli /c1 resume patrolread
ps3cli /c1 show patrolread
ps3cli /c1 /e65 /sall show patrolread
