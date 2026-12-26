#!/usr/bin/env python3
"""Read local R1Hz power.csv at 1 Hz; send native-rate recorded snapshots over TCP.
No derived files, raw_modbus, account records or other data are read.
"""
from __future__ import annotations
import argparse, csv, datetime as dt, itertools, json, math, socket, statistics, time
from array import array
from pathlib import Path

DEFAULT_ROOT=Path.home()/"ai/datasets/R1Hz"
DAY=86400
BASE_DAYS=7
BASE_N=DAY*BASE_DAYS
RING=DAY+1
MISSING={"", "NA","N/A","NaN"}

def val(s):
    if s in MISSING:
        return None
    x=float(s)
    return x if math.isfinite(x) and x>=0 else None

def stamp(line):
    return int(line.split(b",",1)[0])

def seek_timestamp(fp, begin, target):
    """Find exact timestamp in sorted, newline-terminated power CSV, without a full scan."""
    fp.seek(0,2); lo=begin; hi=fp.tell(); best=None
    while lo<hi:
        mid=(lo+hi)//2
        if mid==begin:
            fp.seek(begin)
        else:
            fp.seek(mid-1)
            if fp.read(1)!=b"\n":
                fp.readline()
        pos=fp.tell()
        line=fp.readline()
        if not line:
            hi=mid
            continue
        ts=stamp(line)
        if ts>=target:
            best=pos; hi=mid
        else:
            lo=max(mid+1,fp.tell())
    if best is None:
        raise ValueError(f"Cannot find source timestamp {target}")
    fp.seek(best)
    if stamp(fp.readline())!=target:
        raise ValueError(f"Missing requested second {target}")
    fp.seek(best)

class History:
    """Bounded cumulative sum/count rings, exact 1s samples; sums yield integral Wh."""
    def __init__(self,keys):
        self.keys=keys; self.n=0
        self.s={k:array("d",[0])*RING for k in keys}
        self.b={k:array("I",[0])*RING for k in keys}
    def append(self,values):
        prev=self.n%RING; self.n+=1; i=self.n%RING
        for k,v in zip(self.keys,values):
            self.s[k][i]=self.s[k][prev]+(v or 0.)
            self.b[k][i]=self.b[k][prev]+int(v is None)
    def wh(self,key,end,seconds):
        if end-seconds<0 or self.n-(end-seconds)>DAY:
            return None
        a=(end-seconds)%RING; b=end%RING
        if self.b[key][b]!=self.b[key][a]:
            return None
        return round((self.s[key][b]-self.s[key][a])/3600,6)
    def hours(self,key):
        return [self.wh(key,self.n-3600*h,3600) for h in range(23,-1,-1)]

def frames(root:Path,start=None,speed=1.0):
    with (root/"appliances.csv").open(newline="") as f:
        labels={r["appliance_id"].lower():r["name"] for r in csv.DictReader(f)}
    with (root/"power.csv").open("rb") as f:
        header=f.readline().decode().strip().split(","); begin=f.tell()
        first=stamp(f.readline())
        keys=["main",*[k for k in header if k in labels and k!="main"]]
        if len(keys)!=19: raise ValueError(f"Expected main and 18 circuits, got {keys}")
        idx=[header.index(k) for k in keys]
        markidx=header.index("marker")
        if start is None: start=first+BASE_N
        if start<first+BASE_N: raise ValueError("Seven days of prior source rows required")
        seek_timestamp(f,begin,start-BASE_N)
        hist=History(keys)
        base_sum=0.; base_missing=0; base_positive_count=0; mean=0.; m2=0.
        previous=None; seq=0
        for raw in f:
            fields=raw.decode().strip("\r\n").split(",")
            ts=int(fields[0])
            if previous is not None and ts-previous!=1:
                raise ValueError(f"Nonconsecutive second at {ts}; replay stops instead of interpolating")
            previous=ts
            marker=fields[markidx]
            main=val(fields[idx[0]])
            if ts<start:
                if main is None: base_missing+=1
                else: base_sum+=main
                if main is not None and main>0 and marker=="":
                    base_positive_count+=1
                    dx=main-mean; mean+=dx/base_positive_count; m2+=dx*(main-mean)
                # Only the last 24h of circuit values are needed to seed the ring.
                if ts>=start-DAY: hist.append([val(fields[j]) for j in idx])
                continue
            values=[val(fields[j]) for j in idx]
            hist.append(values)
            quality={"s":"imputed","+":"imputed","":"observed","t":"time-marker","d":"duplicate-marker"}.get(marker,"flagged")
            devices=[]
            for k,v in zip(keys,values):
                devices.append(dict(id=k.upper(),label="Whole house" if k=="main" else labels[k],
                    role="total" if k=="main" else "load",rate_w=v,quality=quality,hourly_wh=hist.hours(k)))
            channel=dict(rate=main,rate_unit="W",rolling_24h=hist.wh("main",hist.n,DAY),
                         daily_mean=round(base_sum/(BASE_DAYS*3600),6) if not base_missing else None,
                         volume_unit="Wh",mean_rate=mean if base_positive_count else None,
                         std_rate=math.sqrt(max(0,m2/base_positive_count)) if base_positive_count else None,
                         quality=quality)
            yield dict(schema="living-currents/0.1",kind="replay",source="R1Hz",seq=seq,ts_ms=ts*1000,
                       cadence_ms=round(1000/speed),source_marker=marker,channels={"electricity":channel},
                       electricity_devices=devices,baseline_days=BASE_DAYS)
            seq+=1

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dataset",type=Path,default=DEFAULT_ROOT)
    p.add_argument("--port",type=int,default=8769)
    p.add_argument("--speed",type=float,default=1,help="1 = native recorded 1 Hz, 10 = 10 samples/s")
    p.add_argument("--start",help="UTC ISO timestamp; default first second after 7-day calibration")
    p.add_argument("--limit",type=int,default=0)
    a=p.parse_args()
    if not 1<=a.port<=65535 or not math.isfinite(a.speed) or not .01<=a.speed<=10 or a.limit<0:
        p.error("invalid speed (0.01..10), port or limit")
    t=None
    if a.start:
        parsed=dt.datetime.fromisoformat(a.start.replace("Z","+00:00"))
        if parsed.tzinfo is None or parsed.utcoffset()!=dt.timedelta(0) or parsed.microsecond: p.error("use UTC integer second")
        t=int(parsed.timestamp())
    with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as s:
        s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
        s.bind(("127.0.0.1",a.port)); s.listen(2)
        print("R1Hz replay listening at 127.0.0.1:%d; preparing 7-day baseline on connection" % a.port,flush=True)
        while True:
            conn,_=s.accept()
            with conn:
                conn.settimeout(5)
                try:
                    deadline=None
                    for f in itertools.islice(frames(a.dataset,t,a.speed),a.limit or None):
                        if deadline is None:
                            deadline=time.monotonic()
                            print("First source UTC",dt.datetime.fromtimestamp(f["ts_ms"]/1000,dt.timezone.utc).isoformat(),flush=True)
                        conn.sendall((json.dumps(f,separators=(",",":"),allow_nan=False)+"\n").encode())
                        deadline+=1/a.speed
                        time.sleep(max(0,deadline-time.monotonic()))
                except OSError:
                    pass
if __name__=="__main__": main()
