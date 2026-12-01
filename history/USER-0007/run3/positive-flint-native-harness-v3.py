import hashlib,json,os,signal,struct,subprocess,sys,tempfile,time
from pathlib import Path
PROJECT=Path('/workspace/scratch/c2e0ac7bb64f/run3-flint-integration')
OUT=Path('/workspace/scratch/c2e0ac7bb64f/run3-flint-native-proof3')
GODOT='/workspace/scratch/c2e0ac7bb64f/run3-toolchain/editor/Godot_v4.6.3-stable_linux.x86_64'
sys.path.insert(0,str(PROJECT/'tools'))
from validation_provenance import SourceRun
from validation_support import isolated_env,validation_editor
from validate_godot import ERROR

def run(command,env,name,limit):
    started=time.monotonic();timed_out=False
    with (OUT/(name+'.log')).open('w') as log:
        proc=subprocess.Popen(command,env=env,cwd=PROJECT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
        try: code=proc.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            timed_out=True;os.killpg(proc.pid,signal.SIGTERM)
            try:proc.wait(timeout=10)
            except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait()
            code=124
    text=(OUT/(name+'.log')).read_text(errors='replace')
    return {'command':list(map(str,command)),'exit_code':code,'timed_out':timed_out,'wall_seconds':round(time.monotonic()-started,3),'timeout_seconds':limit,'errors':bool(ERROR.search(text)),'log_sha256':hashlib.sha256(text.encode()).hexdigest()}

def main():
    OUT.mkdir(exist_ok=False);(OUT/'captures').mkdir()
    source=SourceRun(PROJECT);source.begin_report(OUT)
    assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=PROJECT,text=True).strip()=='9099b9133d0b8e36fb8b887e8e6780a3d1a496d2'
    assert not subprocess.check_output(['git','status','--porcelain'],cwd=PROJECT,text=True).strip()
    results=[];images={};passed=False
    with tempfile.TemporaryDirectory(prefix='flint-native-user-') as temporary,validation_editor(GODOT) as editor:
        env=isolated_env(Path(temporary))
        previous=json.loads(Path('/workspace/scratch/c2e0ac7bb64f/run3-flint-native-proof/manifest.json').read_text())
        old={r['path']:r for r in map(json.loads,Path('/workspace/scratch/c2e0ac7bb64f/run3-flint-native-proof2/source-files-start.jsonl').read_text().splitlines())}
        new={r['path']:r for r in source.start['files']}
        differences=[p for p in old.keys()|new.keys() if old.get(p)!=new.get(p)]
        assert differences==['core/diagnostics/site_transport_probe.gd'],differences
        results.append({**previous['results'][0],'reused':True,'original':'/workspace/scratch/c2e0ac7bb64f/run3-flint-native-proof/import.log'})
        source.observe('import',force=True)
        if results[-1]['exit_code']==0 and not results[-1]['errors'] and not source.blocked:
            command=[str(editor),'--path',str(PROJECT),'--rendering-method','gl_compatibility','--resolution','1280x720','--audio-driver','Dummy','--script','res://tests/site_transport_runtime_test.gd','--','--site-flint-capture-dir',str(OUT/'captures')]
            results.append(run(command,env,'native',420))
            text=(OUT/'native.log').read_text(errors='replace')
            for stage in ['inflight','delivered']:
                for locale in ['de','en']:
                    name=f'flint-{stage}-{locale}.png';path=OUT/'captures'/name
                    if path.is_file():
                        data=path.read_bytes();images[name]={'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
            passed=(results[-1]['exit_code']==0 and not results[-1]['timed_out'] and not results[-1]['errors'] and 'SITE_TRANSPORT_RUNTIME_PASSED' in text and 'SITE_FLINT_FRESH_PROCESS_PASSED' in text and all(f'SITE_FLINT_NATIVE_VIEW {stage} {locale} renderer=gl_compatibility' in text for stage in ['inflight','delivered'] for locale in ['de','en']) and len(images)==4 and all(v['size']==[1280,720] for v in images.values()))
    source.observe('native finite flint cold restart completed',force=True);provenance=source.write_report(OUT)
    passed=passed and provenance['reusable']
    report={'passed':bool(passed),'results':results,'source':provenance,'images':images,'environment':{k:os.environ.get(k) for k in ['DISPLAY','LIBGL_ALWAYS_SOFTWARE','LP_NUM_THREADS']},'scope':'Original sphere/wood assertions plus actual finite flint gather/UI shipment/native cold child physical arrival and completed reload; no target-PC acceptance.'}
    (OUT/'manifest.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({'passed':passed,'results':results,'images':images}),flush=True)
    return 0 if passed else 1
if __name__=='__main__':sys.exit(main())
