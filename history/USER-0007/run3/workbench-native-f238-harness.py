"""Frozen workbench world proof; run only in parent's assigned host slot."""
import hashlib,json,os,signal,struct,subprocess,sys,time
from pathlib import Path
PROJECT=Path('/workspace/scratch/c2e0ac7bb64f/run3-workbench')
OUT=Path('/workspace/scratch/c2e0ac7bb64f/run3-workbench-native-proof')
GODOT='/workspace/scratch/c2e0ac7bb64f/run3-toolchain/editor/Godot_v4.6.3-stable_linux.x86_64'
sys.path.insert(0,str(PROJECT/'tools'))
from validation_provenance import SourceRun
from validation_support import isolated_env,validation_editor
from validate_godot import ERROR

def main():
    OUT.mkdir(exist_ok=False);(OUT/'captures').mkdir()
    source=SourceRun(PROJECT);source.begin_report(OUT)
    assert source.start['commit']=='f2383d1b81c849966eb3140de83341de9cf0bba1'
    assert source.start['tree']=='fe964cd1217701824d5088b088b5edb31f1918eb'
    assert source.start['source_sha256']=='3073017ac7d0bcb675d78b9cdd4aaf04025c155c6bf5eadbe886593bc3633dea'
    assert not source.start['tracked_worktree_dirty']
    assert not subprocess.check_output(['/usr/bin/git','status','--porcelain'],cwd=PROJECT,text=True).strip()
    # The real import repair produced the committed UIDs and the current cache.
    # Compare actual prepared resources with that run; code-only deltas require no import.
    repair=Path('/workspace/scratch/c2e0ac7bb64f/run3-workbench-import-repair')
    original=json.loads((repair/'results.json').read_text())
    assert original['passed'] and original['provenance']['reusable']
    old={r['path']:r for r in map(json.loads,(repair/'source-files-end.jsonl').read_text().splitlines())}
    current={r['path']:r for r in source.start['files']}
    changed=[p for p in old.keys()|current.keys() if old.get(p)!=current.get(p)]
    assert all(Path(p).suffix=='.gd' for p in changed),changed
    assert (PROJECT/'.godot/global_script_class_cache.cfg').is_file()
    reuse={'original':str(repair/'results.json'),'sha256':hashlib.sha256((repair/'results.json').read_bytes()).hexdigest(),'actual_import_passed':True,'changed_since_import':sorted(changed),'scope':'Code-only changes with committed actual UIDs and same prepared resources; no duplicate import'}
    env=isolated_env(OUT/'isolated-user')
    with validation_editor(GODOT) as editor:
        command=[str(editor),'--path',str(PROJECT),'--rendering-method','gl_compatibility','--resolution','1280x720','--audio-driver','Dummy','--script','res://tests/equipment_workbench_world_test.gd','--','--capture',str(OUT/'captures')]
        started=time.monotonic();timed_out=False
        with (OUT/'native.log').open('w') as log:
            proc=subprocess.Popen(command,env=env,cwd=PROJECT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            try:code=proc.wait(timeout=420)
            except subprocess.TimeoutExpired:
                timed_out=True;os.killpg(proc.pid,signal.SIGTERM)
                try:proc.wait(timeout=10)
                except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait()
                code=124
        elapsed=round(time.monotonic()-started,3)
    text=(OUT/'native.log').read_text(errors='replace');images={}
    for name in ['bench-held-de.png','bench-held-en.png','bench-held-actions-de.png','bench-held-actions-en.png','bench-completed-de.png','bench-completed-en.png','bench-craft-paused-actions-de.png','bench-craft-paused-actions-en.png']:
        path=OUT/'captures'/name
        if path.is_file():
            data=path.read_bytes();images[name]={'bytes':len(data),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
    source.observe('actual native sphere bench and cold continuation',force=True);provenance=source.write_report(OUT)
    passed=code==0 and not timed_out and not ERROR.search(text) and 'EQUIPMENT_BENCH_WORLD_PASSED' in text and 'EQUIPMENT_BENCH_WORLD_COLD_PASSED' in text and len(images)==8 and all(i['size']==[1920,1080] for i in images.values()) and provenance['reusable']
    result={'passed':bool(passed),'command':command,'exit_code':code,'timed_out':timed_out,'wall_seconds':elapsed,'timeout_seconds':420,'errors':bool(ERROR.search(text)),'log_sha256':hashlib.sha256((OUT/'native.log').read_bytes()).hexdigest(),'source':provenance,'cached_import':reuse,'images':images,'environment':{k:os.environ.get(k) for k in ['DISPLAY','LIBGL_ALWAYS_SOFTWARE','LP_NUM_THREADS']},'scope':'Actual regular sphere UI starts paid resident work, physical progress, pause/cancel conservation, save rollback, native fresh-process continuation/equip/completed reload and future guard. Eight actual 1920x1080 DE/EN full-world captures including Resume/Cancel while craft-paused. Not target-PC acceptance or FPS proof.'}
    (OUT/'manifest.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:result[k] for k in ['passed','exit_code','timed_out','wall_seconds','errors','log_sha256','images']}),flush=True)
    return 0 if passed else 1
if __name__=='__main__':sys.exit(main())
