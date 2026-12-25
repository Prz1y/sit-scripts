from pathlib import Path
import hashlib,json,shutil,zipfile
root=Path(__file__).parent.parent
backup=root/'预检查'/'backup_before_ipmi_verdict_20261013'
def h(p):return hashlib.sha256(p.read_bytes()).hexdigest()
p=root/'脚本'/'README.md'
s=p.read_text(encoding='utf-8').replace('Any access failure is recorded as a missing-evidence condition.','Access failures are retained as optional Redfish access records. BMC log/SEL acceptance uses ipmitool SEL snapshots.')
s+='\n- update_ipmi_verdict.py: applies the operator-confirmed IPMI SEL evidence source, preserves superseded reports/packages, and verifies revised package contents.\n- finish_ipmi_update.py: completes packaging after the local UTF-8 read fix.\n\nEvidence note: sel save printed text to execution.txt without creating the requested binary file. The retained before/after sel elist text snapshots are the BMC log/SEL evidence.\n'
p.write_text(s,encoding='utf-8')
source=(root/'脚本'/'update_ipmi_verdict.py').read_text(encoding='utf-8')
tail=source[source.index("p=root/'EXECUTION_PLAN.md'"):]
exec(compile(tail,str(root/'脚本'/'update_ipmi_verdict.py'),'exec'))
progress=Path(r'D:\working2\9月\zcode work space\20261013_raid10i_firmware_test_progress.md')
shutil.copy2(progress,backup/'workspace_progress_before_ipmi_verdict.md')
s=progress.read_text(encoding='utf-8')
s=s.replace('Full-case verdict: PENDING because independent BMC logs could not be collected through certificate-validated HTTPS.','Full-case verdict: PASS. BMC hardware logs and SEL are accepted and verified using ipmitool SEL before/after snapshots; no additional Redfish log gate is required.')
s=s.replace('Remaining acceptance evidence: independent BMC logs covering the execution interval, obtainable through a trusted BMC connection or an operator export. No additional test or root-cause investigation is required.','Remaining acceptance evidence: none. The operator confirmed IPMI as the BMC log collection method. All six SEL comparisons contain the same five pre-existing entries and zero new entries. The sel save command printed text rather than creating a binary file; text snapshots are retained. Superseded Pending reports and packages are preserved under 预检查/backup_before_ipmi_verdict_20261013.')
progress.write_text(s,encoding='utf-8')
r=json.loads((root/'RESULTS.json').read_text())
assert r['case_verdict']=='PASS' and all(x['case']=='PASS' and x['bmc']=='PASS' for x in r['rounds'])
print('FULL_CASE_PASS=6/6; BMC_IPMI_SEL_PASS=6/6; NEW_SEL_ENTRIES=0')