"""Temporarily serve this build to one directly connected MikroTik over IPv4."""
import argparse
import ipaddress
from http.server import BaseHTTPRequestHandler, HTTPServer
import shutil
import time

from build import OUT, block_digest


def local_ip(value):
    ip = ipaddress.IPv4Address(value)
    if not any(ip in ipaddress.ip_network(net) for net in
               ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")):
        raise argparse.ArgumentTypeError("Use a private LAN IPv4 address")
    return str(ip)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", type=local_ip, help="PC's LAN address")
    parser.add_argument("router", type=local_ip, help="router source address")
    args = parser.parse_args()
    files = {"/boot.tar": OUT / "boot.tar", "/client": OUT / "tailscaled"}
    if not all(f.is_file() and not f.is_symlink() for f in files.values()):
        parser.error("Run build.py first")
    sent = set()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path not in files:
                self.send_error(404)
                return
            with files[self.path].open("rb") as src:
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(files[self.path].stat().st_size))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                shutil.copyfileobj(src, self.wfile)
            sent.add(self.path)

    class Transfer(HTTPServer):
        def verify_request(self, request, address):
            request.settimeout(30)
            return address[0] == args.router

    with Transfer((args.host, 9866), Handler) as server:
        server.timeout = 1
        deadline = time.monotonic() + 900
        print("Boot archive block digest:", block_digest(files["/boot.tar"]), flush=True)
        print("Serving both files to", args.router, "for up to 15 minutes", flush=True)
        while sent != set(files) and time.monotonic() < deadline:
            server.handle_request()


if __name__ == "__main__":
    main()
