"""quick look, posed: python3 pv.py out.jpg shots [coarse] [only=a,b]   shot = clip:0..1:view, view f s b p t or az/el/size[@x,y,z]"""
import sys,time; sys.path[:0]=['/home/claude/foes/anchoress','/home/claude/foes/kit']; t0=time.time()
from foe import *; from wts import *; import cv2,ctypes,os
B=ctypes.CDLL('/home/claude/foes/kit/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p
out=sys.argv[1]; shots=sys.argv[2].split(','); q=float(sys.argv[3]) if len(sys.argv)>3 else 1.8; only=sys.argv[4].split(',') if len(sys.argv)>4 else list(PARTS)
M={}
for k,(fn,lo,hi,h,tr) in PARTS.items():
    if k not in only: continue
    p=fn(); f_=Field(p,lo,hi,cs=.02); v,f=f_.mesh(h*q,0.); m=f_.pts(v,mat=True)[1]; m/=m.sum(1,keepdims=True)+1e-6; M[k]=(v,f,m@np.array(CLAY[k],F),weigh(k,p,v,f)); print(k,len(p.p),'prims',len(f),'faces',v.min(0).round(2),v.max(0).round(2),round(time.time()-t0,1),flush=True)
if len(sys.argv)<=4:
    from strips import strips
    s=strips({k:(M[k][0],M[k][3]) for k in M}); M['strips']=(s['v'].astype(F),s['f'],s['c'].astype(F),s['w']); print('strips',len(s['f']))
V_=np.concatenate([m[0] for m in M.values()]); W_=np.concatenate([m[3] for m in M.values()]); C_=np.concatenate([m[2] for m in M.values()]); o=np.cumsum([0]+[len(m[0]) for m in M.values()]); F_=np.concatenate([m[1]+k for m,k in zip(M.values(),o)]); VIEW=dict(f=(-32+64,14),s=(90,8),b=(180+28,12),p=(29,5),t=(27,48))
def render(sh,W=560,H=700):
    c,u,vw=sh.split(':'); S=skinmats(c if c!='rest' else None,(LEN[c]*float(u) if c!='rest' else 0)); T=np.stack([S[n] for n in names]).astype(F); h4=np.c_[V_,np.ones(len(V_))].astype(F); P=np.zeros_like(V_)
    for i in np.where(W_.max(0)>0)[0]: j=W_[:,i]>0; P[j]+=W_[j,i:i+1]*(h4[j]@T[i,:3].T)
    tri=np.ascontiguousarray(P[F_].reshape(-1,9),F); tri=np.r_[tri,np.array([[-9,-9,0,9,-9,0,9,9,0],[-9,-9,0,9,9,0,-9,9,0]],F)]; own=np.zeros(len(tri),np.int32); b=ctypes.c_void_p(B.bvh_new(P_(tri),I_(own),ctypes.c_long(len(tri))))
    def hit(o,d,tm):
        n=len(o); o=np.ascontiguousarray(o,F); d=np.ascontiguousarray(d,F); tm=np.full(n,tm,F); k=np.full(n,-1,np.int32); t=np.empty(n,F); ti=np.empty(n,np.int32); fc=np.empty(n,F); nr=np.empty((n,3),F); B.bvh_hit(b,P_(o),P_(d),P_(tm),I_(k),ctypes.c_long(n),P_(t),I_(ti),P_(fc),P_(nr)); return t,ti,fc,nr
    z=P[:,2]; ctr=V(0,0,1.0); size=2.45
    if vw in VIEW: az,el=VIEW[vw]; 
    else:
        g=vw.split('@'); az,el,size=[float(x) for x in g[0].split('/')]; ctr=A([float(x) for x in g[1].split('/')]) if len(g)>1 else ctr
    if vw=='p' or (vw not in VIEW and '@' not in vw and size<1.2): ctr=(S['Head']@np.r_[J['Head']+V(0,-.02,.04),1])[:3]; size=.75 if vw=='p' else size
    az,el=np.radians(az),np.radians(el); d=V(np.sin(az)*np.cos(el),-np.cos(az)*np.cos(el),np.sin(el)); r=np.cross(-d,(0,0,1)); r/=np.linalg.norm(r); u_=np.cross(r,-d); X,Y=np.meshgrid((np.arange(W)-W/2)/H*size,-(np.arange(H)-H/2)/H*size); o=(ctr+d*6+X[...,None]*r+Y[...,None]*u_).reshape(-1,3); dd=np.broadcast_to(-d,o.shape); t,ti,fc,n=hit(o,dd,50.); hh=ti>=0; im=np.zeros((W*H,3),F); im[:]=(.012,.018,.035)
    p=(o+dd*t[:,None])[hh].astype(F); tt=ti[hh]; n=n[hh]; body=tt<len(F_); col=np.zeros((len(p),3),F); col[:]=(.10,.10,.11); col[body]=C_[F_[tt[body]]].mean(1); nv=n.copy(); nv*=np.sign(-(nv@d)*-1)[:,None]; L=np.zeros((len(p),3),F)
    lamp=V(.62*1.5,-1.9,1.5)
    for ld,lc,pt in ((nrm_(V(-.55,.35,.95)),(.30,.45,.72),None),(None,(1.7,1.05,.58),lamp),(d,(.10,.12,.18),None)):
        if pt is None: l=np.broadcast_to(ld.astype(F),p.shape); f=1.
        else: l=pt-p; q_=np.linalg.norm(l,axis=1,keepdims=True); l=(l/q_).astype(F); f=1/(.4+q_[:,0]**2*.55)
        sh=hit(p+nv*.004,l,3.)[1]<0; L+=(np.clip((nv*l).sum(1),0,1)*sh*f)[:,None]*A(lc)
    ao=np.zeros(len(p),F); rg=np.random.default_rng(0)
    for i in range(6): v_=rg.normal(size=(len(p),3)).astype(F); v_/=np.linalg.norm(v_,axis=1,keepdims=True); v_=v_+nv; v_/=np.linalg.norm(v_,axis=1,keepdims=True)+1e-6; ao+=(hit(p+nv*.004,v_,.30)[1]<0)/6
    glow=np.clip((col[:,0]-.75)*4,0,1)[:,None]; c=col*(L*1.25+A((.10,.13,.20))*ao[:,None])*(1-glow)+glow*A((1.6,.75,.2)); bad=(fc[hh]<0)&body; c[bad]=(1,0,.9); im[hh]=c; B.bvh_free(b); im=1-np.exp(-im*2.1); im=np.clip(im,0,1)**(1/2.2); return (im.reshape(H,W,3)[:,:,::-1]*255).astype(np.uint8)
ims=[render(s) for s in shots]; ims+=[np.zeros_like(ims[0])]*((-len(ims))%4 if len(ims)>4 else 0); cv2.imwrite(out,np.vstack([np.hstack(ims[i:i+4]) for i in range(0,len(ims),4)]) if len(ims)>4 else np.hstack(ims),[1,88]); print('wrote',out,round(time.time()-t0,1),'s')
