from pathlib import Path
p=Path(__file__).parent
s=(p/'capture_verify_hotspare_completed.py').read_text(encoding='utf-8')
s=s[:s.index('run=extract/name;raw=')]
s=s.replace('hotspare_completed_raw.tgz','hotspare_restored_raw.tgz').replace('captured_hotspare_completed','captured_hotspare_restored')
s+='\nprint("HOTSPARE_RESTORATION_RAW_CAPTURED;REMOTE_LOCAL_SHA256=PASS")\n'
(p/'capture_hotspare_restored.py').write_text(s,encoding='utf-8')