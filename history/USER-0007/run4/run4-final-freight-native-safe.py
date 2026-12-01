import argparse,hashlib,json,os,signal,struct,subprocess,sys,tempfile,time
from pathlib import Path

def stop_owned_group(proc):
    try:os.killpg(proc.pid,signal.SIGTERM)
    except ProcessLookupError:pass
    try:proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        try:os.killpg(proc.pid,signal.SIGKILL)
        except ProcessLookupError:pass
        proc.wait()

def interrupted(signum, _frame):
    raise SystemExit(128+signum)

signal.signal(signal.SIGTERM,interrupted)
signal.signal(signal.SIGINT,interrupted)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--project',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--expected-commit',required=True)
    parser.add_argument('--godot',required=True)
    parser.add_argument('--split-views',action='store_true')
    parser.add_argument('--expected-tree',required=True)
    parser.add_argument('--reuse-preparation',type=Path,required=True)
    parser.add_argument('--cache-manifest',type=Path,required=True)
    args=parser.parse_args();project=args.project.resolve();out=args.output.resolve()
    sys.path.insert(0,str(project/'tools'))
    from validation_provenance import SourceRun
    from validation_support import isolated_env,validation_editor
    from validate_godot import ERROR
    out.mkdir(exist_ok=False);(out/'captures').mkdir()
    source=SourceRun(project);source.begin_report(out)
    assert subprocess.check_output(['/usr/bin/git','rev-parse','HEAD'],cwd=project,text=True).strip()==args.expected_commit
    assert not subprocess.check_output(['/usr/bin/git','status','--porcelain'],cwd=project,text=True).strip()
    def run(command,env,name,limit):
        started=time.monotonic();timed_out=False
        with (out/(name+'.log')).open('w') as log:
            proc=subprocess.Popen(command,env=env,cwd=project,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            try:
                try:code=proc.wait(timeout=limit)
                except subprocess.TimeoutExpired:
                    timed_out=True
                    stop_owned_group(proc)
                    code=124
            finally:
                # Signals and every BaseException must also clean the owned
                # native parent/cold-child process group before lock release.
                stop_owned_group(proc)
        text=(out/(name+'.log')).read_text(errors='replace')
        return {'command':list(map(str,command)),'exit_code':code,'timed_out':timed_out,'wall_seconds':round(time.monotonic()-started,3),'timeout_seconds':limit,'errors':bool(ERROR.search(text)),'log_sha256':hashlib.sha256(text.encode()).hexdigest()}
    assert source.start['tree']==args.expected_tree and source.start['complete']
    preparation=args.reuse_preparation.resolve();previous=json.loads(preparation.read_text())
    assert previous['passed'] and previous['provenance']['reusable']
    for boundary in ['start','end']:
        original=previous['provenance'][boundary]
        for key in ['commit','tree','source_sha256','index_sha256','file_count','bytes']:
            assert original[key]==source.start[key],('prepared source changed',boundary,key)
    old_path=preparation.parent/previous['provenance']['manifests']['end']['path']
    assert hashlib.sha256(old_path.read_bytes()).hexdigest()==previous['provenance']['manifests']['end']['sha256']
    assert list(map(json.loads,old_path.read_text().splitlines()))==source.start['files']
    cache=json.loads(args.cache_manifest.read_text())
    for item in cache['files']:
        content=(project/item['path']).read_bytes()
        assert len(content)==item['bytes'] and hashlib.sha256(content).hexdigest()==item['sha256'],('prepared cache changed',item['path'])
    imported=next(c for c in previous['checks'] if c['name']=='import')
    assert imported['passed'] and imported['exit_code']==0 and imported['source_sha256']==source.start['source_sha256']
    results=[{**imported,'errors':False,'reused':True,'original':str(preparation),'original_sha256':hashlib.sha256(preparation.read_bytes()).hexdigest(),'cache_manifest':str(args.cache_manifest),'cache_manifest_sha256':hashlib.sha256(args.cache_manifest.read_bytes()).hexdigest()}];images={};passed=False
    with tempfile.TemporaryDirectory(prefix='flint-common-native-user-') as temporary,validation_editor(args.godot) as editor:
        env=isolated_env(Path(temporary))
        source.observe('verified identical source and prepared import reuse',force=True)
        if results[-1]['exit_code']==0 and not results[-1]['errors'] and not source.blocked:
            command=[str(editor),'--path',str(project),'--rendering-method','gl_compatibility','--resolution','1280x720','--audio-driver','Dummy','--script','res://tests/site_transport_runtime_test.gd','--','--site-flint-capture-dir',str(out/'captures')]
            results.append(run(command,env,'native',420))
            text=(out/'native.log').read_text(errors='replace')
            expected=[f'flint-{stage}-{locale}{suffix}.png' for stage in ['inflight','delivered'] for locale in ['de','en'] for suffix in (['','-state'] if args.split_views else [''])]
            for name in expected:
                path=out/'captures'/name
                if path.is_file():
                    data=path.read_bytes();images[name]={'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
            markers=[f'SITE_FLINT_NATIVE_VIEW {stage} {locale} view={suffix} renderer=gl_compatibility' for stage in ['inflight','delivered'] for locale in ['de','en'] for suffix in (['','-state'] if args.split_views else [''])]
            passed=(results[-1]['exit_code']==0 and not results[-1]['timed_out'] and not results[-1]['errors'] and 'SITE_TRANSPORT_RUNTIME_PASSED' in text and 'SITE_FLINT_FRESH_PROCESS_PASSED' in text and all(marker in text for marker in markers) and len(images)==len(expected) and all(v['size']==[1280,720] for v in images.values()))
    source.observe('native finite flint cold restart completed',force=True);provenance=source.write_report(out)
    passed=passed and provenance['reusable']
    report={'passed':bool(passed),'results':results,'source':provenance,'images':images,'environment':{k:os.environ.get(k) for k in ['DISPLAY','LIBGL_ALWAYS_SOFTWARE','LP_NUM_THREADS']},'scope':'Final common integration; original sphere/wood assertions plus public finite flint gather/UI shipment/native cold child physical arrival and completed reload; no target-PC acceptance.'}
    (out/'manifest.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({'passed':passed,'results':results,'images':images}),flush=True)
    return 0 if passed else 1
if __name__=='__main__':sys.exit(main())
