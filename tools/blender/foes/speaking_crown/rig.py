"""The shipped skeleton posed by its own clips, so the clay can be looked at in the pose the player sees (rest pose misleads: the arms stand forward)."""
from humanoid import *
def acc(i):
    a=js['accessors'][i]; b=js['bufferViews'][a['bufferView']]; dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]; c={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
    st=b.get('byteStride') or 0; o=b.get('byteOffset',0)+a.get('byteOffset',0); n=np.dtype(dt).itemsize*c
    if st and st!=n: return np.stack([np.frombuffer(bn,dt,c,o+k*st) for k in range(a['count'])])
    return np.frombuffer(bn,dt,a['count']*c,o).reshape(a['count'],c)
N=js['nodes']; PAR={c:i for i,n in enumerate(N) for c in n.get('children',[])}; CLIPS={a['name']:a for a in js.get('animations',[])}
def trs(t,r,s):
    x,y,z,w=np.asarray(r,float)/np.linalg.norm(r); R=A([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]); M=np.eye(4); M[:3,:3]=R*np.asarray(s,float); M[:3,3]=t; return M
C=np.eye(4); C[:3,:3]=[[1,0,0],[0,0,1],[0,-1,0]]          # ours -> glTF
def pose(clip=None,frac=0.):
    """skin matrices (joints,4,4) in our axes"""
    L={i:[n.get('translation',(0,0,0)),n.get('rotation',(0,0,0,1)),n.get('scale',(1,1,1))] for i,n in enumerate(N)}
    if clip:
        a=CLIPS[clip]; T=max(js['accessors'][s['input']]['max'][0] for s in a['samplers'])*frac
        for c in a['channels']:
            s=a['samplers'][c['sampler']]; t=acc(s['input'])[:,0]; v=acc(s['output']); i=int(np.clip(np.searchsorted(t,T)-1,0,max(len(t)-2,0))); 
            if len(t)==1: q=v[0]
            else:
                u=np.clip((T-t[i])/(t[i+1]-t[i]+1e-9),0,1); b=v[i+1] if not(c['target']['path']=='rotation' and np.dot(v[i],v[i+1])<0) else -v[i+1]; q=v[i]*(1-u)+b*u
            L[c['target']['node']]['translation rotation scale'.split().index(c['target']['path'])]=q
    G={}
    def g(i):
        if i not in G: m=trs(*L[i]); G[i]=g(PAR[i])@m if i in PAR else m
        return G[i]
    Ci=np.linalg.inv(C); return np.stack([Ci@g(j)@_M[k].astype(float)@C for k,j in enumerate(sk['joints'])])
from humanoid import _M
def skin(v,w,S):
    h=np.c_[v,np.ones(len(v))]; o=np.zeros((len(v),3))
    for k in np.where(w.sum(0)>1e-6)[0]: o+=w[:,k:k+1]*(h@S[k].T)[:,:3]
    return o.astype(np.float32)
