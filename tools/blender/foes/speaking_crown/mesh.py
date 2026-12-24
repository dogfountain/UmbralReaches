"""foe.py -> meshes: one-off sculpts, the library and its copies, the cloth's two shells; weights for all"""
from rig import *; import foe; from foe import *; import fast_simplification as fs
ix={n:i for i,n in enumerate(names)}; NB=len(names)
def wvec(w): v=np.zeros(NB,F); [v.__setitem__(ix[k],q) for k,q in w.items()]; return v/v.sum()
class CField(Field):                                                       # a sculpt with a piece broken off it
    def __init__(s,*a,cut=None,**k): super().__init__(*a,**k); s.cut=cut
    def pts(s,p,mat=False,dir=False):
        r=super().pts(p,mat,dir)
        if s.cut is None: return r
        l=[r] if not isinstance(r,list) else list(r); l[0]=np.maximum(l[0],s.cut(np.asarray(p,F)).astype(F)); return l[0] if len(l)==1 else l
    def grid(s,h):
        d=super().grid(h)
        if s.cut is None: return d
        i=np.argwhere(d<h*2.5); d[tuple(i.T)]=np.maximum(d[tuple(i.T)],s.cut((s.lo+i*h).astype(F)).astype(F)); return d
def mkfield(k,spec,P): return CField(P,spec[1],spec[2],cs=.02,cut=foe.CUT.get(k))
def sig(k): import inspect; return inspect.getsource(foe.CUT[k]) if k in foe.CUT else ''
def clean(v,f,m=60):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
    n,l=cc(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2),directed=False); c=np.bincount(l); k=(c[l]>m)[f].all(1); f=f[k]; u,i=np.unique(f,return_inverse=True); return v[u],i.reshape(-1,3).astype(np.int32)
def labelweights(P,v,soft=.0035):
    lab_=sorted(set(P.lab)); D=np.full((len(v),len(lab_)),9.,F); R=P.arr()
    for r,l in zip(R,P.lab):
        if r[1]!=0: continue
        k=lab_.index(l); a,b=r[4:7],r[7:10]
        if r[0]==0: ba=b-a; h=np.clip(((v-a)@ba)/(ba@ba+1e-12),0,1); q=np.linalg.norm(v-a-h[:,None]*ba,axis=1)-(r[10]+(r[11]-r[10])*h)
        elif r[0]==1: q=(np.linalg.norm((v-a)/b,axis=1)-1)*b.min()
        elif r[0]==3:
            cy,sy,c_,s_,cr,sr=np.cos(r[12]),np.sin(r[12]),np.cos(r[13]),np.sin(r[13]),np.cos(r[11]),np.sin(r[11]); x=v-a; x1=cy*x[:,0]+sy*x[:,1]; y1=-sy*x[:,0]+cy*x[:,1]; y2=c_*y1+s_*x[:,2]; z2=-s_*y1+c_*x[:,2]; g_=np.abs(np.stack([cr*x1-sr*z2,y2,sr*x1+cr*z2],1))-b; q=np.linalg.norm(np.maximum(g_,0),axis=1)+np.minimum(g_.max(1),0)
        else: x=v-a; hh=x@b; q=np.sqrt((np.sqrt(np.maximum((x*x).sum(1)-hh*hh,0))-r[10])**2+hh*hh)-r[11]
        D[:,k]=np.minimum(D[:,k],q)
    e=np.exp(-(D-D.min(1,keepdims=True))/soft); e/=e.sum(1,keepdims=True); w=np.zeros((len(v),NB),F)
    for k,l in enumerate(lab_): w+=e[:,k:k+1]*(wvec(WT[l]) if l in WT else wvec({l:1.}))
    return w
def wsmooth(w,f,n):
    if not n: return w
    from scipy.sparse import coo_matrix,diags
    N_=len(w); i=np.r_[f[:,0],f[:,1],f[:,2],f[:,1],f[:,2],f[:,0]]; j=np.r_[f[:,1],f[:,2],f[:,0],f[:,0],f[:,1],f[:,2]]; M=coo_matrix((np.ones(len(i)),(i,j)),shape=(N_,N_)).tocsr(); M=diags(1/np.maximum(np.asarray(M.sum(1)).ravel(),1))@M
    for _ in range(n): w=.5*w+.5*(M@w)
    return w.astype(F)
