#!/usr/bin/env python3
"""Delegate to unmodified memtester after making a sub-page remainder runnable."""
import datetime
import json
import os
from pathlib import Path
import re
import sys


def normalized_arguments(arguments, page_size):
    result = list(arguments)
    if result and re.fullmatch(r'[0-9]+B', result[0]):
        requested = int(result[0][:-1])
        if 0 < requested < page_size:
            result[0] = str(page_size) + 'B'
    return result


def main():
    here = Path(__file__).resolve().parent
    original = here / 'vendor_original/memtester'
    arguments = normalized_arguments(sys.argv[1:], os.sysconf('SC_PAGE_SIZE'))
    if arguments != sys.argv[1:]:
        record = {'time': datetime.datetime.now().astimezone().isoformat(),
                  'reason': 'VENDOR_REMAINDER_BELOW_MEMTESTER_PAGE_MINIMUM',
                  'requested_arguments': sys.argv[1:], 'effective_arguments': arguments,
                  'original_binary': str(original)}
        with (here.parent.parent / 'eccmem_memtester_fixups.jsonl').open('a', encoding='utf-8') as handle:
            handle.write(json.dumps(record) + '\n')
    os.execv(str(original), [str(original)] + arguments)


if __name__ == '__main__':
    main()
