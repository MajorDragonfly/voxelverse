from pathlib import Path
import fcntl, hashlib, json, os, shutil, signal, socket, subprocess, sys, time
overall_deadline=time.monotonic()+420
project=Path('/workspace/scratch/c2e0ac7bb64f/flint-tools-work')
out=Path(__file__).resolve().parent
sys.path.insert(0,str(project/'tools'))
from validation_support import isolated_env
from validation_provenance import SourceRun
from review_r32_02_host_slot import snapshot
locks=[]
for path in ['/tmp/voxelverse-heavy.lock',f'/tmp/voxelverse-r32-{socket.gethostname()}-heavy.lock']:
    handle=open(path,'a+');fcntl.flock(handle,fcntl.LOCK_EX|fcntl.LOCK_NB);locks.append(handle)
source_run=SourceRun(project)
source_run.begin_report(out)
first=snapshot(project)
if first['godot']: raise SystemExit('Godot active: '+json.dumps(first['godot']))
env=isolated_env(out/'user')
profile=Path(env['XDG_DATA_HOME'])/'godot/app_userdata/Voxelverse'
if profile.exists(): raise SystemExit('Existing native profile: refusing overwrite')
shutil.copytree('/workspace/scratch/c2e0ac7bb64f/flint-tools-replay/held/Voxelverse',profile)
command=['/workspace/scratch/2f8386eb9e8b/render-env/run-display','/workspace/scratch/2f8386eb9e8b/godot_engine/Godot_v4.6.3-stable_linux.x86_64','--path',str(project),'--rendering-method','gl_compatibility','--audio-driver','Dummy','--resolution','1280x720','--script',str(out/'replay.gd'),'--','--capture-dir',str(out)]
source=lambda:subprocess.check_output(['git','status','--porcelain'],cwd=project,text=True)
metadata={'helper_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'actual_profile_provenance':json.loads(Path('/workspace/scratch/c2e0ac7bb64f/flint-tools-replay/held/capture-source.json').read_text()),'command':command,'head':subprocess.check_output(['git','rev-parse','HEAD'],cwd=project,text=True).strip(),'tree':subprocess.check_output(['git','rev-parse','HEAD^{tree}'],cwd=project,text=True).strip(),'harness_sha256':hashlib.sha256((out/'replay.gd').read_bytes()).hexdigest(),'source_before':source(),'host_before':first,'started':time.time()}
with (out/'native.log').open('x') as log, (out/'host.jsonl').open('x') as monitor:
    process=subprocess.Popen(command,cwd=project,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    deadline=overall_deadline
    while process.poll() is None:
        if time.monotonic() >= deadline:
            os.killpg(process.pid,signal.SIGTERM)
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired: os.killpg(process.pid,signal.SIGKILL);process.wait()
            metadata['original_runtime_contract_timeout_seconds']=420
            metadata['timed_out']=True
            break
        monitor.write(json.dumps(snapshot(project))+'\n');monitor.flush()
        try: process.wait(timeout=.5)
        except subprocess.TimeoutExpired: pass
source_run.observe('native', force=True)
metadata['provenance']=source_run.write_report(out)
metadata.update(exit_code=process.returncode,source_after=source(),host_after=snapshot(project),finished=time.time())
metadata['images']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.glob('*.png')}
(out/'result.json').write_text(json.dumps(metadata,indent=2)+'\n')
metadata['source_integrity_passed']=not source_run.blocked
(out/'result.json').write_text(json.dumps(metadata,indent=2)+'\n')
print(json.dumps(metadata,indent=2));sys.exit(process.returncode if process.returncode else int(source_run.blocked))