def shells(s):
    """outer and inner shell, stitched round the edges; same map"""
    P=s['P']; R,C,_=P.shape; n=np.cross(np.gradient(P,axis=1).reshape(-1,3),np.gradient(P,axis=0).reshape(-1,3)).reshape(R,C,3); n/=np.linalg.norm(n,axis=-1,keepdims=True)+1e-9
    if s['seam']: n[:,0]=n[:,-1]=nrm_(n[:,0]+n[:,-1])
    c=P.reshape(-1,3).mean(0) if s['name']!='stole' else P.reshape(-1,3).mean(0)+A((0,.3,0)); cs=P.mean(1,keepdims=True) if s['name']!='stole' else c; sg=1. if (n*(P-cs)).sum()>0 else -1.; n*=sg*(-1 if s.get('flip') else 1)
    q=np.arange(R*C).reshape(R,C); a,b,cc,d=q[:-1,:-1],q[:-1,1:],q[1:,1:],q[1:,:-1]; f=np.concatenate([np.stack([a,b,cc],-1).reshape(-1,3),np.stack([a,cc,d],-1).reshape(-1,3)]); 
    v0=P.reshape(-1,3); fn=np.cross(v0[f[:,1]]-v0[f[:,0]],v0[f[:,2]]-v0[f[:,0]]); f=f if (fn*n.reshape(-1,3)[f[:,0]]).sum()>0 else f[:,::-1]
    U=np.linspace(0,1,C)[None].repeat(R,0); V=np.linspace(0,1,R)[:,None].repeat(C,1); u0,u1,t0_,t1_=(*s['uv'],0.,1.)[:4]; uv=np.stack([u0+U*(u1-u0),1-FOOT+.006+(t0_+V*(t1_-t0_))*(FOOT-.012)],-1).reshape(-1,2)
    W=np.zeros((R,C,NB),F)
    for k,x in s['W'].items(): W[...,ix[k]]=x
    W=W.reshape(-1,NB); W/=W.sum(1,keepdims=True)+1e-9; vi=(P-n*s['th']).reshape(-1,3); nn=n.reshape(-1,3); m=R*C
    ed=[]                                                              # the edge, closed with a strip: bottom always, sides if open
    def strip(l,rev): l=np.asarray(l); a,b=l[:-1],l[1:]; g=np.concatenate([np.stack([a,b,b+m],-1),np.stack([a,b+m,a+m],-1)]); w=np.cross(np.r_[v0,vi][g[:,1]]-np.r_[v0,vi][g[:,0]],np.r_[v0,vi][g[:,2]]-np.r_[v0,vi][g[:,0]]); o=v0[l].mean(0)-v0[rev].mean(0); ed.append(g if (w@o).sum()>0 else g[:,::-1])
    strip(q[-1],q[-3]); 
    if not s['seam']: strip(q[:,0],q[:,2]); strip(q[:,-1],q[:,-3])
    if not s['seam'] or s['inner']==0: strip(q[0],q[2])
    k=s['inner']; fi=f[:,::-1]+m; rows=np.minimum.reduce(np.asarray(f)//C,1); fi=fi[rows>=k] if k>=0 else fi[:0]; ed=ed if k>=0 else []
    f_=np.concatenate([f,fi]+ed); vs=np.r_[v0,vi]; used,iv=np.unique(f_,return_inverse=True); return dict(name=s['name'],v=vs[used].astype(F),n=np.r_[nn,-nn][used].astype(F),f=iv.reshape(-1,3).astype(np.int32),uv=np.r_[uv,uv][used].astype(F),w=np.r_[W,W][used].astype(F),outer=len(f),grid=(P,n))
def tubes_():
    """hair: three-sided tubes, one lane of the map"""
    V=[];N_=[];U=[];Fa=[];W=[];c=0; u0,u1=.914,.950
    for (P,r,w0,w1,ln) in foe.HAIR:
        n=len(P); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-9; a=np.cross(T,(0,1.,.2)); a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-9; b=np.cross(T,a); q=np.arange(4)/3*2*np.pi; d=a[:,None]*np.cos(q)[None,:,None]+b[:,None]*np.sin(q)[None,:,None]; t=np.linspace(0,1,n)
        V.append((P[:,None]+d*r[:,None,None]).reshape(-1,3)); N_.append(d.reshape(-1,3)); U.append(np.stack([np.broadcast_to(u0+(u1-u0-.006)*min(ln,1)+q/(2*np.pi)*.005,(n,4)),np.broadcast_to((1-FOOT+.008+t*(FOOT-.016))[:,None],(n,4))],-1).reshape(-1,2)); w=(1-ss(.35,.95,t))[:,None]*wvec({w0:1.})+ss(.35,.95,t)[:,None]*wvec({w1:1.}); W.append(np.repeat(w,4,0))
        g=np.arange(n*4).reshape(n,4)+c; A0,B0_,C0,D0=g[:-1,:-1],g[:-1,1:],g[1:,1:],g[1:,:-1]; f=np.concatenate([np.stack([A0,B0_,C0],-1).reshape(-1,3),np.stack([A0,C0,D0],-1).reshape(-1,3)]); vv=np.concatenate(V); s_=(np.cross(vv[f[:,1]]-vv[f[:,0]],vv[f[:,2]]-vv[f[:,0]])*np.concatenate(N_)[f[:,0]]).sum(); Fa.append(f if s_>0 else f[:,::-1]); c+=n*4
    return dict(name='hair',v=np.concatenate(V).astype(F),n=np.concatenate(N_).astype(F),uv=np.concatenate(U).astype(F),f=np.concatenate(Fa).astype(np.int32),w=np.concatenate(W).astype(F))
def nrm_(x): return x/(np.linalg.norm(x,axis=-1,keepdims=True)+1e-9)
def sculpt(spec,q=1.):
    P=spec[0](); fl=Field(P,spec[1],spec[2],cs=.02); v,f=fl.mesh(spec[3]*q); return P,fl,v,f
