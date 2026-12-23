import sys,time,pickle,cv2; sys.path[:0]=['/home/claude/foes/thornwarden']; from detail import *
S=int(sys.argv[1]); t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True)
R=ctypes.CDLL('/home/claude/foes/thornwarden/librast.so'); out,names,FOOT,STRIP,_=pickle.load(open('low.pkl','rb')); PC,_b=pieces(); PC={p.name:p for p in PC}
v=np.concatenate([o['v'] for o in out]); n=np.nan_to_num(np.concatenate([o['n'] for o in out])); n[np.linalg.norm(n,axis=1)<.5]=(0,0,1); uv=np.concatenate([o['uv'] for o in out]).astype(F); off=np.cumsum([0]+[len(o['v']) for o in out]); f=np.concatenate([o['f']+k for o,k in zip(out,off)]); part=np.repeat(np.arange(len(out)),[len(o['f']) for o in out])
# vertex tangents (exported with the mesh, so the bake and the game agree)
e1,e2=v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]; d1,d2=uv[f[:,1]]-uv[f[:,0]],uv[f[:,2]]-uv[f[:,0]]; det=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]; det=np.where(np.abs(det)<1e-14,1e-14,det)
tu=(e1*d2[:,1:2]-e2*d1[:,1:2])/det[:,None]; tv=(e2*d1[:,0:1]-e1*d2[:,0:1])/det[:,None]; ar=np.linalg.norm(np.cross(e1,e2),axis=1,keepdims=True)
tu=tu/(np.linalg.norm(tu,axis=1,keepdims=True)+1e-12)*ar; tv=tv/(np.linalg.norm(tv,axis=1,keepdims=True)+1e-12)*ar; T=np.zeros_like(v); Bt=np.zeros_like(v)
for k in range(3):
    for c in range(3): T[:,c]+=np.bincount(f[:,k],tu[:,c],len(v)); Bt[:,c]+=np.bincount(f[:,k],tv[:,c],len(v))
T-=n*(T*n).sum(1,keepdims=True); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-12
# image rows run down with v (glTF): green is up, the bitangent for +green is -dP/dv
sg=np.where((np.cross(n,T)*-Bt).sum(1)<0,-1.,1.).astype(F)
# ambient occlusion of the whole figure at the game mesh's vertices
import bpy; bpy.ops.wm.read_factory_settings(use_empty=True); me=bpy.data.meshes.new('m'); me.from_pydata(v.tolist(),[],f.tolist()); 
from mathutils.bvhtree import BVHTree; from mathutils import Vector
bvh=BVHTree.FromPolygons(v.tolist(),f.tolist()); rng=np.random.default_rng(1); u,inv=np.unique(np.round(np.c_[v,n*.5],3),axis=0,return_inverse=True); inv=inv.ravel(); K=26; ph=np.arange(K)*2.39996; ct=np.sqrt(1-(np.arange(K)+.5)/K); st=np.sqrt(1-ct**2); ao=np.zeros(len(u),F)
for i in range(len(u)):
    p=u[i,:3]; nn=u[i,3:]*2; nn=nn/(np.linalg.norm(nn)+1e-9); a=np.cross(nn,(1,0,0) if abs(nn[0])<.8 else (0,1,0)); a/=np.linalg.norm(a); b=np.cross(nn,a); q=Vector(p+nn*.006); s=0
    D=(a[None]*(st*np.cos(ph))[:,None]+b[None]*(st*np.sin(ph))[:,None]+nn[None]*ct[:,None])
    for dd in D:
        h=bvh.ray_cast(q,dd,.45)[3]; s+=1. if h is None else min(1,h/.45)**.6
    ao[i]=s/K
