"""final.pkl -> final.pkl: where a pose shows the skirt from its wrong side, those faces get a lining (turned copies on the same texels). Run once between bake.py and glb.py."""
import sys,pickle,ctypes; sys.path[:0]=['/home/claude/foes/anchoress','/home/claude/foes/kit']
from wts import *
D=pickle.load(open('final.pkl','rb')); assert 'lined' not in D; v,f,w,part=D['v'],D['f'],D['w'],D['part']; R=D['names'].index('robe'); BUD=79900-len(f)
B=ctypes.CDLL('/home/claude/foes/kit/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p
POSES=[(c,u) for c,us in dict(idle=(.3,),walk=(0,.12,.25,.38,.5,.62,.75,.88),strike=(.15,.3,.6),windup=(.5,),windup_hold=(.5,),stagger=(.3,.6),undertow=(.3,.6),rockfall=(.4,.6),howl=(.5,),toll=(.5,),chain_ring=(.3,.5,.75),death=(.3,.45,.6,.8,1.)).items() for u in us]
def shoot(f,part,poses,N=200):
    cnt=np.zeros(len(f)); out={}
    for c,u in poses:
        S=skinmats(c,LEN[c]*u); h=np.c_[v,np.ones(len(v))].astype(F); P=np.zeros_like(v)
        for i in np.where(w.max(0)>0)[0]: j=w[:,i]>0; P[j]+=w[j,i:i+1]*(h[j]@S[names[i]][:3].T.astype(F))
        tri=np.ascontiguousarray(P[f%len(v)].reshape(-1,9),F); own=np.zeros(len(tri),np.int32); b=ctypes.c_void_p(B.bvh_new(P_(tri),I_(own),ctypes.c_long(len(tri)))); bad=tot=0
        for az in range(0,360,45):
            for el in (8,40):
                a_,e_=np.radians(az+10),np.radians(el); d=np.array([np.sin(a_)*np.cos(e_),-np.cos(a_)*np.cos(e_),np.sin(e_)]); x=np.cross(-d,(0,0,1)); x/=np.linalg.norm(x); y=np.cross(x,-d); g=np.linspace(-1.1,1.1,N); X,Y=np.meshgrid(g,g); o=np.ascontiguousarray(P.mean(0)+d*6+X[...,None]*x+Y[...,None]*y,F).reshape(-1,3); m=len(o); dd=np.ascontiguousarray(np.broadcast_to(-d,o.shape),F); tm=np.full(m,50.,F); k=np.full(m,-1,np.int32); t=np.empty(m,F); ti=np.empty(m,np.int32); fc=np.empty(m,F); nr=np.empty((m,3),F); B.bvh_hit(b,P_(o),P_(dd),P_(tm),I_(k),ctypes.c_long(m),P_(t),I_(ti),P_(fc),P_(nr)); hit=(ti>=0)&((o+dd*t[:,None])[:,2]>0); q=hit&(fc<0)&(part[np.maximum(ti,0)]==R); np.add.at(cnt,ti[q],1); bad+=q.sum(); tot+=hit.sum()
        B.bvh_free(b); out[c,u]=1000*bad/tot
    return cnt,out
cnt,b0=shoot(f,part,POSES); k=np.where(cnt>0)[0]; print('robe faces',(part==R).sum(),'shown from behind',len(k),'budget',BUD)
if len(k)<BUD:                                                               # and one ring round them: the game's cloth springs move a little further
    vs=np.zeros(len(v),bool); vs[f[k].ravel()]=True; ring_=np.where((part==R)&vs[f].any(1)&(cnt==0))[0]; k=np.r_[k,ring_[:BUD-len(k)]]
else: k=k[np.argsort(-cnt[k])[:BUD]]
u_,i_=np.unique(f[k],return_inverse=True); fl=i_.reshape(-1,3)[:,::-1]+len(v); t2=D['t'][u_].copy(); t2[:,3]*=-1; n0=len(v)
nv=np.r_[v,v[u_]-D['n'][u_]*.0006].astype(F); D.update(v=nv,n=np.r_[D['n'],-D['n'][u_]].astype(F),uv=np.r_[D['uv'],D['uv'][u_]],t=np.r_[D['t'],t2],w=np.r_[w,w[u_]],f=np.r_[f,fl].astype(np.int32),part=np.r_[part,np.full(len(fl),R)],lined=True); pickle.dump(D,open('final.pkl','wb')); print('lining',len(fl),'tris',len(D['f']))
# after: a ray that meets a lined face from behind meets the lining, 0.6 mm in: count only the faces that have none
v,w=D['v'],D['w']; has=np.zeros(len(f),bool); has[k]=True; _p=part.copy(); _p[has]=-1; _,b1=shoot(f,_p,POSES)
for q in POSES: print(f'{q[0]:12}{q[1]:.2f} {b0[q]:7.2f} -> {b1[q]:6.2f}')
