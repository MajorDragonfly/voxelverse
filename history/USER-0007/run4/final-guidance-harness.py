#!/usr/bin/env python3
"""Protected final-source guidance checks; original validator/helper budgets retained."""
import argparse,hashlib,json,os,signal,subprocess,sys,time
from pathlib import Path

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,required=True)
    parser.add_argument('--expected-head',required=True)
    parser.add_argument('--godot',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--tests',nargs='+',required=True,help='Existing registered targeted test basenames; no broad suite')
    args=parser.parse_args()
    project=args.project.resolve();output=args.output.resolve();godot=args.godot.resolve()
    if output.is_relative_to(project):parser.error('Output must be outside source')
    head=subprocess.check_output(['/usr/bin/git','-C',str(project),'rev-parse','HEAD'],text=True).strip()
    dirty=subprocess.check_output(['/usr/bin/git','-C',str(project),'status','--porcelain'],text=True)
    if head!=args.expected_head or dirty:raise RuntimeError('Expected pinned clean final combined source; no engine')
    sys.path.insert(0,str(project/'tools'))
    from validation_provenance import SourceRun
    registry=json.loads((project/'tools/validation/contracts.json').read_text())
    registered=[test for contract in registry['contracts'] for test in contract['tests']]
    if len(set(args.tests))!=len(args.tests):raise RuntimeError('Duplicate selected tests')
    for test in args.tests:
        if registered.count(test)!=1 or not (project/'tests'/(test+'.gd')).is_file():raise RuntimeError('Unknown/nonunique test source: '+test)
    source=SourceRun(project)
    if source.blocked or not source.start['complete'] or source.start['tracked_worktree_dirty']:raise RuntimeError('Source inventory unavailable/dirty; no engine')
    output.mkdir(parents=True,exist_ok=False);source.begin_report(output)
    results=[];passed=False
    report={'head':head,'tree':source.start['tree'],'wrapper_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'started_unix':time.time(),'results':results,'headless_tests':args.tests,'scope':'One fresh original import; explicitly named registered guidance/GUI-lifecycle/equipment/weather regression tests; original nativeUI14/world22 helpers with unchanged900s each. No standalone premerge run or broad suite.','budgets_unchanged':True}
    python=sys.executable;validator=str(project/'tools/validate_godot.py');native=str(project/'tools/review_int30_tribal_guidance.py')
    phases=[('preparation',[python,validator,'--godot',str(godot),'--project',str(project),'--tests','--skip-main','--output',str(output/'preparation')],'import'),('headless',[python,validator,'--godot',str(godot),'--project',str(project),'--tests',*args.tests,'--skip-main','--skip-import','--output',str(output/'headless')],'headless guidance')]
    phases += [(mode,[python,native,'--godot',str(godot),'--mode',mode,'--output',str(output/mode)],'native guidance '+mode) for mode in ['ui','world']]
    try:
        for label,command,boundary in phases:
            started=time.monotonic();process=None
            result={'label':label,'command':command,'native_helper_budget_seconds':900 if label in ['ui','world'] else None}
            results.append(result)
            print('GUIDANCE_PHASE_START '+label,flush=True)
            try:
                with (output/(label+'-helper.log')).open('w') as log:
                    process=subprocess.Popen(command,cwd=project,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
                    result['owned_helper_pid_pgid']=process.pid
                    result['started_unix']=time.time()
                    result['exit_code']=process.wait()
            finally:
                if process is not None:
                    try:
                        os.killpg(process.pid,signal.SIGTERM)
                        try:process.wait(timeout=5)
                        except subprocess.TimeoutExpired:os.killpg(process.pid,signal.SIGKILL);process.wait()
                        result['cleanup']='remaining owned helper group terminated'
                    except ProcessLookupError:result['cleanup']='owned helper group exited'
                result['ended_unix']=time.time()
                result['wall_seconds']=round(time.monotonic()-started,3)
                source.observe(boundary,force=True)
            manifest=output/label/'results.json'
            inner=json.loads(manifest.read_text()) if manifest.exists() else {}
            provenance=inner.get('source_provenance',inner.get('provenance',{}))
            result['inner_passed']=bool(inner.get('passed'));result['inner_source_reusable']=bool(provenance.get('reusable'))
            result['log_sha256']=hashlib.sha256((output/(label+'-helper.log')).read_bytes()).hexdigest()
            result['passed']=result['exit_code']==0 and result['inner_passed'] and result['inner_source_reusable'] and not source.blocked
            print('GUIDANCE_PHASE_END '+json.dumps(result),flush=True)
            if not result['passed']:return 1
        passed=True
    except BaseException as error:
        report['exception']=repr(error)
        raise
    finally:
        source.observe('finished original guidance acceptance',force=True)
        report['source']=source.write_report(output);report['ended_unix']=time.time()
        report['passed']=passed and report['source']['reusable']
        for name in ['ui','world']:
            folder=output/name
            if folder.is_dir():
                report[name+'_images']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(folder.glob('*.png'))}
        (output/'manifest.json').write_text(json.dumps(report,indent=2)+'\n')
        print(json.dumps({'passed':report['passed'],'head':head,'results':[{k:x.get(k) for k in ['label','passed','wall_seconds']} for x in results]}),flush=True)
    return 0 if report['passed'] else 1

if __name__=='__main__':
    def terminate(signum,_frame):raise SystemExit(128+signum)
    signal.signal(signal.SIGTERM,terminate)
    sys.exit(main())
