import ctypes,numpy as np,os
from skimage.measure import marching_cubes
L=ctypes.CDLL(os.path.dirname(os.path.abspath(__file__))+'/libsdf.so'); F=np.float32; NP=19
fp=ctypes.POINTER(ctypes.c_float); ip=ctypes.POINTER(ctypes.c_int); cf=ctypes.c_float
def P_(a): return a.ctypes.data_as(fp)
def I_(a): return a.ctypes.data_as(ip)
L.cells_new.restype=ctypes.c_void_p
N_=ctypes.c_long
class Prims:
    G=0
    def __init__(s): s.p=[]; s.g=0
    def add(s,t,a,b,ra=0,rb=0,k=.02,mat=0,op=0,yaw=0,pitch=0,dir=None,dw=1.0,gid=0):
        if dir is None:
            dir=np.subtract(b,a) if t==0 else (0,0,0)
        n=np.linalg.norm(dir); dir=np.asarray(dir)/n if n>1e-6 else np.zeros(3)
        r=[t,op,k,mat,*a,*b,ra,rb,yaw,pitch,*dir,dw if n>1e-6 else 0,gid]
        s.p.append(r)
    def cone(s,a,b,ra,rb,**k): s.add(0,a,b,ra,rb,**k)
    def ell(s,c,r,**k): s.add(1,c,r,**k)
    def tor(s,c,ax,R,r,**k): ax=np.asarray(ax,float); s.add(2,c,ax/np.linalg.norm(ax),R,r,**k)
    def box(s,c,h,r=.004,roll=0.,**k): s.add(3,c,h,r,roll,**k)                     # half sizes h, edge radius r, turned by yaw (z), pitch (x), roll (y): local = Ry(-roll) Rx(-pitch) Rz(-yaw) (p-c)
    def cyl(s,a,b,ra,rb,r=.003,**k): s.add(4,a,b,ra,rb,yaw=r,**{'dir':np.subtract(b,a),**k})      # flat ends
    def rbox(s,c,h,ra=.012,rough=0.,roll=0.,sag=0.,**k): s.add(5,c,h,ra,rough,**k); s.p[-1][14]=roll; s.p[-1][15]=sag             # a stone, a turf: a rounded box with broken faces, turned by yaw, pitch, roll; sag bends its ends over what it lies on
    def brim(s,c,reach,th=.007,wave=.01,side=.03,back=.03,front=.01,**k): s.add(6,c,reach,th,wave,**k); s.p[-1][14:17]=[side,back,front]                  # a hat's brim: reach front, side, back; side droops, back lifts, front droops (below 0: turned up)
    def chain(s,pts,rr,**k):
        Prims.G+=1; rr=np.broadcast_to(rr,(len(pts),))
        for i in range(len(pts)-1): s.cone(pts[i],pts[i+1],rr[i],rr[i+1],gid=Prims.G,**k)
    def arr(s): return np.array(s.p,F)
class Field:
    def __init__(s,prims,lo,hi,marg=.03,cs=.03):
        s.P=prims if isinstance(prims,np.ndarray) else prims.arr(); s.lo=np.array(lo,F); s.hi=np.array(hi,F)
        n=np.ceil((s.hi-s.lo)/cs).astype(np.int32)+1
        s.c=ctypes.c_void_p(L.cells_new(P_(s.P),len(s.P),P_(s.lo),I_(n),cf(cs),cf(marg)))
    def pts(s,p,mat=False,dir=False):
        p=np.ascontiguousarray(p,F); n=len(p); d=np.empty(n,F); m=np.empty((n,5),F) if mat else None; v=np.empty((n,3),F) if dir else None
        L.eval_pts(s.c,P_(p),N_(n),P_(d),P_(m) if mat else None,P_(v) if dir else None)
        r=[d]+([m] if mat else [])+([v] if dir else []); return r[0] if len(r)==1 else r
    def grad(s,p,e=.002):
        g=np.stack([s.pts(p+np.eye(3)[i]*e)-s.pts(p-np.eye(3)[i]*e) for i in range(3)],1); return g/(np.linalg.norm(g,axis=1,keepdims=True)+1e-9)
    def grid(s,h):
        n=np.ceil((s.hi-s.lo)/h).astype(np.int32); d=np.empty(n,F); L.eval_grid(s.c,P_(s.lo),I_(n),cf(h),P_(d)); return d
    def mesh(s,h,floor=None):
        d=s.grid(h)
        if floor is not None:
            z=s.lo[2]+np.arange(d.shape[2])*h; d=np.maximum(d,(floor-z)[None,None,:].astype(F))
        v,f,_,_=marching_cubes(d,0.0); return (v*h+s.lo).astype(F),f.astype(np.int32)
    def dirvol(s,h):
        n=np.ceil((s.hi-s.lo)/h).astype(np.int32)+1; g=np.stack(np.meshgrid(*[s.lo[i]+np.arange(n[i])*h for i in range(3)],indexing='ij'),-1).reshape(-1,3).astype(F)
        _,v=s.pts(g,dir=True); return np.ascontiguousarray(v,F),n,s.lo,h
def noise(p,fr,seed=0,oct=3):
    p=np.ascontiguousarray(p,F); o=np.empty(len(p),F); L.noise_pts(P_(p),N_(len(p)),cf(fr),cf(seed),oct,P_(o)); return o
def worley(p,fr,seed=0):
    p=np.ascontiguousarray(p,F); a=np.empty(len(p),F); b=np.empty(len(p),F); L.worley(P_(p),N_(len(p)),cf(fr),cf(seed),P_(a),P_(b)); return a,b
def lic(p,vol,fr,seed,step,ns):
    p=np.ascontiguousarray(p,F); o=np.empty(len(p),F); V,n,lo,h=vol; L.lic(P_(p),N_(len(p)),P_(V),I_(n),P_(lo),cf(h),cf(fr),cf(seed),cf(step),ns,P_(o)); return o
def vnormals(v,f):
    a=v[f[:,1]]-v[f[:,0]]; b=v[f[:,2]]-v[f[:,0]]; n=np.cross(a,b); o=np.zeros_like(v)
    for i in range(3):
        for c in range(3): o[:,c]+=np.bincount(f[:,i],n[:,c],len(v)).astype(F)
    return o/(np.linalg.norm(o,axis=1,keepdims=True)+1e-12)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def bez(pts,n):
    from math import comb
    p=np.array(pts,float); t=np.linspace(0,1,n)[:,None]; k=len(p)-1
    return sum(comb(k,i)*(1-t)**(k-i)*t**i*p[i] for i in range(k+1))
def crv(pts,n):  # catmull-rom through points
    p=np.array(pts,float); p=np.vstack([2*p[0]-p[1],p,2*p[-1]-p[-2]]); m=len(p)-3; o=[]
    for t in np.linspace(0,m-1e-6,n):
        i=int(t);u=t-i;a,b,c,d=p[i:i+4]; o.append(.5*((2*b)+(-a+c)*u+(2*a-5*b+4*c-d)*u*u+(-a+3*b-3*c+d)*u**3))
    return np.array(o)
