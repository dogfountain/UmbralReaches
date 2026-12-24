"""python3 bake.py 1024|4096 [only=a,b] : maps from the sculpt onto low.pkl -> tex/anchoress_gear_{albedo,orm,emit}.jpg, _normal.png, then the glb"""
import sys,time,pickle,cv2,os,ctypes; sys.path[:0]=['/home/claude/foes/anchoress','/home/claude/foes/kit']
from foe import *; import surf; from surf import height,paint,wts,strippaint; from strips import RG
S=int(sys.argv[1]); t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True); KIT='/home/claude/foes/kit'
R=ctypes.CDLL(KIT+'/librast.so'); B=ctypes.CDLL(KIT+'/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p; out,FOOT=pickle.load(open('low.pkl','rb'))
v=np.concatenate([o['v'] for o in out]).astype(F); n=np.nan_to_num(np.concatenate([o['n'] for o in out])).astype(F); n[np.linalg.norm(n,axis=1)<.5]=(0,0,1); uv=np.concatenate([o['uv'] for o in out]).astype(F); off=np.cumsum([0]+[len(o['v']) for o in out]); f=np.concatenate([o['f']+k for o,k in zip(out,off)]).astype(np.int32); part=np.repeat(np.arange(len(out)),[len(o['f']) for o in out])
e1,e2=v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]; d1,d2=uv[f[:,1]]-uv[f[:,0]],uv[f[:,2]]-uv[f[:,0]]; det=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]; det=np.where(np.abs(det)<1e-14,1e-14,det); tu=(e1*d2[:,1:2]-e2*d1[:,1:2])/det[:,None]; tv=(e2*d1[:,0:1]-e1*d2[:,0:1])/det[:,None]; ar=np.linalg.norm(np.cross(e1,e2),axis=1,keepdims=True)
tu=tu/(np.linalg.norm(tu,axis=1,keepdims=True)+1e-12)*ar; tv=tv/(np.linalg.norm(tv,axis=1,keepdims=True)+1e-12)*ar; T=np.zeros_like(v); Bt=np.zeros_like(v)
for k in range(3):
    for c in range(3): T[:,c]+=np.bincount(f[:,k],tu[:,c],len(v)); Bt[:,c]+=np.bincount(f[:,k],tv[:,c],len(v))
T-=n*(T*n).sum(1,keepdims=True); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-12; sg=np.where((np.cross(n,T)*-Bt).sum(1)<0,-1.,1.).astype(F)
tri=np.ascontiguousarray(v[f].reshape(-1,9),F); own=np.zeros(len(tri),np.int32); b_=ctypes.c_void_p(B.bvh_new(P_(tri),I_(own),ctypes.c_long(len(tri)))); K=40; rg=np.random.default_rng(1); ao=np.zeros(len(v),F)
for i in range(K):
    d=rg.normal(size=(len(v),3)); d/=np.linalg.norm(d,axis=1,keepdims=True); d=d+n; d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-6; d=np.ascontiguousarray(d,F); oo=np.ascontiguousarray(v+n*.004,F); m=len(v); tm=np.full(m,.24,F); sk_=np.full(m,-1,np.int32); t=np.empty(m,F); ti=np.empty(m,np.int32); fc=np.empty(m,F); B.bvh_hit(b_,P_(oo),P_(d),P_(tm),I_(sk_),ctypes.c_long(m),P_(t),I_(ti),P_(fc),None); ao+=np.where(ti<0,1.,np.clip(t/.24,0,1)**.6)/K
