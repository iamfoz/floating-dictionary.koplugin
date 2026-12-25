#!/usr/bin/env python3
"""A web server on this computer that says it is GitHub, with a certificate made for the test.

    python3 -I tls_server.py FOLDER NAME...

NAME: the host names in the certificate; "self-signed" as the first one leaves the authority out. FOLDER holds
release.json, which it sends for .../releases/latest, and package.zip for any other address. A download from github.com is
redirected to another host, as GitHub does. In FOLDER, it writes ca.pem, the authority to trust, requests.txt, and port, once
it is ready. It ends by itself after a minute.
"""
import fcntl
import http.server
import os
import socket
import ssl
import struct
import subprocess
import sys
import threading

folder, names = sys.argv[1], sys.argv[2:]
self_signed = names[0] == "self-signed"
if self_signed:
    names = names[1:]


def openssl(*arguments):
    subprocess.run(["openssl", *arguments], cwd=folder, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


KEY = ["-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes"]
with open(folder + "/names.cnf", "w") as f:
    f.write("subjectAltName=" + ",".join("DNS:" + name for name in names))
openssl("req", "-x509", *KEY, "-keyout", "ca.key", "-out", "ca.pem", "-days", "30", "-subj", "/CN=Test authority")
openssl("req", *KEY, "-keyout", "server.key", "-out", "server.csr", "-subj", "/CN=" + "api.github.com")
issuer = ["-signkey", "server.key"] if self_signed else ["-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial"]
openssl("x509", "-req", "-in", "server.csr", *issuer, "-out", "server.pem", "-days", "30", "-extfile", "names.cnf")

# The rig runs without a network, where even the computer itself cannot be reached until this.
try:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        flags = struct.unpack("16sH", fcntl.ioctl(s, 0x8913, struct.pack("16sH14x", b"lo", 0))[:18])[1]
        fcntl.ioctl(s, 0x8914, struct.pack("16sH14x", b"lo", flags | 1))
except OSError as error:
    print("lo:", error, flush=True)


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        host = self.headers.get("Host", "?")
        with open(folder + "/requests.txt", "a") as log:
            log.write(host + self.path + "\n")
        if host == "github.com":
            body = b"You are being redirected."
            self.send_response(302)
            self.send_header("Location", "https://release-assets.githubusercontent.com/package?name=a%20b")
        else:
            name = "release.json" if self.path.endswith("/releases/latest") else "package.zip"
            with open(folder + "/" + name, "rb") as f:
                body = f.read()
            self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(folder + "/server.pem", folder + "/server.key")
server.socket = context.wrap_socket(server.socket, server_side=True)
with open(folder + "/port.new", "w") as f:
    f.write(str(server.server_address[1]))
os.rename(folder + "/port.new", folder + "/port")
threading.Timer(60, lambda: os._exit(0)).start()
server.serve_forever()
