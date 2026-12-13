"""Conservative F0 outlier flag for approved anime voices, not identity verification."""
import math
import wave
from pathlib import Path
import numpy as np

def estimate(path):
    with wave.open(str(path),'rb') as w:
        if w.getnchannels()!=1 or w.getsampwidth()!=2:raise ValueError('expected mono s16')
        sr=w.getframerate()
        y=np.frombuffer(w.readframes(w.getnframes()),'<i2').astype(np.float32)/32768
    if sr>24000:
        y=y[::2];sr//=2
    size=int(sr*.05);lo=int(sr/650);hi=int(sr/110)
    vals=[]
    for i in range(0,len(y)-size,max(1,int(sr*.015))):
        x=y[i:i+size].copy();x-=x.mean()
        if x.std()<.012:continue
        ac=np.correlate(x,x,'full')[size-1:];ac/=max(ac[0],1e-9)
        a=ac[lo:hi]
        peaks=np.where((a[1:-1]>a[:-2])&(a[1:-1]>=a[2:]))[0]+1
        if not len(peaks):continue
        best=max(a[peaks]);cand=[k for k in peaks if a[k]>.87*best and a[k]>.45]
        if cand:vals.append(sr/(lo+min(cand)))
    if len(vals)<8:return {'median':None,'voiced_windows':len(vals)}
    return {'median':round(float(np.median(vals)),1),'voiced_windows':len(vals)}

def accept(stats,policy):
    m=stats['median']
    return m is not None and policy['pitchMedianMin']<=m<=policy['pitchMedianMax']
