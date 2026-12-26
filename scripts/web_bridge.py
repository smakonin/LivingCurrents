#!/usr/bin/env python3
"""Local, allowlisted, one-way TCP JSON-lines to WebSocket gateway.

Serves the Godot web build and upgrades only same-origin loopback requests.
No arbitrary remote proxy, public binding, TLS termination, or client writes.
"""
from __future__ import annotations
import argparse, base64, hashlib, http.server, select, socket, struct, urllib.parse
from pathlib import Path

MAX=65536
GUID="258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

def endpoint(raw):
    parsed=urllib.parse.urlsplit(raw)
    if parsed.scheme!="tcp" or not parsed.hostname or parsed.username or parsed.password or parsed.path or parsed.query or parsed.fragment:
        raise ValueError(f"Expected tcp://host:port, got {raw}")
    port=parsed.port
    if port is None or not 1<=port<=65535:
        raise ValueError("TCP endpoint requires a port")
    return parsed.hostname.lower(),port

def frame(payload,opcode=1):
    size=len(payload)
    header=bytes([0x80|opcode])
    if size<126: header+=bytes([size])
    elif size<65536: header+=bytes([126])+struct.pack("!H",size)
    else: header+=bytes([127])+struct.pack("!Q",size)
    return header+payload

def handler(root,allowed,port):
    permitted_hosts={f"127.0.0.1:{port}",f"localhost:{port}"}
    permitted_origins={f"http://{h}" for h in permitted_hosts}
    class LocalBridge(http.server.SimpleHTTPRequestHandler):
        protocol_version="HTTP/1.1"
        def __init__(self,*a,**kw):
            super().__init__(*a,directory=str(root),**kw)
        def end_headers(self):
            self.send_header("X-Content-Type-Options","nosniff")
            self.send_header("Cache-Control","no-store")
            super().end_headers()
        def list_directory(self,path):
            self.send_error(403)
        def do_GET(self):
            if self.headers.get("Host","") not in permitted_hosts:
                self.send_error(403,"Loopback host required")
                return
            dest=urllib.parse.urlsplit(self.path)
            if dest.path!="/stream":
                super().do_GET()
                return
            if self.headers.get("Origin") not in permitted_origins:
                self.send_error(403,"Only the locally served viewer may connect")
                return
            if (self.headers.get("Upgrade","").lower()!="websocket"
                or "upgrade" not in self.headers.get("Connection","").lower()
                or self.headers.get("Sec-WebSocket-Version")!="13"):
                self.send_error(400,"WebSocket upgrade required")
                return
            key=self.headers.get("Sec-WebSocket-Key","")
            try:
                if len(base64.b64decode(key,validate=True))!=16: raise ValueError()
                q=urllib.parse.parse_qs(dest.query,strict_parsing=True)
                if set(q)!={"target"} or len(q["target"])!=1: raise ValueError()
                target=endpoint(q["target"][0])
            except (ValueError,KeyError):
                self.send_error(400,"Invalid stream URL or handshake")
                return
            if target not in allowed:
                self.send_error(403,"TCP endpoint is not in this bridge's allowlist")
                return
            try:
                upstream=socket.create_connection(target,timeout=4)
            except OSError:
                self.send_error(502,"TCP producer not reachable")
                return
            with upstream:
                accept=base64.b64encode(hashlib.sha1((key+GUID).encode("ascii")).digest()).decode("ascii")
                self.send_response(101,"Switching Protocols")
                self.send_header("Upgrade","websocket")
                self.send_header("Connection","Upgrade")
                self.send_header("Sec-WebSocket-Accept",accept)
                self.end_headers()
                self.close_connection=True
                self.connection.settimeout(5)
                buf=bytearray()
                try:
                    while True:
                        readable,_,_=select.select([upstream,self.connection],[],[],5)
                        if self.connection in readable:
                            # This gateway is server-to-client only. Any browser
                            # traffic (normally masked close) ends its session.
                            self.connection.recv(4096)
                            break
                        if upstream in readable:
                            data=upstream.recv(MAX)
                            if not data: break
                            buf.extend(data)
                            while True:
                                end=buf.find(b"\n")
                                if end<0: break
                                if end>MAX: raise ValueError("Oversized frame")
                                line=bytes(buf[:end+1]); del buf[:end+1]
                                line.decode("utf-8",errors="strict")
                                self.connection.sendall(frame(line))
                            if len(buf)>MAX: raise ValueError("Oversized partial frame")
                except (OSError,ValueError,UnicodeError):
                    pass
                finally:
                    try: self.connection.sendall(frame(struct.pack("!H",1000),opcode=8))
                    except OSError: pass
    return LocalBridge

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--port",type=int,default=8779)
    p.add_argument("--allow",action="append",default=[],help="explicit TCP endpoint to permit (repeatable)")
    p.add_argument("--directory",type=Path,default=Path(__file__).resolve().parents[1]/"web")
    a=p.parse_args()
    if not 1<=a.port<=65535 or not (a.directory/"index.html").is_file(): p.error("valid port and exported web/index.html required")
    try: allowed={endpoint(raw) for raw in (a.allow or ["tcp://127.0.0.1:8769"])}
    except ValueError as e: p.error(str(e))
    print(f"Living Currents viewer: http://127.0.0.1:{a.port}/; permitted sources: {sorted(allowed)}",flush=True)
    with http.server.ThreadingHTTPServer(("127.0.0.1",a.port),handler(a.directory.resolve(),allowed,a.port)) as server:
        server.serve_forever()
if __name__=="__main__": main()
