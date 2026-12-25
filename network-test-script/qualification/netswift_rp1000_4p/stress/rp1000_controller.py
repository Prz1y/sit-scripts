#!/usr/bin/env python3
import copy,sys
import controller
_original_targets=controller.targets
def targets(cfg,case):
    if case!='ipv6_tcp_uni':return _original_targets(cfg,case)
    ports=copy.deepcopy(cfg['ports'])
    if len(ports)!=cfg['expected_ipv6_port_count']:raise controller.Blocked('Configured RP1000 test-port count changed')
    for p in ports:
        for role in cfg['hosts']:
            if not p[role].get('ipv6_address'):raise controller.Blocked('IPv6 address missing')
            p[role]['address']=p[role]['ipv6_address']
    return ports
controller.targets=targets
# OS_ONLY_SCOPE: report the excluded BMC check without synthesizing BMC data.
_original_review=controller.review_evidence
def os_only_review(mode,started,cleanup):
    findings=_original_review(mode,started,cleanup)
    findings=[f for f in findings if 'BMC SEL unavailable' not in f.get('reason','')]
    # RP1000_KERNEL_REVIEW: match the actual driver and interface names in retained window logs.
    import re
    for role in ('dut','peer'):
        stops=[c.get('result',{}) for c in cleanup if c.get('role')==role and c.get('action')=='monitoring.stop']
        journal=stops[-1].get('snapshot',{}).get('kernel_journal',{}).get('stdout','') if stops else ''
        related=[l for l in journal.splitlines() if re.search(r'txgbe|ens4f|ens21f|NETDEV WATCHDOG',l,re.I) and re.search(r'\b(error|failed|timeout|timed out|hang|hung|watchdog|fault)\b',l,re.I) and 'disable completion timeout' not in l.lower() and 'module verification failed: signature and/or required key missing - tainting kernel' not in l]
        if related:findings.append({'role':role,'severity':'REVIEW_REQUIRED','reason':'Related RP1000 kernel events require review','lines':related})
    findings.append({'severity':'INFO','reason':'BMC collection excluded by user; OS-only evidence review'})
    return findings
controller.review_evidence=os_only_review

if __name__=='__main__':sys.exit(controller.main())
