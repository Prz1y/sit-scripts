import copy,json,pathlib,sys,unittest
from unittest.mock import patch

ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from lib import monitoring,traffic
try:
    import controller
except ImportError:
    controller=None

class ReviewRegressionTests(unittest.TestCase):
    def test_requested_interfaces_do_not_include_management(self):
        ip={'exit_code':0,'stdout':json.dumps([{'ifname':'test0'},{'ifname':'management0'}]),'stderr':''}
        with patch.object(monitoring,'_run',return_value=ip),patch.object(monitoring.shutil,'which',return_value=None),patch.object(monitoring,'_softnet',return_value={}),patch.object(monitoring,'_read_text',return_value=''):
            result=monitoring.snapshot({'interfaces':['test0']})
        self.assertEqual([x['ifname'] for x in result['interfaces']['links']],['test0'])

    def test_rdma_silence_does_not_increase_measured_seconds(self):
        runtime={'spec':{'kind':'rdma','duration_seconds':30},'first_report_at':0,'last_report_at':5,'sample_stats':{'sample_count':2,'total_sample_seconds':5}}
        self.assertEqual(traffic._job_measured(runtime,100),5)
        self.assertIsNotNone(traffic.rdma_coverage_error(runtime,100))

    def test_rdma_batched_timing_is_not_accepted(self):
        runtime={'spec':{'kind':'rdma','duration_seconds':30},'rdma_timing_ambiguous':True,'last_report_at':30,'sample_stats':{'sample_count':7,'total_sample_seconds':30}}
        self.assertIn('ambiguous',traffic.rdma_coverage_error(runtime,30))

    def test_rdma_full_fresh_coverage_is_accepted(self):
        runtime={'spec':{'kind':'rdma','duration_seconds':30},'last_report_at':30,'sample_stats':{'sample_count':7,'total_sample_seconds':30}}
        self.assertIsNone(traffic.rdma_coverage_error(runtime,30))

    def test_orphan_recovery_uses_recorded_identity_only(self):
        state={'jobs':[{'id':'owned','pid':12,'pgid':12,'start_ticks':123},{'id':'unknown','pid':13,'pgid':13,'start_ticks':None}]}
        with patch.object(traffic,'_record_matches',side_effect=[True,False]),patch.object(traffic,'_signal_owned') as signal,patch.object(traffic.time,'sleep'):
            self.assertEqual(traffic._recover_orphaned_jobs(state),['owned'])
        self.assertEqual(signal.call_count,1)
        self.assertEqual(state['jobs'][0]['phase'],'INTERRUPTED')


    @unittest.skipIf(controller is None,'Linux controller import')
    def test_driver_error_counters_use_deltas_not_historical_totals(self):
        self.assertEqual(controller.driver_error_deltas(' rx_crc_errors_phy: 5\n rx_packets: 20\n',' rx_crc_errors_phy: 5\n rx_packets: 25\n'),{})
        self.assertEqual(controller.driver_error_deltas(' rx_crc_errors_phy: 5\n',' rx_crc_errors_phy: 6\n'),{'rx_crc_errors_phy':1})

    @unittest.skipIf(controller is None,'Linux controller import')
    def test_failed_counter_and_sar_collection_block_acceptance(self):
        snap={'requested_interfaces':['test0'],'interfaces':{'command':{'exit_code':1},'links':[]},'bmc_sel':{'exit_code':0,'stdout':''},'kernel_journal':{'exit_code':0,'stdout':''}}
        started={role:{'snapshot':copy.deepcopy(snap)} for role in ('dut','peer')}
        cleanup=[{'role':role,'action':'monitoring.stop','result':{'ok':False,'state':{},'snapshot':copy.deepcopy(snap)}} for role in started]
        findings=controller.review_evidence('formal',started,cleanup)
        reasons=[x['reason'] for x in findings if x['severity']=='BLOCKED']
        self.assertTrue(any('counter collection incomplete' in x for x in reasons))
        self.assertTrue(any('sar final state' in x for x in reasons))

if __name__=='__main__':unittest.main()
