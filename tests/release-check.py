"""Exercise already-built release detection against a local fake API."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

selection = json.loads(Path("selection.json").read_text())
ASSETS = ("bees-linux-x86_64", "SHA256SUMS", "bees-source.tar.gz", "COPYING", "BUILDINFO.txt")


def exercise(mode):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            body = {"tag_name": selection["tag"], "draft": False, "prerelease": False,
                    "body": "Upstream commit: " + selection["commit"] + "\n",
                    "assets": [{"name": name, "size": 42} for name in ASSETS]}
            status = 200
            if mode == "missing":
                status, body = 404, {}
            elif mode == "incomplete":
                body["assets"] = body["assets"][:-1]
            elif mode == "retagged":
                body["body"] = "Upstream commit: " + "b" * 40 + "\n"
            elif mode == "lookup-error":
                status, body = 503, {}
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    server = HTTPServer(("127.0.0.1", 0), Handler)
    worker = threading.Thread(target=server.serve_forever, daemon=True)
    worker.start()
    with tempfile.NamedTemporaryFile() as output:
        env = dict(os.environ, FORGEJO_URL=f"http://127.0.0.1:{server.server_port}",
                   FORGEJO_REPO="test/bees-build", GITHUB_OUTPUT=output.name)
        try:
            result = subprocess.run(["bash", "scripts/check-release.sh"], env=env, capture_output=True, text=True)
        finally:
            server.shutdown()
            server.server_close()
            worker.join()
        if mode in ("missing", "complete"):
            assert result.returncode == 0, result.stderr
            expected = "true" if mode == "missing" else "false"
            assert f"publish={expected}" in Path(output.name).read_text()
        else:
            assert result.returncode != 0
    print(f"Already-built release {mode}: passed")


for scenario in ("missing", "complete", "incomplete", "retagged", "lookup-error"):
    exercise(scenario)
