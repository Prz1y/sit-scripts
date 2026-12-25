from pathlib import Path
p=Path(__file__).parent
s=(p/'capture_final_short.py').read_text(encoding='utf-8')
s=s.replace(" -path '*/cases/rebuild_physical_pull' -prune -o -type f",' -type f').replace(" --exclude='*/cases/rebuild_physical_pull'",'')
s=s.replace('item09_short_snapshot.sha256','item09_complete_snapshot.sha256').replace('short_run_final_raw.tgz','complete_run_raw.tgz').replace('captured_short_run_final','captured_complete_run').replace('capture_final_sha256.json','capture_complete_sha256.json')
(p/'capture_completed_round.py').write_text(s,encoding='utf-8')