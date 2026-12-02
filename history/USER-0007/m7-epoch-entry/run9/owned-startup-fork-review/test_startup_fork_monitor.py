import copy
import unittest
from startup_fork_monitor import StartupForkMonitor

PID = 65
EXE = '/tmp/pinned/Godot_v4.6.3-stable_linux.x86_64'
CMD = [EXE, '--path', '/actual/project', '--script', 'actual.gd']
ROW = {'pid': PID, 'name': 'Godot_v4.6.3-st', 'project': '/actual/project'}

def alive():
    stat = {'state':'S','ppid':43,'pgid':43,'session':43,'start_ticks':1500582}
    return {'kind':'alive','pid':PID,'stat_before':dict(stat),'stat_after':dict(stat),
            'status':{'Pid':'65','PPid':'43','NSpid':'65'},'exe':EXE,'cmdline':list(CMD),
            'verified_non_godot':False}

GONE = {'kind':'gone','pid':PID,'double_enoent':True}

class Reader:
    def __init__(self, *values): self.values = list(values)
    def __call__(self, _pid):
        return copy.deepcopy(self.values.pop(0) if len(self.values)>1 else self.values[0])

class StartupForkTest(unittest.TestCase):
    def monitor(self): return StartupForkMonitor(43, '/actual/project', EXE, CMD)

    def test_proved_direct_startup_fork_requires_fresh_disappearance(self):
        m=self.monitor(); raw=[dict(ROW)]
        first=m.sample(raw,.25,Reader(alive(),alive()))
        self.assertTrue(first['raw_nonparent_observed'])
        self.assertFalse(first['classification_complete'])
        result=m.sample([], .50, Reader(GONE))
        self.assertFalse(result['foreign_observed']); self.assertTrue(result['classification_complete'])
        self.assertEqual(result['resolved'][PID]['kind'],'gone')
        self.assertEqual(raw,[ROW])

    def test_unknown_partial_and_missing_identity_fail(self):
        for data in [{'kind':'unknown','pid':PID}, {'kind':'gone','pid':PID,'double_enoent':True}, {}]:
            with self.subTest(data=data):
                self.assertTrue(self.monitor().sample([ROW],.25,Reader(data))['foreign_observed'])

    def test_every_direct_identity_requirement_is_mandatory(self):
        for part,key,value in [('stat_before','ppid',99),('stat_after','pgid',99),('stat_after','session',99),('stat_after','start_ticks',999),('status','PPid','99'),('status','NSpid','7'),('status','Pid','7')]:
            with self.subTest(part=part,key=key):
                data=alive();data[part][key]=value
                self.assertTrue(self.monitor().sample([ROW],.25,Reader(data))['foreign_observed'])
        for key,value in [('exe','/another/Godot'),('cmdline',[EXE,'--another']),('errors',{'exe':'partial'})]:
            data=alive();data[key]=value
            self.assertTrue(self.monitor().sample([ROW],.25,Reader(data))['foreign_observed'])

    def test_other_project_and_same_command_after_startup_are_foreign(self):
        row=dict(ROW,project='/other/project')
        self.assertTrue(self.monitor().sample([row],.25,Reader(alive()))['foreign_observed'])
        for elapsed in [5.0,30.0,-.1]:
            self.assertTrue(self.monitor().sample([ROW],elapsed,Reader(alive()))['foreign_observed'])

    def test_pid_reuse_and_partial_fresh_read_cannot_resolve(self):
        for data in [dict(GONE,double_enoent=False),{'kind':'unknown','pid':PID}]:
            m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
            self.assertTrue(m.sample([],.5,Reader(data))['foreign_observed'])
        reused=alive();reused['stat_before']['start_ticks']=7;reused['stat_after']['start_ticks']=7
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        self.assertTrue(m.sample([],.5,Reader(reused))['foreign_observed'])

    def test_fresh_parent_change_is_foreign(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        changed=alive();changed['stat_before']['session']=99;changed['stat_after']['session']=99
        self.assertTrue(m.sample([],.5,Reader(changed))['foreign_observed'])

    def test_long_lived_or_late_disappearance_is_foreign(self):
        for data in [alive(),GONE]:
            m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
            self.assertTrue(m.sample([],1.26,Reader(data))['foreign_observed'])

    def test_disappearance_before_original_deadline_succeeds(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        self.assertFalse(m.sample([],1.20,Reader(GONE))['foreign_observed'])

    def test_unresolved_at_final_boundary_is_foreign(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        self.assertTrue(m.finish(.50,Reader(alive()))['foreign_observed'])

    def test_renamed_or_unverified_exec_is_never_non_godot_proof(self):
        for exe in ['/bin/not-called-godot',EXE]:
            m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
            data=alive();data['exe']=exe;data['cmdline']=[exe,'different']
            self.assertTrue(m.sample([],.50,Reader(data))['foreign_observed'])

    def test_independently_verified_non_engine_exec_can_resolve(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        data=alive();data.update(exe='/usr/bin/verified-helper',cmdline=['/usr/bin/verified-helper'],verified_non_godot=True)
        result=m.sample([],.50,Reader(data))
        self.assertFalse(result['foreign_observed'])
        self.assertEqual(result['resolved'][PID]['kind'],'verified_non_godot_exec')

    def test_resolved_pid_reappearing_as_godot_is_foreign(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()));m.sample([],.5,Reader(GONE))
        self.assertTrue(m.sample([ROW],.75,Reader(alive()))['foreign_observed'])

    def test_unrelated_engine_still_contaminates_otherwise_resolved_fork(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()));m.sample([],.5,Reader(GONE))
        row=dict(ROW,pid=66,project='/other')
        self.assertTrue(m.sample([row],.75,Reader(alive()))['foreign_observed'])

    def test_pending_wrong_project_is_foreign(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        self.assertTrue(m.sample([dict(ROW,project='/other')],.5,Reader(alive()))['foreign_observed'])

    def test_pid_status_mismatch_during_resolution_is_foreign(self):
        m=self.monitor();m.sample([ROW],.25,Reader(alive(),alive()))
        data=alive();data['status']['NSpid']='999'
        self.assertTrue(m.sample([],.5,Reader(data))['foreign_observed'])

    def test_initial_unknown_is_never_reconsidered_as_clean(self):
        m=self.monitor();m.sample([ROW],.25,Reader({'kind':'unknown'}))
        result=m.sample([ROW],.5,Reader(alive(),GONE))
        self.assertTrue(result['foreign_observed']);self.assertNotIn(PID,result['resolved'])

    def test_parent_row_is_not_a_foreign_candidate(self):
        def must_not_read(_pid): raise AssertionError('Parent must not be read as nonparent')
        result=self.monitor().sample([dict(ROW,pid=43)],.25,must_not_read)
        self.assertFalse(result['raw_nonparent_observed']);self.assertFalse(result['foreign_observed'])

    def test_invalid_raw_pid_is_fail_closed(self):
        for pid in [None,True,0,-1,'65']:
            self.assertTrue(self.monitor().sample([dict(ROW,pid=pid)],.25,Reader(alive()))['foreign_observed'])

if __name__=='__main__':unittest.main()