ao=np.nan_to_num(ao[inv],nan=.5); log('ao',ao.mean())
idm=np.full(S*S,-1,np.int32); bc=np.zeros((S*S,2),F); f32=np.ascontiguousarray(f,np.int32); uvc=np.ascontiguousarray(uv,F); R.rast(P_(uvc),I_(f32),len(f32),S,I_(idm),P_(bc)); px=np.where(idm>=0)[0]; log('texels',len(px),len(px)/S/S)
import os; mm=lambda k:np.memmap(f'/tmp/tw_{k}.mm',np.float16,'w+',shape=(S*S,3)); alb,orm,emi,nrm=[mm(k) for k in ('a','o','e','n')]; nrm[:]=(.5,.5,1)
mix=lambda a,b,t:a*(1-t)+b*t
col=lambda *c:np.array(c,F)[None]
EYES=[hp(x*.070,.150,.004) for x in (1,-1)]
def paint(pc,p,h,m,w,gn,aov,ph_):
    """albedo (linear), rough, metal, emission for one piece"""
    c=m['fur'][:,None]; fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; n1=noise(p,5,1.1,4)[:,None]; n2=noise(p,23,6.1,3)[:,None]; up=gn[:,2:3]
    bark=mix(col(.012,.009,.008),mix(col(.082,.056,.038),col(.205,.158,.115),ss(.35,.75,n1)),c); bark=bark*(.55+.85*fib)*(.38+.62*m['fur2'][:,None])
    lich=ss(.60,.70,noise(p,17,3.3,4))[:,None]*ss(.4,.8,c)*ss(.42,.62,n1); bark=mix(bark,col(.23,.25,.20)*(.7+.5*fib),lich*.65)          # pale lichen
    root=mix(col(.050,.031,.021),col(.205,.128,.074),ss(.15,1.,fib)*.75+.25*n2)*(.7+.65*n1); root=root*(.40+.60*m['fur2'][:,None])*1.12; root=mix(root,root*col(1.35,.72,.50),ss(.5,.68,noise(p,7,9.9,3))[:,None]*.55)   # rust-bracken red
    bone=mix(col(.42,.335,.225),col(.66,.585,.455),ss(.32,.66,n1)); bone=bone*(.86+.2*fib); bone=mix(bone,col(.13,.075,.040),(m['crack'][:,None]*.85+m['pit'][:,None]*.45).clip(0,1)*.9); bone=mix(bone,col(.17,.115,.066),ss(.52,.72,noise(p,11,2.4,4))[:,None]*.6)
    hoof=mix(col(.010,.009,.009),col(.060,.048,.042),fib*.7*n1*1.5)
    emb=mix(col(.05,.014,.006),col(.30,.07,.02),n2)
    W=[w[:,i:i+1] for i in range(5)]; a=W[0]*bark+W[1]*root+W[2]*bone+W[3]*emb+W[4]*hoof; r=(W[0]*(.92-.10*c)+W[1]*(.84-.12*fib)+W[2]*(.66+.12*n2+.12*m['crack'][:,None])+W[3]*.8+W[4]*(.42+.25*n2))
    cav=ss(.25,.8,aov)[:,None]; a=a*(.38+.62*cav); a=mix(a,a*col(.80,.85,.95),(1-cav)*.5)
    # moss: on what faces the sky, thick in the hollows of the back
    if pc.name in('body','tail','antlers'):
        mm=ss(.50,.66,noise(p,6,7.7,4)+.30*(up[:,0]-.50)+(.05 if pc.name=='body' else -.04))*ss(.05,.55,up[:,0]); 
        if pc.name=='body': mm=mm*ss(.55,.85,p[:,2]); 
        mg=mix(col(.014,.030,.009),col(.075,.125,.028),(noise(p,120,3.,2)[:,None]*.6+n2*.6).clip(0,1)); mg=mix(mg,col(.17,.20,.045),ss(.62,.8,noise(p,60,1.,3))[:,None]*.6); mm=mm[:,None]*(1-W[3])*(1-W[4]); a=mix(a,mg,mm*.93); r=mix(r,.97,mm)
    else: mm=np.zeros_like(r)
    if pc.name in('skull','jaw'):   # grime where the bone meets root and socket; the crown stained by moss water
        s_=((p-H0)@FW/SC); st=ss(.10,-.06,s_)[:,None]; a=mix(a,a*col(.52,.50,.34),st*.7); tt=ss(.030,.010,np.abs((p-H0)@UP/SC+(.088 if pc.name=='skull' else .112)))[:,None]*W[2]; a=mix(a,a*col(.70,.55,.36),tt*.55)
    e=np.zeros((len(p),3),F); EM=col(1.,.255,.035); HOT=col(1.,.50,.12)
    if pc.name=='body':
        g=W[3][:,0]; vein=ss(.45,.95,noise(p*np.array([1,1,.45],F),34,2.,4)*1.45); dh=np.linalg.norm(p-np.array(HEART,F),axis=1); k=.82*g**2.2*(.10+.95*vein)*(.55+.45*ss(.35,-.1,p[:,1])); k*=np.where(dh<.2,.55,1.); e+=mix(EM,HOT,ss(.6,1.1,k)[:,None])*k[:,None]
        # the grain itself smoulders near the breast and the open ribs, in a few furrows only
        dr=np.sqrt(np.clip(np.abs(np.abs(p[:,0])-.25)-.03,0,1)**2+np.clip(np.abs(p[:,1]+.04)-.22,0,1)**2+np.clip(np.abs(p[:,2]-1.0)-.17,0,1)**2); pr=np.maximum(np.exp(-(np.maximum(dh-.12,0)/.085)**2),np.exp(-(dr/.055)**2)*.8)
        ck=ss(.30,.02,m['fur'])*w[:,0]*pr*ss(.42,.60,noise(p,10,4.,3)); e+=EM*ck[:,None]*.85
    if pc.name=='skull':
        de=np.min([np.linalg.norm(p-np.array(q,F),axis=1) for q in EYES],0); a=mix(a,col(.012,.007,.005),(W[3]).clip(0,1)); k=ss(.0300,.0235,de)*(1.05+.25*noise(p,90,1.,2))+.035*np.exp(-((de-.02)/.018)**2); k*=W[3][:,0]; e+=mix(EM,HOT*1.1,ss(.7,1.3,k)[:,None])*k[:,None]
    if pc.name=='heart':
        k=W[3][:,0]*(.22+.85*ss(.45,.85,noise(p,42,2.,3)*1.35)); e+=mix(EM,HOT*1.15,ss(.5,1.05,k)[:,None])*k[:,None]; ew=ss(.95,.3,aov)*w[:,1]*.10; e+=EM*ew[:,None]
    return a,r.ravel(),e
