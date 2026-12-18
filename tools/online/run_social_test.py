"""Godot UI integration against isolated save and relay backends."""
from pathlib import Path
import os, socket, subprocess, sys, tempfile, threading, time
from urllib.request import urlopen
import cloud


def run():
    base = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory() as temp, cloud.Server(Path(temp)/"pilot.db") as server:
        threading.Thread(target=server.serve_forever,daemon=True).start()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1",0))
            port=sock.getsockname()[1]
        flags=getattr(subprocess,"CREATE_NO_WINDOW",0)
        env=dict(os.environ,PORT=str(port),APPDATA=temp,LOCALAPPDATA=temp,HOME=temp,
                 APEX_ISOLATED_ROOT=temp,XDG_DATA_HOME=temp)
        relay=subprocess.Popen([sys.executable,"-I","-B",str(base/"tools/online/relay.py")],
                    env=env,creationflags=flags)
        try:
            for _ in range(50):
                try:
                    with urlopen(f"http://127.0.0.1:{port}/online/health",timeout=.4):
                        break
                except OSError:
                    time.sleep(.1)
            else:
                raise RuntimeError("no loopback relay")
            flags_display=["--headless"] if not env.get("FRIEND_CAPTURE") else [
                "--windowed","--resolution","1536x864","--position","-2500,-1900","--max-fps","30"]
            args=[os.environ.get("GODOT_EXE","godot"),*flags_display,"--audio-driver","Dummy",
                  "--path",str(base/"games/apex-grand-prix-godot"),"--script","res://tests/pilot_friends_test.gd",
                  "--",f"http://127.0.0.1:{server.server_port}/pilot/v1/save",f"ws://127.0.0.1:{port}/ws"]
            proc=subprocess.run(args,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                creationflags=flags,timeout=185)
            print(proc.stdout.decode("utf8","replace"))
            return proc.returncode or int(b"FRIENDS " not in proc.stdout or b"ERROR:" in proc.stdout)
        finally:
            relay.terminate()
            relay.wait(timeout=10)
            server.shutdown()


if __name__=="__main__":
    sys.exit(run())