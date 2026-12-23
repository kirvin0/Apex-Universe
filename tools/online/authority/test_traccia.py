"""Two native clients, disposable credentials and real loopback services."""
import importlib.util
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time
from package import build, GAME, HERE

def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1",0))
        return str(sock.getsockname()[1])

def main():
    gd=os.environ["GODOT_EXE"]
    with tempfile.TemporaryDirectory() as tmp:
        base=Path(tmp)
        os.environ["CREDENTIALS_DIRECTORY"]=tmp
        (base/"traccia.key").write_bytes(secrets.token_bytes(32))
        spec=importlib.util.spec_from_file_location("cloud", HERE.parent/"cloud.py")
        cloud=importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cloud)
        env=dict(os.environ, HOME=tmp, USERPROFILE=tmp, APPDATA=tmp, XDG_DATA_HOME=tmp, RACE_PORT=port(), PORT=port())
        for seat in (1,2):
            nonce=secrets.token_hex(24)
            env["TEST_NONCE_"+str(seat)]=nonce
            env["TEST_PASS_"+str(seat)]=cloud.traccia_pass(seat,nonce)
        build(base/"race")
        cmd=[gd,"--headless","--path",str(base/"race")]
        subprocess.run(cmd+["--import"],env=env,check=True,timeout=60,stdout=subprocess.DEVNULL)
        with (base/"service.log").open("w+") as log:
            children=[]
            try:
                for args in [cmd+["--script","res://server.gd"], [sys.executable,"-B",str(HERE.parent/"relay.py")]]:
                    children.append(subprocess.Popen(args,env=env,stdout=log,stderr=subprocess.STDOUT))
                time.sleep(1.)
                test=[gd,"--headless","--path",str(GAME),"--script","res://scripts/network/tests/test_traccia.gd","--",
                      "ws://127.0.0.1:"+env["RACE_PORT"]+"/online/race","ws://127.0.0.1:"+env["PORT"]+"/ws"]
                run=subprocess.run(test,env=env,capture_output=True,timeout=65,text=True)
                output=run.stdout+run.stderr
                print(output[:2600])
            finally:
                for p in children:
                    p.terminate()
                    p.wait(timeout=5)
                log.seek(0)
                service=log.read()
                print(service[:1800])
            if run.returncode or "ERROR" in output+service or "Traccia failures 0" not in output:
                sys.exit(1)
if __name__=="__main__":
    main()