CH=220000
for pi,o in enumerate(out[:-1]):
    pc=PC[o['name']]; sel=px[part[idm[px]]==pi]; 
    for s in range(0,len(sel),CH):
        q=sel[s:s+CH]; tr=f[idm[q]]; b=np.c_[bc[q],1-bc[q].sum(1)].astype(F); I=lambda A:(A[tr]*b[...,None]).sum(1)
        P0,N0,T0=I(v),I(n),I(T); N0/=np.linalg.norm(N0,axis=1,keepdims=True)+1e-9; T1=T0-N0*(T0*N0).sum(1,keepdims=True); T1/=np.linalg.norm(T1,axis=1,keepdims=True)+1e-9; s_=np.sign((sg[tr]*b).sum(1))[:,None]; B1=np.cross(N0,T1)*s_; a0=(ao[tr]*b).sum(1)
        p=P0+N0*.016; tr_=np.zeros(len(p),F)
        for _ in range(22):
            dd=pc.f.pts(p); stp=np.where(dd>2e-4,np.clip(dd*.85,0,.01),0); stp=np.where(tr_+stp>.046,0,stp); p=(p-N0*stp[:,None]).astype(F); tr_+=stp
        miss=np.abs(pc.f.pts(p))>.004; p2=P0.copy()
        for _ in range(4): p2=(p2-pc.f.grad(p2)*np.clip(pc.f.pts(p2),-.02,.02)[:,None]).astype(F)
        p=np.where(miss[:,None],p2,p).astype(F); g=pc.f.grad(p,.0012); g[np.linalg.norm(g,axis=1)<.5]=(0,0,1); g=np.where(((g*N0).sum(1)<.05)[:,None],N0,g)
        _,m=pc.f.pts(p,mat=True); w=wts(m); h,mp=height(pc,p,w); ta=np.cross(g,(0.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True); tb=np.cross(g,ta); ep=.0009
        ha,_=height(pc,(p+ta*ep).astype(F),w); hb,_=height(pc,(p+tb*ep).astype(F),w); sl=np.clip(np.c_[(ha-h)/ep,(hb-h)/ep],-1.4,1.4); N=g-ta*sl[:,:1]*.85-tb*sl[:,1:]*.85; N/=np.linalg.norm(N,axis=1,keepdims=True)
        # small-scale occlusion from the field itself, times the figure's
        oc=np.zeros(len(p),F)
        for dist,wt in ((.004,.30),(.010,.32),(.022,.38)): oc+=wt*np.clip(pc.f.pts((p+g*dist).astype(F))/dist,0,1)
        oc=oc*np.clip(1+(h-w[:,0]*.0015)*55,.35,1.05); aov=np.clip(a0*1.12,0,1)*np.clip(oc,0,1)
        A_,r_,E_=paint(pc,p,h,mp,w,N,np.clip(oc,0,1)*.55+a0*.45,None); alb[q]=A_; orm[q]=np.c_[.12+.88*aov,r_.clip(.05,1),np.zeros(len(q))]; emi[q]=E_
        tn=np.c_[(N*T1).sum(1),(N*B1).sum(1),(N*N0).sum(1)]; tn[:,2]=np.maximum(tn[:,2],.12); tn/=np.linalg.norm(tn,axis=1,keepdims=True); nrm[q]=tn*.5+.5
    log(o['name'],len(sel))
# ------------- the grown strip: moss, thorn, berry, painted in their own rectangle
y0=int((1-FOOT)*S); H=S-y0; yy=(np.arange(H)+.5)/H; xx=(np.arange(S)+.5)/S; X,Y=np.meshgrid(xx,yy); q=np.stack([X*60,Y*2.2,X*0],-1).reshape(-1,3).astype(F); fa=noise(q,3.1,1.,3).reshape(H,S); fb=noise(np.stack([X*14,Y*7,X*0+4],-1).reshape(-1,3).astype(F),2.,2.,4).reshape(H,S); Hh=fa*1.0+fb*.35
A=np.zeros((H,S,3),F); Rg=np.ones((H,S),F)*.95; 
def rect(k): lo,hi=STRIP[k]; return slice(max(0,int((lo-.01)*S)),int((hi+.01)*S))
s=rect('moss'); t=(fa*.75+fb*.4)[:,s,None]; A[:,s]=mix(np.array([.014,.024,.010],F),np.array([.095,.118,.045],F),ss(.25,.85,t)); A[:,s]=mix(A[:,s],np.array([.20,.205,.12],F),(ss(.35,1.,Y[:,s])*.65)[...,None])
s=rect('thorn'); A[:,s]=mix(np.array([.030,.020,.016],F),np.array([.42,.335,.225],F),(ss(.25,.95,Y[:,s])**1.3)[...,None])*(.7+.6*fa[:,s,None]); Rg[:,s]=mix(.8,.5,Y[:,s])
s=rect('berry'); A[:,s]=np.array([.24,.006,.010],F)*(.5+.9*fb[:,s,None]); Rg[:,s]=.28
g=np.hypot(1,1); gx=cv2.Sobel(Hh.astype(F),cv2.CV_32F,1,0,ksize=3)*1.6; gy=cv2.Sobel(Hh.astype(F),cv2.CV_32F,0,1,ksize=3)*1.6; Ns=np.stack([-gx,gy,np.ones_like(gx)],-1); Ns/=np.linalg.norm(Ns,axis=-1,keepdims=True)
al=alb.reshape(S,S,3); al[y0:]=A; orm.reshape(S,S,3)[y0:]=np.stack([.55+.45*np.clip(fa*1.3,0,1),Rg,0*Rg],-1); nrm.reshape(S,S,3)[y0:]=Ns*.5+.5; e=np.zeros_like(A); s=rect('berry'); e[:,s]=np.array([.035,.001,.001]); emi.reshape(S,S,3)[y0:]=e
# grow the islands' edges into the gaps
have=(idm>=0).reshape(S,S); have[y0:]=True; near=None
_,lab=cv2.distanceTransformWithLabels((~have).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL); pos=np.zeros(lab.max()+1,np.int64); hv=np.where(have.ravel())[0]; pos[lab.ravel()[hv]]=hv; src=pos[lab.ravel()]
srgb=lambda x:np.where(x<=.0031308,12.92*x,1.055*np.clip(x,0,None)**(1/2.4)-.055); D='/home/claude/foes/thornwarden/tex/'; import os; os.makedirs(D,exist_ok=True)
for nm,im,ext in (('albedo',alb,'jpg'),('orm',orm,'jpg'),('emit',emi,'jpg'),('normal',nrm,'png')):
    q=np.empty((S*S,3),np.uint8)
    for r in range(0,S*S,S*256):
        x=np.nan_to_num(np.asarray(im[src[r:r+S*256]]).astype(F),nan=.5); x=srgb(x.clip(0,1)) if nm in('albedo','emit') else x; q[r:r+S*256]=(x*255+.5).clip(0,255).astype(np.uint8)
    cv2.imwrite(f'{D}thornwarden_gear_{nm}.{ext}',q.reshape(S,S,3)[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,93,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444] if ext=='jpg' else [cv2.IMWRITE_PNG_COMPRESSION,6]); log(nm)
pickle.dump(dict(v=v,n=n,uv=uv,f=f,t=np.c_[T,sg],w=np.concatenate([o['w'] for o in out]),names=names,ao=ao),open('final.pkl','wb')); log('done')
