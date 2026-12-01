#!/usr/bin/env python3
"""Isolated authenticated loopback-only Xvfb/Mesa; never runs Godot implicitly."""
import argparse,json,os,secrets,signal,socket,subprocess,sys,tempfile,time
from pathlib import Path
BASE=Path(__file__).resolve().parent

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--display',type=int,default=263)
    p.add_argument('--width',type=int,default=1920)
    p.add_argument('--height',type=int,default=1080)
    p.add_argument('--diagnose',action='store_true')
    p.add_argument('command',nargs=argparse.REMAINDER)
    a=p.parse_args()
    if not(100<=a.display<=999 and 640<=a.width<=4096 and 480<=a.height<=2160): p.error('Display/screen outside supported bounded range')
    command=a.command[1:] if a.command[:1]==['--'] else a.command
    if not a.diagnose and not command:p.error('Provide --diagnose or -- command')
    logs=BASE/'logs'/('display-'+str(a.display)+'-'+str(time.time_ns()));logs.mkdir(parents=True)
    env=os.environ.copy()
    env.update(LIBGL_ALWAYS_SOFTWARE='1',LP_NUM_THREADS='2',LIBGL_DRIVERS_PATH=str(BASE/'root/usr/lib/x86_64-linux-gnu/dri'))
    env['LD_LIBRARY_PATH']=str(BASE/'root/usr/lib/x86_64-linux-gnu')+(':'+env['LD_LIBRARY_PATH'] if env.get('LD_LIBRARY_PATH') else '')
    env['DISPLAY']='127.0.0.1:'+str(a.display)
    with tempfile.TemporaryDirectory(prefix='xauth-',dir=BASE) as temporary:
        authority=Path(temporary)/'authority';authority.touch(mode=0o600)
        # Only this pipe sees the random cookie; it is never printed or logged.
        secret=secrets.token_hex(16)
        subprocess.run(['/usr/bin/xauth','-f',str(authority)],input='add '+env['DISPLAY']+' MIT-MAGIC-COOKIE-1 '+secret+'\n',text=True,check=True,stdout=subprocess.DEVNULL)
        env['XAUTHORITY']=str(authority)
        server_env=env.copy();server_env['LD_PRELOAD']=str(BASE/'loopback_bind.so')+(':'+env['LD_PRELOAD'] if env.get('LD_PRELOAD') else '')
        server_command=[str(BASE/'root/usr/bin/Xvfb'),':'+str(a.display),'-screen','0',f'{a.width}x{a.height}x24','-nolisten','unix','-nolisten','local','-listen','tcp','-auth',str(authority),'-noreset']
        metadata={'server_command':server_command,'display':env['DISPLAY'],'screen':[a.width,a.height,24],'access_control':'MIT-MAGIC-COOKIE-1, private0600 temporary authority','listeners':'IP bind restricted to loopback by Xvfb-only LD_PRELOAD; UNIX/local disabled','software_threads':2,'logs':str(logs)}
        (logs/'launcher.json').write_text(json.dumps(metadata,indent=2)+'\n')
        with (logs/'xvfb.log').open('w') as log:
            server=subprocess.Popen(server_command,env=server_env,stdout=log,stderr=subprocess.STDOUT)
            try:
                deadline=time.monotonic()+15
                while True:
                    if server.poll() is not None:raise RuntimeError('Xvfb exited; inspect '+str(logs/'xvfb.log'))
                    try:
                        with socket.create_connection(('127.0.0.1',6000+a.display),timeout=.2):break
                    except OSError:
                        if time.monotonic()>=deadline:raise RuntimeError('Xvfb readiness timeout')
                        time.sleep(.1)
                if a.diagnose:
                    glx=str(BASE/'root/usr/bin/glxinfo.x86_64-linux-gnu')
                    result=subprocess.run([glx,'-B'],env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=45)
                    (logs/'glxinfo-authorized.log').write_text(result.stdout)
                    empty=Path(temporary)/'empty-authority';empty.touch(mode=0o600)
                    denied_env=env.copy();denied_env['XAUTHORITY']=str(empty)
                    denied=subprocess.run([glx,'-B'],env=denied_env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=10)
                    (logs/'glxinfo-no-cookie.log').write_text(denied.stdout)
                    bound=subprocess.run(['ss','-ltn','sport','=',':'+str(6000+a.display)],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,check=True)
                    (logs/'listeners.log').write_text(bound.stdout)
                    listeners=[line.split()[3] for line in bound.stdout.splitlines() if line.startswith('LISTEN ')]
                    loopback=bool(listeners) and all(address.startswith('127.0.0.1:') or address.startswith('[::1]:') for address in listeners)
                    metadata.update(listening_addresses=listeners,loopback_verified=loopback)
                    metadata.update(authorized_exit=result.returncode,unauthorized_exit=denied.returncode,glxinfo=result.stdout,security_check=denied.returncode!=0)
                    (logs/'diagnosis.json').write_text(json.dumps(metadata,indent=2)+'\n')
                    print(json.dumps(metadata,indent=2))
                    return 0 if result.returncode==0 and denied.returncode!=0 and loopback else 1
                print(json.dumps({'display':env['DISPLAY'],'logs':str(logs),'command':command}),flush=True)
                return subprocess.run(command,env=env).returncode
            finally:
                server.terminate()
                try:server.wait(timeout=10)
                except subprocess.TimeoutExpired:server.kill();server.wait()

if __name__=='__main__':
    def terminate(signum, _frame): raise SystemExit(128+signum)
    signal.signal(signal.SIGTERM,terminate)
    try:sys.exit(main())
    except (RuntimeError,subprocess.SubprocessError,OSError) as error:
        print(str(error),file=sys.stderr);sys.exit(1)
