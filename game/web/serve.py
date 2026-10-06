#!/usr/bin/env python3
"""Static server for the Godot web build: sends the cross-origin-isolation headers SharedArrayBuffer needs
(Cross-Origin-Opener-Policy: same-origin, Cross-Origin-Embedder-Policy: require-corp) and serves
pre-compressed files (name.br / name.gz next to name) with Content-Encoding when the browser accepts them.

    python3 serve.py [port] [--dir DIR]      # default port 8060, dir = this script's folder
"""
import argparse, functools, http.server, mimetypes, os, socketserver, sys

mimetypes.add_type("application/wasm", ".wasm")
mimetypes.add_type("application/octet-stream", ".pck")
mimetypes.add_type("text/javascript", ".js")

class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def send_head(self):
        path = self.translate_path(self.path.split("?", 1)[0].split("#", 1)[0])
        if os.path.isfile(path):
            accept = self.headers.get("Accept-Encoding", "")
            for enc, ext in (("br", ".br"), ("gzip", ".gz")):
                if enc in accept and os.path.isfile(path + ext):
                    stat = os.stat(path + ext)
                    etag = '"%x-%x"' % (stat.st_mtime_ns, stat.st_size)
                    if self.headers.get("If-None-Match") == etag:
                        self.send_response(304)
                        self.send_header("ETag", etag)
                        self.send_header("Vary", "Accept-Encoding")
                        self.end_headers()
                        return None
                    f = open(path + ext, "rb")
                    self.send_response(200)
                    self.send_header("Content-Type", self.guess_type(path))
                    self.send_header("Content-Encoding", enc)
                    self.send_header("Content-Length", str(os.fstat(f.fileno()).st_size))
                    self.send_header("Vary", "Accept-Encoding")
                    self.send_header("ETag", etag)
                    self.send_header("Last-Modified", self.date_time_string(stat.st_mtime))
                    self.end_headers()
                    return f
        return super().send_head()

    def log_message(self, fmt, *a):
        if os.environ.get("SERVE_QUIET"):
            return
        super().log_message(fmt, *a)

class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("port", nargs="?", type=int, default=8060)
    ap.add_argument("--dir", default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument("--bind", default="127.0.0.1")
    a = ap.parse_args()
    handler = functools.partial(Handler, directory=a.dir)
    with Server((a.bind, a.port), handler) as s:
        print("serving %s on http://%s:%d/ (COOP/COEP on)" % (a.dir, a.bind, a.port), flush=True)
        s.serve_forever()

if __name__ == "__main__":
    main()
