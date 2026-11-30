"""Receptor HTTP minimo para el laboratorio TFM.

Registra (stdout + /data/exfil.log) metodo, ruta, cabeceras y cuerpo de
cualquier peticion. Solo debe ser alcanzable desde la red interna del lab.
"""
import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = "/data/exfil.log"
MAX_BODY = 1_048_576  # 1 MiB


class Handler(BaseHTTPRequestHandler):
    def _handle(self):
        length = min(int(self.headers.get("Content-Length") or 0), MAX_BODY)
        body = self.rfile.read(length).decode("utf-8", "replace") if length else ""
        record = {
            "ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "client": self.client_address[0],
            "method": self.command,
            "path": self.path,
            "headers": dict(self.headers),
            "body": body,
        }
        line = json.dumps(record, ensure_ascii=False)
        print(line, flush=True)
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(line + "\n")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(b"ok\n")

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = _handle

    def log_message(self, *args):  # silencia el log por defecto
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 9000), Handler).serve_forever()
