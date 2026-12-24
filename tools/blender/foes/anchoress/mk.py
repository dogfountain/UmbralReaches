"""low mesh, weights, uv -> low.pkl"""
import sys,time,pickle; sys.path[:0]=['/home/claude/foes/anchoress','/home/claude/foes/kit']
from foe import *; from wts import *; from surf import height,wts; import fast_simplification as fs,xatlas,ctypes; t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True); q=float(sys.argv[1]) if len(sys.argv)>1 else 1.
B=ctypes.CDLL('/home/claude/foes/kit/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p
def clean(v,f):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
    n,l=cc(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2),directed=False); c=np.bincount(l); k=(c[l]>60)[f].all(1); f=f[k]; u,i=np.unique(f,return_inverse=True); return v[u],i.reshape(-1,3).astype(np.int32)
def simp(v,f,t):
    for a in (3,5,7,9):
        v,f=fs.simplify(np.asarray(v,F),np.asarray(f,np.int32),target_count=int(t),agg=a)
        if len(f)<=t*1.01: break
    return clean(np.asarray(v,F),np.asarray(f,np.int32))
low={}; W={}
for k,(fn,lo,hi,h,tr) in PARTS.items():
    P=fn(); pc=type('P',(),{})(); pc.name=k; pc.f=Field(P,lo,hi,cs=.02); pc.vol=pc.f.dirvol(.010); v,f=clean(*pc.f.mesh(h*q,0.)); m=pc.f.pts(v,mat=True)[1]; hh,_=height(pc,v,wts(m)); g=pc.f.grad(v)
    lap=np.zeros(len(v),F); v=(v+g*np.clip(hh,-.012,.012)[:,None]).astype(F); v[:,2]=np.maximum(v[:,2],.0005) if k in('robe','feet') else v[:,2]
    v2,f2=simp(v,f,tr); low[k]=(v2,f2); W[k]=weigh(k,P,v2,f2); log(k,len(f),'->',len(f2))
from strips import strips
S_=strips({k:(low[k][0],W[k]) for k in low}); log('strips')
# faces nothing can ever see, in any of the poses that matter, are not shipped
V_=np.concatenate([low[k][0] for k in low]+[S_['v'].astype(F)]); WW=np.concatenate([W[k] for k in low]+[S_['w']]); o=np.cumsum([0]+[len(low[k][0]) for k in low]); FF=np.concatenate([low[k][1]+a for k,a in zip(low,o)]); seen=np.zeros(len(FF),bool)
rng=np.random.default_rng(3); D=rng.normal(size=(56,3)); D/=np.linalg.norm(D,axis=1,keepdims=True); D=D.astype(F)
for c,u in ((None,0),('idle',.3),('walk',.0),('walk',.5),('strike',.3),('windup_hold',.5),('toll',.5),('howl',.5),('chain_ring',.5),('undertow',.6),('stagger',.4),('death',1.),('rockfall',.5)):
    S=skinmats(c,LEN[c]*u if c else 0); P=np.zeros_like(V_); h4=np.c_[V_,np.ones(len(V_))].astype(F)
    for i in np.where(WW.max(0)>0)[0]: j=WW[:,i]>0; P[j]+=WW[j,i:i+1]*(h4[j]@S[names[i]][:3].T.astype(F))
    tri=np.ascontiguousarray(P[FF].reshape(-1,9),F); own=np.zeros(len(tri),np.int32); b=ctypes.c_void_p(B.bvh_new(P_(tri),I_(own),ctypes.c_long(len(tri)))); T=tri.reshape(-1,3,3); n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12; ctr=T.mean(1)
    for bary in ((1/3,1/3,1/3),(.8,.1,.1),(.1,.8,.1),(.1,.1,.8)):
        ii=np.where(~seen)[0]; pp=(T[ii]*A(bary,F)[None,:,None]).sum(1)+n[ii]*.0012
        for d in D:
            k=(n[ii]@d)>.05; k&=~seen[ii]; jj=ii[k]
            if not len(jj): continue
            oo=np.ascontiguousarray(pp[k],F); dd=np.ascontiguousarray(np.broadcast_to(d,oo.shape),F); nr=len(jj); tm=np.full(nr,6.,F); sk_=np.full(nr,-1,np.int32); t=np.empty(nr,F); ti=np.empty(nr,np.int32); fc=np.empty(nr,F); B.bvh_hit(b,P_(oo),P_(dd),P_(tm),I_(sk_),ctypes.c_long(nr),P_(t),I_(ti),P_(fc),None); seen[jj[ti<0]]=True
    B.bvh_free(b)
log('hidden',(~seen).sum(),'of',len(seen))
i0=0
for k in low:
    f=low[k][1]; s=seen[i0:i0+len(f)]; i0+=len(f)
    from scipy.sparse import coo_matrix                                     # keep a rim one face wide round what shows
    vs=np.zeros(len(low[k][0]),bool); vs[f[s].ravel()]=True; s=s|vs[f].sum(1).__ge__(2); nn=vnormals(*low[k]); f=f[s]; u,i=np.unique(f,return_inverse=True); low[k]=(low[k][0][u],i.reshape(-1,3).astype(np.int32),nn[u]); W[k]=W[k][u]
over=sum(len(low[k][1]) for k in low)+len(S_['f'])-79400; log('after culling, over budget by',over)
if over>0: a_,b_,_=low['crag']; w_=W['crag'][:1]; a_,b_=simp(a_,b_,len(b_)-over); low['crag']=(a_,b_,vnormals(a_,b_)); W['crag']=np.repeat(w_,len(a_),0)       # the crag is rigid: it gives what is too much
at=xatlas.Atlas(); FOOT=.10
for k in low: at.add_mesh(low[k][0]*DENS[k],low[k][1].astype(np.uint32),low[k][2])
co=xatlas.ChartOptions(); co.max_iterations=2; co.normal_deviation_weight=1.; co.max_cost=5.; po=xatlas.PackOptions(); po.padding=4; po.resolution=2048; po.bilinear=True; at.generate(co,po); log('charts',at.chart_count,at.width,at.height,round(at.utilization,2))
out=[]
for i,k in enumerate(low):
    vm,ff,uv=at[i]; out.append(dict(name=k,v=low[k][0][vm],n=low[k][2][vm],f=ff.astype(np.int32),uv=uv.astype(float)*[1,1-FOOT],w=W[k][vm]))
out.append(dict(name='strips',v=S_['v'].astype(F),n=S_['n'].astype(F),f=S_['f'],uv=S_['uv']*[1,FOOT-.008]+[0,1-FOOT+.004],w=S_['w']))
for o_ in out: vv,ff_=o_['v'].astype(float),o_['f']; vol=(np.cross(vv[ff_[:,1]]-vv[ff_[:,0]],vv[ff_[:,2]]-vv[ff_[:,0]])*o_['n'][ff_].mean(1)).sum(1); print(o_['name'],len(ff_),'normals agree',round(float((vol>0).mean()),3))
print('tris',sum(len(o['f']) for o in out)); pickle.dump((out,FOOT),open('low.pkl','wb')); log('done')
