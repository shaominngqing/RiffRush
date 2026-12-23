"""Serve a Flutter release in a phone-sized local preview."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
from pathlib import Path
from urllib.parse import urlsplit


class PreviewHandler(SimpleHTTPRequestHandler):
    def send_head(self):
        path = urlsplit(self.path).path
        if path in ("/", "/index.html"):
            root = Path(self.directory)
            # Rebuilding the app changes the URLs of its loader, code and assets together.
            revision = (root / "flutter_bootstrap.js").stat().st_mtime_ns
            return self.html(f"""<!doctype html>
<html lang="zh-CN"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>RiffRush</title>
<link rel="icon" href="/favicon.png">
<style>
  body {{ margin: 0; height: 100vh; height: 100dvh; display: grid;
         place-items: center; background: #1a1620; }}
  iframe {{ display: block; width: min(390px, 100vw); height: min(844px, 100%);
           border: 0; background: #100c19; }}
  @media (min-width: 430px) {{
    iframe {{ border-radius: 16px; box-shadow: 0 0 0 1px #493c52; }}
  }}
</style></head><body>
<iframe src="/_preview/{revision}/index.html" title="RiffRush 手机预览" allow="autoplay"></iframe>
</body></html>""")

        if path.startswith("/_preview/"):
            revision, slash, asset = self.path[len("/_preview/"):].partition("/")
            if not slash or not revision.isdecimal():
                self.send_error(404)
                return None
            if asset.split("?", 1)[0] in ("", "index.html"):
                page = (Path(self.directory) / "index.html").read_text()
                return self.html(page.replace('<base href="/">', f'<base href="/_preview/{revision}/">'))
            self.path = "/" + asset
        return super().send_head()

    def html(self, page):
        body = page.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        return BytesIO(body)

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--port", type=int, default=18469)
    args = parser.parse_args()
    directory = args.directory.resolve()
    if not (directory / "flutter_bootstrap.js").is_file():
        parser.error(f"No Flutter web build in {directory}")
    handler = partial(PreviewHandler, directory=str(directory))
    ThreadingHTTPServer(("127.0.0.1", args.port), handler).serve_forever()
