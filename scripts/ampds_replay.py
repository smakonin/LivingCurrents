#!/usr/bin/env python3
"""Read AMPds2 CSVs in place and serve the v0.1 EoC protocol on loopback.
References: https://doi.org/10.1038/sdata.2016.37 (Table 4);
https://github.com/smakonin/AMPds/blob/master/make_AMPds2_pulse.py.
No output copy of the dataset; no network access beyond the local client.
"""
from __future__ import annotations
import argparse, csv, datetime as dt, itertools, json, math, socket, statistics, time
from collections import deque
from contextlib import ExitStack
from pathlib import Path

DAY=1440
BASE_DAYS=7
BASE_ROWS=BASE_DAYS*DAY+1
UTILITY={
    "electricity":("Electricity_WHE.csv","P","Pt",1.0,"W","Wh"),
    "water":("Water_WHW.csv","inst_rate","counter",1.0,"L/min","L"),
    # AMPds2 gas counters are cubic decimetres, rate dm3/h.
    "natural_gas":("NaturalGas_WHG.csv","inst_rate","counter",.001,"m3/h","m3")
}
DEVICES=[
    ("HPE","HVAC"),("FGE","Fridge"),("FRE","Freezer"),("WOE","Wall oven"),("TVE","TV/PVR")
]
FILES={k:(f,r,c,factor) for k,(f,r,c,factor,_,_) in UTILITY.items()}
FILES.update({id:(f"Electricity_{id}.csv","P","Pt",1.0) for id,_ in DEVICES})
DEFAULT_ROOT=Path.home()/"ai/datasets/AMPds.v2"

def source_rows(root: Path, electrical_only=False):
    use={k:v for k,v in FILES.items() if not electrical_only or k not in ("water","natural_gas")}
    with ExitStack() as stack:
        readers={k:csv.DictReader(stack.enter_context((root/f).open(newline=""))) for k,(f,_,_,_) in use.items()}
        last=None
        for rows in itertools.zip_longest(*readers.values()):
            if any(r is None for r in rows):
                raise ValueError("AMPds2 files have different lengths")
            out={}
            for (k,(_,r,c,factor)),row in zip(use.items(),rows):
                raw=row["unix_ts"]
                stamp=int(raw)
                # '+' is AMPds2's flag for algorithmically reconstructed rows.
                rate=float(row[r])*factor
                counter=float(row[c])*factor
                if not math.isfinite(rate) or not math.isfinite(counter):
                    raise ValueError(f"{k} nonfinite value at {stamp}")
                out[k]=(stamp,rate if rate>=0 else None,counter,raw.startswith("+"))
            stamps={v[0] for v in out.values()}
            if len(stamps)!=1:
                raise ValueError(f"Timestamp mismatch: {stamps}")
            stamp=stamps.pop()
            if last is not None and stamp-last!=60:
                raise ValueError(f"Non-minute cadence at {stamp}")
            last=stamp
            yield stamp,out

def stats(history, key):
    first=history[0][key][2]; last=history[-1][key][2]
    daily=(last-first)/BASE_DAYS
    rates=[x[key][1] for x in history if x[key][1] is not None and x[key][1]>0 and not x[key][3]]
    return dict(daily_mean=daily if daily>=0 else None,mean_rate=statistics.fmean(rates) if rates else None,
                std_rate=statistics.pstdev(rates) if rates else None)

def delta(now, old, key):
    value=now[key][2]-old[key][2]
    return round(value,6) if value>=0 else None

def device_history(current,history,key):
    # Oldest first: 24 consecutive 1h bins ending at this source timestamp.
    points=[history[-h*60] for h in range(24,0,-1)]+[current]
    return [delta(b,a,key) for a,b in zip(points,points[1:])]