log('ao',ao.mean()); idm=np.full(S*S,-1,np.int32); bc=np.zeros((S*S,2),F); R.rast(P_(np.ascontiguousarray(uv)),I_(np.ascontiguousarray(f)),len(f),S,I_(idm),P_(bc)); px=np.where(idm>=0)[0]; log('texels',len(px)/S/S); os.makedirs('tex',exist_ok=True)
mm=lambda k:np.memmap(f'/tmp/an_{k}.mm',np.float16,'w+',shape=(S*S,3)); alb,orm,emi,nrm=[mm(k) for k in 'aoen']; nrm[:]=(.5,.5,1.); CH=300000
for pi,o in enumerate(out[:-1]):
    P,lo,hi=PARTS[o['name']][0](),*PARTS[o['name']][1:3]; pc=type('P',(),{})(); pc.name=o['name']; pc.f=Field(P,lo,hi,cs=.02); pc.vol=pc.f.dirvol(.008); fine={'crag':.0016,'robe':.0015,'habit':.0013,'veil':.0013,'anchor':.0011}.get(o['name'],.0008); sel=px[part[idm[px]]==pi]
    for s in range(0,len(sel),CH):
        q=sel[s:s+CH]; tr=f[idm[q]]; b=np.c_[bc[q],1-bc[q].sum(1)].astype(F); I=lambda X:(X[tr]*b[...,None]).sum(1); P0,N0,T0=I(v),I(n),I(T); N0/=np.linalg.norm(N0,axis=1,keepdims=True)+1e-9; T1=T0-N0*(T0*N0).sum(1,keepdims=True); T1/=np.linalg.norm(T1,axis=1,keepdims=True)+1e-9; B1=np.cross(N0,T1)*np.sign((sg[tr]*b).sum(1))[:,None]; a0=(ao[tr]*b).sum(1)
        p=P0+N0*.0065; tt=np.zeros(len(p),F)
        for _ in range(18): dd=pc.f.pts(p); stp=np.where(dd>1e-4,np.clip(dd*.85,0,.004),0); stp=np.where(tt+stp>.019,0,stp); p=(p-N0*stp[:,None]).astype(F); tt+=stp
        miss=np.abs(pc.f.pts(p))>.0018; p2=P0.astype(F).copy()
        for _ in range(4): p2=(p2-pc.f.grad(p2,.001)*np.clip(pc.f.pts(p2),-.01,.01)[:,None]).astype(F)
        p=np.where(miss[:,None],p2,p).astype(F); g=pc.f.grad(p,.0007); g=np.where((((g*N0).sum(1)<.05)|(np.linalg.norm(g,axis=1)<.5))[:,None],N0,g); _,m=pc.f.pts(p,mat=True); w=wts(m); h,mp=height(pc,p,w); ta=np.cross(g,(.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True)+1e-9; tb=np.cross(g,ta); ep=fine*.45
        ha,_=height(pc,(p+ta*ep).astype(F),w); hb,_=height(pc,(p+tb*ep).astype(F),w); sl=np.clip(np.c_[(ha-h)/ep,(hb-h)/ep],-1.5,1.5)*.9; NN=g-ta*sl[:,:1]-tb*sl[:,1:]; NN/=np.linalg.norm(NN,axis=1,keepdims=True); oc=np.zeros(len(p),F)
        for ds,wt in ((.0018,.24),(.006,.34),(.016,.42)): oc+=wt*np.clip(pc.f.pts((p+g*ds).astype(F))/ds,0,1)
        oc=np.clip(oc*np.clip(1+(h-.0015)*70,.40,1.05),0,1); A_,r_,M_,E_=paint(pc,p,mp,w,NN,oc*.6+a0*.4); alb[q]=A_; orm[q]=np.c_[.10+.90*np.clip(a0*1.1,0,1)*oc,r_,M_]; emi[q]=E_; tn=np.c_[(NN*T1).sum(1),(NN*B1).sum(1),(NN*N0).sum(1)]; tn[:,2]=np.maximum(tn[:,2],.12); nrm[q]=tn/np.linalg.norm(tn,axis=1,keepdims=True)*.5+.5
    log(o['name'],len(sel))
y0=int((1-FOOT)*S); H=S-y0; A_,R_,M_,Hm=strippaint(S,H,RG); gx=cv2.Sobel(Hm,cv2.CV_32F,1,0,ksize=3)*.9*S/4096; gy=cv2.Sobel(Hm,cv2.CV_32F,0,1,ksize=3)*.9*S/4096; Ns=np.stack([-gx,gy,np.ones_like(gx)],-1); Ns/=np.linalg.norm(Ns,axis=-1,keepdims=True); alb.reshape(S,S,3)[y0:]=A_; orm.reshape(S,S,3)[y0:]=np.stack([np.full((H,S),.85,F),R_,M_],-1); nrm.reshape(S,S,3)[y0:]=Ns*.5+.5; emi.reshape(S,S,3)[y0:]=0
have=(idm>=0).reshape(S,S); have[y0:]=True; _,lab=cv2.distanceTransformWithLabels((~have).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL); pos=np.zeros(lab.max()+1,np.int64); hv=np.where(have.ravel())[0]; pos[lab.ravel()[hv]]=hv; src=pos[lab.ravel()]; del lab
srgb=lambda x:np.where(x<=.0031308,12.92*x,1.055*np.clip(x,0,None)**(1/2.4)-.055); rd=np.random.default_rng(0)
for nm,im,ext in (('albedo',alb,'jpg'),('orm',orm,'jpg'),('emit',emi,'jpg'),('normal',nrm,'png')):
    q=np.empty((S*S,3),np.uint8)
    for r in range(0,S*S,S*256): x=np.nan_to_num(np.asarray(im[src[r:r+S*256]]).astype(F),nan=.5); x=srgb(x.clip(0,1)) if nm in('albedo','emit') else x; x=x*255+.5+(rd.uniform(-.5,.5,(len(x),1)) if nm=='emit' else 0)*(x>.004); q[r:r+S*256]=x.clip(0,255).astype(np.uint8)
    cv2.imwrite(f'tex/anchoress_gear_{nm}.{ext}',q.reshape(S,S,3)[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,93,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444] if ext=='jpg' else [cv2.IMWRITE_PNG_COMPRESSION,6])
pickle.dump(dict(v=v,n=n,uv=uv,f=f,t=np.c_[T,sg],w=np.concatenate([o['w'] for o in out]),part=part,names=[o['name'] for o in out]),open('final.pkl','wb')); log('maps'); [os.remove(f'/tmp/an_{k}.mm') for k in 'aoen']
