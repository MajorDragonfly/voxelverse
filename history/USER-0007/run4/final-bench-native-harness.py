"""One exact-source native bench proof; caller owns the assigned host slot."""
import argparse,hashlib,json,os,re,signal,struct,subprocess,sys,time
from pathlib import Path

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ['project','expected-head','expected-tree','godot','output','reuse-import-manifest']:
        parser.add_argument('--'+name,required=True)
    parser.add_argument('--expected-source-sha256')
    args=parser.parse_args()
    project=Path(args.project).resolve();out=Path(args.output).resolve();manifest=Path(args.reuse_import_manifest).resolve()
    sys.path.insert(0,str(project/'tools'))
    from validation_provenance import SourceRun
    from validation_support import isolated_env,validation_editor
    from validate_godot import ERROR
    out.mkdir(exist_ok=False);(out/'captures').mkdir()
    source=SourceRun(project);source.begin_report(out)
    assert source.start['commit']==args.expected_head,source.start['commit']
    assert source.start['tree']==args.expected_tree,source.start['tree']
    assert source.start['complete'] and not source.start['tracked_worktree_dirty']
    if args.expected_source_sha256: assert source.start['source_sha256']==args.expected_source_sha256
    assert not subprocess.check_output(['/usr/bin/git','status','--porcelain'],cwd=project,text=True).strip()
    previous=json.loads(manifest.read_text());assert previous['passed']
    provenance=previous.get('provenance',previous.get('source',{}))
    assert provenance.get('reusable') and provenance['end']['commit']==args.expected_head and provenance['end']['tree']==args.expected_tree
    assert provenance['end']['source_sha256']==source.start['source_sha256']
    entry=provenance['manifests']['end'];prepared=manifest.parent/entry['path'];data=prepared.read_bytes()
    assert hashlib.sha256(data).hexdigest()==entry['sha256']
    old={r['path']:r for r in map(json.loads,data.decode().splitlines())}
    current={r['path']:r for r in source.start['files']}
    differences=sorted(p for p in old.keys()|current.keys() if old.get(p)!=current.get(p))
    assert differences==[],differences
    assert (project/'.godot/global_script_class_cache.cfg').is_file()
    # Require actual successful resource preparation, not a green plan or test-only run.
    assert any(c.get('name')=='import' and c.get('passed') for c in previous.get('checks',[]))
    reuse={'manifest':str(manifest),'sha256':hashlib.sha256(manifest.read_bytes()).hexdigest(),'source_manifest_sha256':entry['sha256'],'source_commit':args.expected_head,'source_tree':args.expected_tree,'source_sha256':source.start['source_sha256'],'differences':differences,'scope':'Actual successful import on exact unchanged full source/resources; no duplicate import'}
    profile=out/'isolated-user';env=isolated_env(profile)
    with validation_editor(args.godot) as editor:
        command=[str(editor),'--path',str(project),'--rendering-method','gl_compatibility','--resolution','1280x720','--audio-driver','Dummy','--script','res://tests/equipment_workbench_world_test.gd','--','--capture',str(out/'captures')]
        started=time.monotonic();timed_out=False
        with (out/'native.log').open('w') as log:
            process=subprocess.Popen(command,env=env,cwd=project,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            try:code=process.wait(timeout=420)
            except subprocess.TimeoutExpired:
                timed_out=True
                try:os.killpg(process.pid,signal.SIGTERM)
                except ProcessLookupError:pass
                try:process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    try:os.killpg(process.pid,signal.SIGKILL)
                    except ProcessLookupError:pass
                    process.wait()
                code=124
        elapsed=round(time.monotonic()-started,3)
    raw=(out/'native.log').read_bytes();text=raw.decode(errors='replace');images={};views={}
    labels=['bench-held-de','bench-held-en','bench-held-actions-de','bench-held-actions-en','bench-completed-de','bench-completed-en','bench-craft-paused-actions-de','bench-craft-paused-actions-en']
    for label in labels:
        path=out/'captures'/(label+'.png')
        if path.is_file():
            data=path.read_bytes();images[label]={'bytes':len(data),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
        match=re.search(r'EQUIPMENT_BENCH_NATIVE_VIEW '+re.escape(label)+r' renderer=gl_compatibility body=([0-9a-f]{64}) draws=([1-9][0-9]*)',text)
        if match:views[label]={'body_fingerprint':match.group(1),'actual_native_draws':int(match.group(2))}
    (out/'native-filtered-diagnostic.log').write_text('\n'.join(l for l in text.splitlines() if 'TRIBAL_TUTORIAL_IMAGE:' not in l)+'\n')
    source.observe('native sphere bench/cold continuation completed or failed',force=True);proof=source.write_report(out)
    passed=code==0 and not timed_out and not ERROR.search(text) and 'EQUIPMENT_BENCH_WORLD_PASSED' in text and 'EQUIPMENT_BENCH_WORLD_COLD_PASSED' in text and len(images)==8 and len(views)==8 and all(i['size']==[1920,1080] for i in images.values()) and proof['reusable']
    result={'passed':bool(passed),'command':command,'exit_code':code,'timed_out':timed_out,'wall_seconds':elapsed,'timeout_seconds':420,'errors':bool(ERROR.search(text)),'log_sha256':hashlib.sha256(raw).hexdigest(),'source':proof,'cached_import':reuse,'images':images,'native_views':views,'profile':str(profile),'environment':{k:os.environ.get(k) for k in ['DISPLAY','LIBGL_ALWAYS_SOFTWARE','LP_NUM_THREADS']},'scope':'Actual regular sphere resident handwork, original escrow and cancel, pause, save rollback, actual native cold-process continuation/equip/completed reload/future guard; eight full-world1920x1080 DE/EN views with body fingerprints and actual draw receipts. Not target-PC acceptance or FPS proof.'}
    (out/'manifest.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:result[k] for k in ['passed','exit_code','timed_out','wall_seconds','errors','log_sha256','images','native_views']}),flush=True)
    return 0 if passed else 1
if __name__=='__main__':sys.exit(main())
