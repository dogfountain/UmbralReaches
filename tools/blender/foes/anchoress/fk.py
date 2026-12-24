"""poses of the shipped clips: fk(clip,t) -> dict bone -> 4x4 in (x left,-y fwd,z up) space; skin(v,w,...)"""
import sys; sys.path.insert(0,'/home/claude/foes/kit')
from humanoid import *; from humanoid import _M
SZ={5126:'<f4',5123:'<u2',5121:'u1',5125:'<u4'}; NC=dict(SCALAR=1,VEC3=3,VEC4=4,MAT4=16)
def acc(i):
    a=js['accessors'][i]; b=js['bufferViews'][a['bufferView']]; c=NC[a['type']]; return np.frombuffer(bn,SZ[a['componentType']],a['count']*c,b.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],c)
par={c:i for i,x in enumerate(js['nodes']) for c in x.get('children',[])}; NODES_=js['nodes']; nid={x.get('name'):i for i,x in enumerate(NODES_)}
C=np.array([[1,0,0,0],[0,0,-1,0],[0,1,0,0],[0,0,0,1.]])   # gltf -> z up
def trs(t,q,s):
    x,y,z,w=q/np.linalg.norm(q); R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]); M=np.eye(4); M[:3,:3]=R*s; M[:3,3]=t; return M
ANIM={a['name']:a for a in js['animations']}; LEN={n:max(js['accessors'][s['input']]['max'][0] for s in a['samplers']) for n,a in ANIM.items()}
def pose(clip,t):
    L={i:[np.array(x.get('translation',[0,0,0]),float),np.array(x.get('rotation',[0,0,0,1]),float),np.array(x.get('scale',[1,1,1]),float)] for i,x in enumerate(NODES_)}
    if clip:
        a=ANIM[clip]
        for c in a['channels']:
            s=a['samplers'][c['sampler']]; k=acc(s['input'])[:,0]; v=acc(s['output']); i=np.clip(np.searchsorted(k,t)-1,0,max(len(k)-2,0)); u=np.clip((t-k[i])/(k[min(i+1,len(k)-1)]-k[i]+1e-9),0,1); p,q=v[i].astype(float),v[min(i+1,len(k)-1)].astype(float); pth=c['target']['path']
            if pth=='rotation' and p@q<0: q=-q
            L[c['target']['node']][dict(translation=0,rotation=1,scale=2)[pth]]=p*(1-u)+q*u
    G={}
    def g(i):
        if i not in G: M=trs(*L[i]); G[i]=g(par[i])@M if i in par else M
        return G[i]
    return {n:C@g(nid[n]) for n in names}
IB={n:m.astype(float) for n,m in zip(names,_M)}
def skinmats(clip,t): P=pose(clip,t); return {n:P[n]@IB[n]@np.linalg.inv(C) for n in names}   # maps rest z-up points to posed z-up points
