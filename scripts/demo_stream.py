#!/usr/bin/env python3
"""Local synthetic demonstration producer. No household data is read."""
import argparse, json, math, socket, time

def frame(seq: int, now_ms: int) -> dict:
    def reading(rate, ru, total, baseline, vu, mean, std):
        return dict(rate=round(rate, 5), rate_unit=ru, rolling_24h=round(total, 5),
                    daily_mean=baseline, volume_unit=vu, mean_rate=mean, std_rate=std)
    t=seq * 0.23
    return dict(schema="living-currents/0.1", source="synthetic-demo", kind="synthetic",
                seq=seq, ts_ms=now_ms, channels={
                    "electricity":reading(700+550*(1+math.sin(t)), "W", 36500+12000*math.sin(t/3), 13000,"Wh",700,450),
                    "water":reading(2.8*max(0,math.sin(t*1.3)), "L/min",920+220*math.cos(t/3),350,"L",1.8,1.1),
                    "natural_gas":reading(.8*max(0,math.cos(t*.7)), "m3/h",14+4*math.sin(t/4),5,"m3",.35,.2)})
def line(obj):
    return (json.dumps(obj, separators=(",",":"), allow_nan=False)+"\n").encode("utf-8")
def serve(port, period, test):
    with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as s:
        s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
        s.bind(("127.0.0.1",port)); s.listen()
        print(f"Synthetic EoC producer listening at 127.0.0.1:{port}",flush=True)
        while True:
            conn,addr=s.accept()
            with conn:
                conn.settimeout(3)
                try:
                    seq=0
                    if test:
                        epoch=int(time.time()*1000)
                        a=line(frame(0,epoch)); b=line(frame(1,epoch+1)); c=line(frame(2,epoch+2))
                        conn.sendall(a[:19]); time.sleep(.05)
                        conn.sendall(a[19:]+b+b"not-json\n"+c); seq=3
                    while True:
                        conn.sendall(line(frame(seq,int(time.time()*1000))))
                        seq+=1; time.sleep(period)
                except (OSError,TimeoutError):
                    pass
if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--port",type=int,default=8769)
    p.add_argument("--period",type=float,default=1)
    p.add_argument("--test-framing",action="store_true")
    a=p.parse_args()
    if not 1<=a.port<=65535 or a.period<=0: p.error("invalid port/period")
    serve(a.port,a.period,a.test_framing)