def frame_generator(root, start=None, speed=60.0, electrical_only=False):
    history=deque(maxlen=BASE_ROWS)
    baseline=None; seq=0
    cadence_ms=round(60000/speed)
    for stamp,current in source_rows(root,electrical_only):
        if len(history)<BASE_ROWS or (start is not None and stamp<start):
            history.append(current)
            continue
        if baseline is None:
            baseline={k:stats(history,k) for k in UTILITY if k in current}
            if start is not None and stamp!=start:
                raise ValueError("Requested start must align with a minute and follow the 7-day baseline")
        channels={}
        for k,(_,_,_,_,ru,vu) in UTILITY.items():
            if k not in current: continue
            x=current[k]
            channels[k]=dict(rate=x[1],rate_unit=ru,rolling_24h=delta(current,history[-DAY],k),
                             volume_unit=vu,quality="imputed" if x[3] else "observed",**baseline[k])
        devs=[]
        for key,label in [("electricity","House"),*DEVICES]:
            x=current[key]
            devs.append(dict(id="WHE" if key=="electricity" else key,label=label,
                             role="total" if key=="electricity" else "load",rate_w=x[1],
                             quality="imputed" if x[3] else "observed",hourly_wh=device_history(current,history,key)))
        # Explicitly derived remainder from non-overlapping selected loads.
        if all(d["rate_w"] is not None for d in devs):
            rate=devs[0]["rate_w"]-sum(d["rate_w"] for d in devs[1:])
        else: rate=None
        residual=[]
        for i in range(24):
            vals=[d["hourly_wh"][i] for d in devs]
            rem=vals[0]-sum(vals[1:]) if all(v is not None for v in vals) else None
            residual.append(round(rem,6) if rem is not None and rem>=0 else None)
        devs.append(dict(id="OTHER",label="Other (derived)",role="load",
                         rate_w=rate if rate is not None and rate>=0 else None,
                         quality="derived",hourly_wh=residual))
        yield dict(schema="living-currents/0.1",source="AMPds2",kind="replay",seq=seq,ts_ms=stamp*1000,
                   cadence_ms=cadence_ms,channels=channels,electricity_devices=devs,
                   baseline_days=BASE_DAYS)
        seq+=1
        history.append(current)
    if baseline is None:
        raise ValueError("No replay samples after required baseline")

def serve(a):
    # Prepare first record before opening socket: fail early if dataset invalid.
    start=None if not a.start else int(dt.datetime.fromisoformat(a.start.replace("Z","+00:00")).timestamp())
    gen=frame_generator(a.dataset,start,a.speed,a.electricity_only)
    first=next(gen)
    print("Ready: AMPds2 original timestamps, replay speed",a.speed,"x; first source UTC",
          dt.datetime.fromtimestamp(first["ts_ms"]/1000,dt.timezone.utc).isoformat(),flush=True)
    period=60/a.speed
    with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as s:
        s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
        s.bind(("127.0.0.1",a.port)); s.listen(2)
        print(f"Listening at 127.0.0.1:{a.port}",flush=True)
        while True:
            conn,_=s.accept()
            with conn:
                conn.settimeout(5)
                try:
                    frames=itertools.chain([first],gen)
                    if a.limit: frames=itertools.islice(frames,a.limit)
                    deadline=time.monotonic()
                    for f in frames:
                        conn.sendall((json.dumps(f,separators=(",",":"),allow_nan=False)+"\n").encode())
                        deadline+=period
                        time.sleep(max(0,deadline-time.monotonic()))
                except OSError:
                    pass
            # New connection starts a fresh, explicit replay session.
            gen=frame_generator(a.dataset,start,a.speed,a.electricity_only)
            first=next(gen)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dataset",type=Path,default=DEFAULT_ROOT)
    p.add_argument("--port",type=int,default=8769)
    p.add_argument("--speed",type=float,default=60,help="dataset seconds per real second; 60 sends one minute per second")
    p.add_argument("--start",help="UTC ISO timestamp, e.g. 2012-04-08T07:01:00Z (at least seven days of earlier data required)")
    p.add_argument("--electricity-only",action="store_true")
    p.add_argument("--limit",type=int,default=0,help="number of frames per client; 0 = all")
    a=p.parse_args()
    if not 1<=a.port<=65535 or not math.isfinite(a.speed) or not .2<=a.speed<=600 or a.limit<0:
        p.error("port, speed (0.2..600), or limit invalid")
    if a.start:
        v=dt.datetime.fromisoformat(a.start.replace("Z","+00:00"))
        if v.tzinfo is None or v.utcoffset()!=dt.timedelta(0) or v.second or v.microsecond:
            p.error("--start must be on a UTC minute")
    serve(a)
if __name__=="__main__": main()
