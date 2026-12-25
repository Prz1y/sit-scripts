# AVL launcher

The executable script here belongs to the parent Hygon AVL toolkit. Keep the `bin/` placement in the complete runtime package.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [run-avl-stream](run-avl-stream) | Selects one online logical CPU per physical core, sets `OMP_NUM_THREADS`, `OMP_DYNAMIC=FALSE`, `O64_OMP_AFFINITY_MAP`, and `LD_LIBRARY_PATH`, and runs `$kit/hygon-stream/opencc/opencc-multi-640373721`. | Used by `../run-avl-stream-capture.sh`. Accepts optional `--show-placement` to print topology/affinity without launching STREAM. |
