"""Exercise publishing against a local fake release API, never the real server."""
import json
import os
from pathlib import Path
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlsplit

ASSETS = ("bees-linux-x86_64", "SHA256SUMS", "bees-source.tar.gz", "COPYING", "BUILDINFO.txt")
SHA = "a" * 40
SELECTION = json.loads(Path("selection.json").read_text())
TAG = SELECTION["tag"]


def exercise(mode):
    state = {"created": False, "assets": [], "published": False}

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def check_auth(self):
            assert self.headers["Authorization"] == "token test-only", self.headers["Authorization"]

        def reply(self, status, body):
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            self.check_auth()
            if mode == "wrong-tag":
                self.reply(200, {"commit": {"sha": "b" * 40}})
            else:
                self.reply(404, {})

        def do_POST(self):
            self.check_auth()
            data = self.rfile.read(int(self.headers["Content-Length"]))
            if self.path.endswith("/releases"):
                payload = json.loads(data)
                assert payload["draft"] is True and payload["target_commitish"] == SHA
                assert payload["tag_name"] == TAG
                state["created"] = True
                self.reply(201, {"id": 7})
            else:
                name = parse_qs(urlsplit(self.path).query)["name"][0]
                assert name in ASSETS and state["created"]
                if mode == "failed-upload" and name == "SHA256SUMS":
                    self.reply(500, {})
                    return
                original = Path("dist", name).read_bytes()
                assert original in data
                state["assets"].append(name)
                self.reply(201, {"name": name, "size": len(original)})

        def do_PATCH(self):
            self.check_auth()
            payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            assert payload == {"draft": False} and tuple(state["assets"]) == ASSETS
            state["published"] = True
            self.reply(200, {"tag_name": TAG, "draft": False})

    server = HTTPServer(("127.0.0.1", 0), Handler)
    worker = threading.Thread(target=server.serve_forever, daemon=True)
    worker.start()
    env = dict(os.environ, FORGEJO_URL=f"http://127.0.0.1:{server.server_port}",
               FORGEJO_REPO="test/bees-build", FORGEJO_TOKEN="test-only", FORGEJO_SHA=SHA)
    try:
        result = subprocess.run(["bash", "scripts/publish.sh"], env=env, capture_output=True, text=True)
    finally:
        server.shutdown()
        server.server_close()
        worker.join()
    assert "test-only" not in Path("scripts/publish.sh").read_text()
    if mode == "success":
        assert result.returncode == 0 and state["published"], result.stderr
    else:
        assert result.returncode != 0 and not state["published"]
        if mode == "wrong-tag":
            assert not state["created"]
    print(f"Publisher protocol {mode}: passed")


for scenario in ("success", "wrong-tag", "failed-upload"):
    exercise(scenario)
