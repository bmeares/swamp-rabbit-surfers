"""Serve the exported demo from a browser-trusted localhost origin."""

from argparse import ArgumentParser
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from webbrowser import open as open_browser


def main() -> None:
    parser = ArgumentParser(description="Serve the Greenville browser demo locally")
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument("--no-browser", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    if not (root / "index.html").is_file():
        parser.error("index.html is missing; run this script from the extracted Web demo ZIP")
    handler = partial(SimpleHTTPRequestHandler, directory=str(root))
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler) as server:
        url = f"http://localhost:{server.server_port}/"
        print(f"Greenville demo: {url}", flush=True)
        if not args.no_browser:
            open_browser(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
