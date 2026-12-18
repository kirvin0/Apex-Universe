import tempfile, threading, subprocess, os, sys
from pathlib import Path
import cloud

if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temp:
        with cloud.Server(Path(temp)/"pilot.db") as server:
            threading.Thread(target=server.serve_forever,daemon=True).start()
            args = [sys.argv[1], "--headless","--audio-driver","Dummy","--path",
                str(Path(__file__).resolve().parents[2]/"games/apex-grand-prix-godot"),
                "--script","res://tests/pilot_sync_test.gd","--",f"http://127.0.0.1:{server.server_port}/pilot/v1/save"]
            run=subprocess.run(args,env=dict(os.environ,APPDATA=temp,LOCALAPPDATA=temp,HOME=temp),
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=220)
            print(run.stdout.decode('utf-8','replace'))
            server.shutdown()
            sys.exit(run.returncode or int(b"Cloud checks " not in run.stdout or b"SCRIPT ERROR:" in run.stdout))
