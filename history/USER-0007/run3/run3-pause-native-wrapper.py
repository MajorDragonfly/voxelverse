#!/usr/bin/env python3
"""External source envelope; original pause helper owns its unchanged720s contract."""
import argparse,hashlib,json,os,re,signal,subprocess,sys,tempfile,time
from pathlib import Path

def reuse_import(project, manifest_path, current, output):
    manifest_path=manifest_path.resolve()
    raw=manifest_path.read_bytes();prior=json.loads(raw)
    reference=prior['source']['end']
    if not prior.get('passed') or not prior['source'].get('reusable'):raise RuntimeError('Prior import/source evidence failed')
    for field in ['commit','tree','index_sha256','source_sha256','file_count','bytes']:
        if current[field]!=reference[field]:raise RuntimeError('Import source inventory mismatch: '+field)
    imports=[v for v in prior['results'] if '--import' in v.get('command',[])]
    if len(imports)!=1:raise RuntimeError('Need exactly one proven prior import')
    run=imports[0];command=run['command']
    if run.get('exit_code')!=0 or run.get('timed_out') or run.get('errors'):raise RuntimeError('Prior import not successful')
    if command[command.index('--path')+1]!=str(project):raise RuntimeError('Prior import belongs to another resource cache')
    import_log=manifest_path.parent/'import.log'
    if hashlib.sha256(import_log.read_bytes()).hexdigest()!=run['log_sha256']:raise RuntimeError('Prior original import log changed')
    previous_inventory=manifest_path.parent/prior['source']['manifests']['end']['path']
    inventory_raw=previous_inventory.read_bytes()
    if hashlib.sha256(inventory_raw).hexdigest()!=prior['source']['manifests']['end']['sha256']:raise RuntimeError('Prior full inventory changed')
    previous_records=[json.loads(line) for line in inventory_raw.decode().splitlines()]
    if previous_records!=current['files']:raise RuntimeError('Actual full inventory differs from prior successful import')
    resources=[];excluded=[]
    for record in current['files']:
        if not record['path'].endswith('.import'):continue
        if record['kind']=='missing':
            if not record['path'].startswith(('docs/evidence/','docs/history/','art/review/')):raise RuntimeError('Missing runtime resource descriptor: '+record['path'])
            excluded.append(record['path']);continue
        descriptor=project/record['path'];text=descriptor.read_text()
        source=re.search(r'^source_file="res://([^"\n]+)"$',text,re.M)
        target=re.search(r'^dest_files=\[(.*?)\]',text,re.M|re.S)
        destinations=re.findall(r'"res://([^"\n]+)"',target.group(1)) if target else []
        if source is None or len(destinations)!=1:raise RuntimeError('Unverified resource descriptor: '+record['path'])
        src=(project/source.group(1)).resolve();dest=(project/destinations[0]).resolve()
        if not src.is_relative_to(project) or not dest.is_relative_to(project/'.godot/imported'):raise RuntimeError('Resource leaves expected cache')
        digest_path=dest.with_suffix('.md5');checks=dict(re.findall(r'(source_md5|dest_md5)="([a-f0-9]+)"',digest_path.read_text()))
        src_raw=src.read_bytes();dest_raw=dest.read_bytes()
        if hashlib.md5(src_raw).hexdigest()!=checks.get('source_md5') or hashlib.md5(dest_raw).hexdigest()!=checks.get('dest_md5'):raise RuntimeError('Import cache digest mismatch: '+record['path'])
        resources.append({'descriptor':record['path'],'source_sha256':hashlib.sha256(src_raw).hexdigest(),'cache':str(dest.relative_to(project)),'cache_bytes':len(dest_raw),'cache_sha256':hashlib.sha256(dest_raw).hexdigest(),'md5_sidecar_sha256':hashlib.sha256(digest_path.read_bytes()).hexdigest()})
    proof={'prior_manifest':str(manifest_path),'prior_manifest_sha256':hashlib.sha256(raw).hexdigest(),'prior_import':run,'same_complete_clean_source_inventory':True,'validated_resources':len(resources),'resources':resources,'identical_sparse_historical_import_exclusions':excluded,'prior_inventory_sha256':hashlib.sha256(inventory_raw).hexdigest(),'scope':'Same actual project cache; all source/dest MD5 pairs match unchanged descriptors; SHA256 recorded. No new import executed.'}
    (output/'reused-import-proof.json').write_text(json.dumps(proof,indent=2)+'\n')
    return proof

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,required=True)
    parser.add_argument('--godot',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--expected-head',required=True)
    parser.add_argument('--reuse-import-manifest',type=Path)
    parser.add_argument('--check-reuse-only',action='store_true')
    args=parser.parse_args()
    project=args.project.resolve();output=args.output.resolve();godot=args.godot.resolve()
    if output.is_relative_to(project):parser.error('Evidence must be outside source')
    head=subprocess.check_output(['/usr/bin/git','-C',str(project),'rev-parse','HEAD'],text=True).strip()
    dirty=subprocess.check_output(['/usr/bin/git','-C',str(project),'status','--porcelain'],text=True)
    if head!=args.expected_head or dirty:raise RuntimeError('Expected clean frozen source head before any engine')
    sys.path.insert(0,str(project/'tools'))
    from validation_provenance import SourceRun
    from validation_support import isolated_env,validation_editor
    from validate_godot import ERROR
    output.mkdir(parents=True,exist_ok=False)
    source=SourceRun(project)
    source.begin_report(output)
    if not source.start['available'] or not source.start['complete'] or source.start['tracked_worktree_dirty']:
        raise RuntimeError('Complete clean source inventory unavailable; no engine')
    report={'head':head,'wrapper_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'started_unix':time.time(),'original_helper':'tools/review_pause_menu.py','original_native_timeout_seconds':720,'native_ran':False}
    code=1
    native_process=None
    try:
        if args.reuse_import_manifest:
            report['reused_import']=reuse_import(project,args.reuse_import_manifest,source.start,output)
            report['import_exit_code']=0
            report['imports_executed']=0
            if args.check_reuse_only:
                report['reuse_only_preflight']=True
                return 0
        else:
            with validation_editor(str(godot)) as editor,tempfile.TemporaryDirectory(prefix='pause-import-') as temporary:
                command=[str(editor),'--headless','--path',str(project),'--import']
                report['import_command']=command
                with (output/'import.log').open('w') as log:
                    try:import_code=subprocess.run(command,cwd=project,env=isolated_env(Path(temporary)),stdout=log,stderr=subprocess.STDOUT,timeout=180).returncode
                    except subprocess.TimeoutExpired:import_code=124
            report['import_exit_code']=import_code
            source.observe('import',force=True)
            if import_code or ERROR.search((output/'import.log').read_text()) or source.blocked:
                return 1
        command=[sys.executable,str(project/'tools/review_pause_menu.py'),'--godot',str(godot),'--output',str(output/'pause')]
        report['native_command']=command;report['native_ran']=True
        # No outer720s timeout: the exact original helper alone owns that budget.
        with (output/'helper.log').open('w') as log:
            native_process=subprocess.Popen(command,cwd=project,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            code=native_process.wait()
        report['native_exit_code']=code
    except BaseException as error:
        report['exception']=repr(error)
        raise
    finally:
        if native_process is not None:
            # This process group was created solely for the original helper and
            # its Godot children. On interruption, never leave a foreign engine.
            try:
                os.killpg(native_process.pid,signal.SIGTERM)
                report['owned_group_cleanup']='SIGTERM to remaining owned helper group'
                try:native_process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    os.killpg(native_process.pid,signal.SIGKILL);native_process.wait()
                    report['owned_group_cleanup']='SIGKILL after owned helper grace period'
            except ProcessLookupError:report['owned_group_cleanup']='owned helper group already exited'
        source.observe('completed exact native pause helper',force=True)
        report['source_provenance']=source.write_report(output)
        report['ended_unix']=time.time()
        native_report=output/'pause/results.json'
        report['native_passed']=bool(native_report.exists() and json.loads(native_report.read_text()).get('passed'))
        report['passed']=bool(code==0 and report['native_passed'] and report['source_provenance']['reusable'])
        (output/'source-proof.json').write_text(json.dumps(report,indent=2)+'\n')
        print(json.dumps({k:report[k] for k in ['head','passed','native_ran','native_passed']}),flush=True)
    return 0 if report['passed'] else (code or 1)

if __name__=='__main__':
    def terminate(signum,_frame):raise SystemExit(128+signum)
    signal.signal(signal.SIGTERM,terminate)
    sys.exit(main())
