import importlib.util,pathlib,sys,unittest

ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
try:
    import controller
except ImportError:
    controller=None

@unittest.skipIf(controller is None,'Controller requires Linux fcntl')
class VerdictTests(unittest.TestCase):
    def test_average_does_not_hide_formal_low_interval(self):
        state={'jobs':[{'id':'port1','phase':'COMPLETED','samples':[{'start_seconds':0,'end_seconds':2,'gbps':20},{'start_seconds':2,'end_seconds':4,'gbps':25}]}]}
        row=controller.evaluate('physical','formal',{'nominal_gbps':25,'minimum_ratio':.9},[{'id':'port1'}],state)[0]
        self.assertEqual(row['status'],'REVIEW_REQUIRED');self.assertEqual(row['average_gbps'],22.5)

    def test_smoke_is_never_formal_pass(self):
        state={'jobs':[{'id':'port1','phase':'COMPLETED','samples':[{'start_seconds':0,'end_seconds':30,'gbps':24}]}]}
        row=controller.evaluate('physical','smoke',{'nominal_gbps':25,'minimum_ratio':.9},[{'id':'port1'}],state)[0]
        self.assertEqual(row['status'],'SMOKE_PASS')

    def test_declared_ib_duration_is_sorted_before_physical(self):
        plan=controller.plan({'durations':{'ib_seconds':86400},'smoke_seconds':30},'formal')
        self.assertEqual([r['case'] for r in plan],['bond_mode1','bond_mode2','bond_mode4','bond_mode6','ib','physical'])
        self.assertEqual(sum(r['duration_seconds'] for r in plan),345600)

    def test_bounded_statistics_preserve_all_intervals(self):
        state={'jobs':[{'id':'port1','phase':'COMPLETED','samples':[], 'statistics':{'weighted_sum_gbps_seconds':720,'total_sample_seconds':30,'minimum_gbps':23,'low_intervals':0}}]}
        row=controller.evaluate('physical','formal',{'nominal_gbps':25,'minimum_ratio':.9},[{'id':'port1'}],state)[0]
        self.assertEqual(row['status'],'PASS');self.assertEqual(row['average_gbps'],24)

    def test_aggregate_reference_subtracts_only_backup_members(self):
        import json
        cfg=json.loads((ROOT/'profiles/cx6_25g.json').read_text(encoding='utf-8'))
        self.assertEqual([x['reference_gbps'] for x in controller.targets(cfg,'bond_mode1')],[25,25])
        self.assertEqual([x['reference_gbps'] for x in controller.targets(cfg,'bond_mode6')],[50,50])

    def test_mode1_binding_follows_the_active_card(self):
        import json
        cfg=json.loads((ROOT/'profiles/cx6_25g.json').read_text(encoding='utf-8'))
        self.assertEqual(controller.targets(cfg,'bond_mode1')[1]['peer']['binding']['mem_node'],11)

if __name__=='__main__':unittest.main()
