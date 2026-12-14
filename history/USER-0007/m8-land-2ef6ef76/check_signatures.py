from tools.validation_support import isolated_env,validation_editor
from pathlib import Path
import tempfile,subprocess,sys,os,time
p=Path(__file__).parent
before=time.monotonic()
with tempfile.TemporaryDirectory() as d,validation_editor(os.environ["GODOT"]) as engine:
    with open(p/"catalog_signatures.log","wb") as stream:
        r=subprocess.run([engine,"--headless","--path",".","--script",p/"catalog_signatures.gd"],env=isolated_env(Path(d)),stdout=stream,stderr=subprocess.STDOUT,timeout=390)
    log=(p/"catalog_signatures.log").read_text()
    print(round(time.monotonic()-before,2),log[-470:],flush=True)
    sys.exit(0 if r.returncode==0 and "ERROR" not in log and "CATALOG_SIGNATURES_PASSED 220" in log else 1)

