"""Smooth, speech-window-driven portrait translation. No mouth deformation."""
import math

def smoothstep(x):
    x=max(0.,min(1.,x))
    return x*x*x*(x*(x*6-15)+10)

def speaker_offset(u,q,active):
    if not active or not 0<q<1 or u<=0:
        return 0.,0.
    duration=u/q
    edge=min(.24,duration*.28)
    env=smoothstep(u/edge)*smoothstep((duration-u)/edge)
    return env*1.35*math.sin(2*math.pi*u/1.4), -env*(3.0+1.8*math.sin(2*math.pi*u/1.15))

def self_test():
    # Regression gate for hard attack/release, excessive per-frame jumps and silent movement.
    for duration in (.12,.3,1.,3.,7.):
        points=[speaker_offset(i/30,i/30/duration,True) for i in range(math.ceil(duration*30)+2)]
        assert points[0]==points[-1]==(0.,0.)
        for a,b in zip(points,points[1:]):
            assert math.dist(a,b)<3.7,(duration,a,b)
        assert all(abs(x)<=1.35 and -4.8<=y<=0 for x,y in points)
        assert speaker_offset(duration*.5,.5,False)==(0.,0.)
    print("speaker_motion: boundary, frame displacement and listener regression passed")
if __name__=='__main__':
    self_test()
