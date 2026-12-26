import base64, http.client, socket, socketserver, struct, sys, tempfile, threading, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
from web_bridge import endpoint,frame,handler
import http.server

class Source(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.sendall(b'{"sample":1}\n')

class BridgeTests(unittest.TestCase):
    def test_endpoints(self):
        self.assertEqual(endpoint("tcp://localhost:8769"),("localhost",8769))
        for invalid in ["http://localhost:8769","tcp://localhost","tcp://u:p@localhost:8769","tcp://localhost:8769/file"]:
            with self.assertRaises(ValueError): endpoint(invalid)
        self.assertEqual(frame(b"abc"),b"\x81\x03abc")
        self.assertEqual(frame(b"x"*126)[:4],b"\x81\x7e\x00\x7e")
    def test_loopback_gateway(self):
        with socketserver.ThreadingTCPServer(("127.0.0.1",0),Source) as source:
            source.daemon_threads=True
            threading.Thread(target=source.serve_forever,daemon=True).start()
            with tempfile.TemporaryDirectory() as root:
                Path(root,"index.html").write_text("test")
                with http.server.ThreadingHTTPServer(("127.0.0.1",0),http.server.SimpleHTTPRequestHandler) as server:
                    server.daemon_threads=True
                    port=server.server_port
                    server.RequestHandlerClass=handler(Path(root),{("127.0.0.1",source.server_address[1])},port)
                    threading.Thread(target=server.serve_forever,daemon=True).start()
                    try:
                        allowed=f"/stream?target=tcp%3A%2F%2F127.0.0.1%3A{source.server_address[1]}"
                        denied="/stream?target=tcp%3A%2F%2F127.0.0.1%3A1"
                        def request(path,origin):
                            headers={"Origin":origin,"Upgrade":"websocket","Connection":"Upgrade","Sec-WebSocket-Version":"13","Sec-WebSocket-Key":base64.b64encode(b"0123456789abcdef").decode()}
                            c=http.client.HTTPConnection("127.0.0.1",port,timeout=3)
                            c.request("GET",path,headers=headers)
                            r=c.getresponse()
                            status=r.status
                            c.close()
                            return status
                        self.assertEqual(request(allowed,"https://example.invalid"),403)
                        self.assertEqual(request(denied,f"http://127.0.0.1:{port}"),403)
                        with socket.create_connection(("127.0.0.1",port),timeout=3) as client:
                            handshake=f"GET {allowed} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nOrigin: http://127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {base64.b64encode(b'0123456789abcdef').decode()}\r\n\r\n"
                            client.sendall(handshake.encode())
                            data=b""
                            while b"\r\n\r\n" not in data: data+=client.recv(4096)
                            header,payload=data.split(b"\r\n\r\n",1)
                            self.assertIn(b"101 Switching Protocols",header)
                            while len(payload)<2: payload+=client.recv(4096)
                            length=payload[1]&127
                            while len(payload)<2+length: payload+=client.recv(4096)
                            self.assertEqual(payload[2:2+length],b'{"sample":1}\n')
                    finally:
                        server.shutdown()
            source.shutdown()
if __name__=="__main__": unittest.main()
