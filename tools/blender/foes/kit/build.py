import sys,time,pickle,cv2,os; KIT=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[os.getcwd(),KIT]; from foe import *; import fast_simplification as fs, xatlas
import foe,humanoid; js,bn,sk=humanoid.js,humanoid.bn,humanoid.sk; _ACC=humanoid._a; _v=humanoid._v; S=int(sys.argv[1]); t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True); DS=2.3; rng=np.random.default_rng(12)
def inject():
    for k,v_ in list(globals().items()):
        if not k.startswith('__'): foe.__dict__.setdefault(k,v_)
inject()
class Piece: pass
height=foe.height
wts=lambda m:m/(m.sum(1,keepdims=True)+1e-6)
def clean(v,f):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
    n,l=cc(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2),directed=False); c=np.bincount(l); k=(c[l]>90)[f].all(1); f=f[k]; u,i=np.unique(f,return_inverse=True); return v[u],i.reshape(-1,3).astype(np.int32)
ix={n:i for i,n in enumerate(names)}; NB=len(names); PC=[]; low={}; W={}
def labelweights(P,v,soft=.0035):
    lab=sorted(set(P.lab)); D=np.full((len(v),len(lab)),9.,F); R=P.arr()
    for r,l in zip(R,P.lab):
        if r[1]!=0: continue
        k=lab.index(l); a,b=r[4:7],r[7:10]
        if r[0]==0: ba=b-a; h=np.clip(((v-a)@ba)/(ba@ba+1e-12),0,1); q=np.linalg.norm(v-a-h[:,None]*ba,axis=1)-(r[10]+(r[11]-r[10])*h)
        elif r[0]==1: q=(np.linalg.norm((v-a)/b,axis=1)-1)*b.min()
        elif r[0]==3:
            cy,sy,c_,s_,cr,sr=np.cos(r[12]),np.sin(r[12]),np.cos(r[13]),np.sin(r[13]),np.cos(r[11]),np.sin(r[11]); x=v-a; x1=cy*x[:,0]+sy*x[:,1]; y1=-sy*x[:,0]+cy*x[:,1]; y2=c_*y1+s_*x[:,2]; z2=-s_*y1+c_*x[:,2]; g_=np.abs(np.stack([cr*x1-sr*z2,y2,sr*x1+cr*z2],1))-b; q=np.linalg.norm(np.maximum(g_,0),axis=1)+np.minimum(g_.max(1),0)
        elif r[0]==4: ba=b-a; L_=np.linalg.norm(ba); h=(v-a)@ba/L_; q=np.maximum(np.sqrt(np.maximum(((v-a)**2).sum(1)-h*h,0))-(r[10]+(r[11]-r[10])*np.clip(h/L_,0,1)),np.maximum(-h,h-L_))
        elif r[0]==5:
            cy,sy,c_,s_,cr,sr=np.cos(r[12]),np.sin(r[12]),np.cos(r[13]),np.sin(r[13]),np.cos(r[14]),np.sin(r[14]); x=v-a; x1=cy*x[:,0]+sy*x[:,1]; y1=-sy*x[:,0]+cy*x[:,1]; y2=c_*y1+s_*x[:,2]; z2=-s_*y1+c_*x[:,2]; g_=np.abs(np.stack([cr*x1-sr*z2,y2,sr*x1+cr*z2],1))-b; q=np.linalg.norm(np.maximum(g_,0),axis=1)+np.minimum(g_.max(1),0)
        elif r[0]==6: q=np.linalg.norm(v-a,axis=1)-b.max()
        else: x=v-a; hh=x@b; q=np.sqrt((np.sqrt(np.maximum((x*x).sum(1)-hh*hh,0))-r[10])**2+hh*hh)-r[11]
        D[:,k]=np.minimum(D[:,k],q)
    e=np.exp(-(D-D.min(1,keepdims=True))/soft); e/=e.sum(1,keepdims=True); w=np.zeros((len(v),NB),F)
    for k,l in enumerate(lab): w[:,ix[l]]=e[:,k]
    return w
def wsmooth(w,f,n):                                     # flesh: weights eased over the mesh, so joints bend round
    if not n: return w
    from scipy.sparse import coo_matrix,diags
    N=len(w); i=np.r_[f[:,0],f[:,1],f[:,2],f[:,1],f[:,2],f[:,0]]; j=np.r_[f[:,1],f[:,2],f[:,0],f[:,0],f[:,1],f[:,2]]; M=coo_matrix((np.ones(len(i)),(i,j)),shape=(N,N)).tocsr(); M=diags(1/np.maximum(np.asarray(M.sum(1)).ravel(),1))@M
    for _ in range(n): w=.5*w+.5*(M@w)
    return w.astype(F)
def keepf(k,v,f):                                      # KEEP={'body':fn(v)->bool}: faces buried under another piece for good are dropped (their triangles and texels go to what is seen)
    q=getattr(foe,'KEEP',{}).get(k)
    if q is None: return v,f
    f=f[q(v)[f].any(1)]; u,i=np.unique(f,return_inverse=True); return v[u],i.reshape(-1,3).astype(np.int32)
for k,(fn,lo,hi,h,tr) in PARTS.items():
    pc=Piece(); pc.name=k; P=fn(); pc.f=Field(P,lo,hi,cs=.02); pc.vol=pc.f.dirvol(.008); v,f=clean(*pc.f.mesh(h,0.)); v,f=keepf(k,v,f); _,m=pc.f.pts(v,mat=True); hh,_=height(pc,v,wts(m)); v=(v+pc.f.grad(v)*hh[:,None]).astype(F)
    v2,f2=fs.simplify(v,f,target_count=tr,agg=getattr(foe,'AGG',{}).get(k,3)); v2,f2=clean2=(np.asarray(v2,F),np.asarray(f2,np.int32)); low[k]=(v2,f2); W[k]=wsmooth(labelweights(P,v2,getattr(foe,'WBLEND',{}).get(k,.0035)),f2,getattr(foe,'WSMOOTH',{}).get(k,0)); PC.append(pc); log(k,len(f),'->',len(f2))
for _k,_s in getattr(foe,'WFROM',{}).items():             # a piece that lies on another one bends with it: WFROM={'gear':'body'}
    from scipy.spatial import cKDTree; _d,_i=cKDTree(low[_s][0]).query(low[_k][0],k=4); _q=1/(_d+1e-4); W[_k]=((W[_s][_i]*(_q/_q.sum(1,keepdims=True))[...,None]).sum(1)).astype(F)
# -------------------------------------------------------- cloth: torn burial linen, open sheets
FOOT=getattr(foe,'FOOT',.20) if hasattr(foe,'cloth') else 0.; cloth=dict(v=[],f=[],uv=[],w=[]); cnt=0
def sheet(P,uv,w):
    global cnt; r,c=P.shape[:2]; q=np.arange(r*c).reshape(r,c)+cnt; a,b,cc,d=q[:-1,:-1],q[:-1,1:],q[1:,1:],q[1:,:-1]; cloth['v'].append(P.reshape(-1,3)); cloth['uv'].append(uv.reshape(-1,2)); cloth['w'].append(w.reshape(-1,NB)); cloth['f'].append(np.concatenate([np.stack([a,b,cc],-1).reshape(-1,3),np.stack([a,cc,d],-1).reshape(-1,3)])); cnt+=r*c
def grid(r,c): return np.meshgrid(np.linspace(0,1,c),np.linspace(0,1,r))
def folds(a,s): return .55*np.sin(9*a+s)+.35*np.sin(17*a+2.1*s)+.25*np.sin(5*a-s)
def W_(shape,**k):
    w=np.zeros(shape+(NB,),F)
    for n,x in k.items(): w[...,ix[n]]=x
    return w/(w.sum(-1,keepdims=True)+1e-9)
def skirt(z0,z1,rx,ry,fx,fy,ph,u0,u1,rows=9,cols=61,front=0.):
    U,T=grid(rows,cols); a=U*2*np.pi+np.pi; drop=1+front*np.cos(a+np.pi/2)**2*0; fo=folds(a,ph)*T**.8; X=np.cos(a)*(rx+fx*T**.8+.019*fo); Y=np.sin(a)*(ry+fy*T**.8+.019*fo)+.004; Z=z0+(z1-z0)*T*drop+.010*np.sin(3*a+ph)*(1-T)
    L=ss(-.35,.35,np.cos(a)); s=np.clip(T*1.15-.05,0,1)*.80; sheet(np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-s,LeftUpperLeg=s*L,RightUpperLeg=s*(1-L)))
CLOTH=hasattr(foe,"cloth"); inject()
if CLOTH: foe.cloth()
if CLOTH:
    for k in cloth: cloth[k]=np.concatenate(cloth[k])
    cloth['n']=vnormals(cloth['v'].astype(F),cloth['f'])
# ---------------------------------------------------------- uv
D=dict(torso=1.,shoulders=1.05,head=1.75,jaw=1.6,arm_l=1.,arm_r=1.,leg_l=.9,leg_r=.9,belt=1.); at=xatlas.Atlas()
for k in low: at.add_mesh(low[k][0]*getattr(foe,'DENS',{}).get(k,1.),low[k][1].astype(np.uint32),vnormals(*low[k]))
co=xatlas.ChartOptions(); co.max_iterations=2; co.normal_deviation_weight=1.; co.max_cost=5.; po=xatlas.PackOptions(); po.padding=3; po.resolution=1500; po.bilinear=True; at.generate(co,po); log('charts',at.chart_count,at.width,at.height,round(at.utilization,2))
out=[]
for i,k in enumerate(low):
    vm,ff,uv=at[i]; N=vnormals(*low[k])[vm]; uv=uv.astype(float)*[1,1-FOOT]; out.append(dict(name=k,v=low[k][0][vm],n=N,f=ff.astype(np.int32),uv=uv,w=W[k][vm]))
for o_ in out:                                   # the game culls back faces: every closed piece must be wound outward
    vv,ff_=o_['v'].astype(float),o_['f']; vol=(vv[ff_[:,0]]*np.cross(vv[ff_[:,1]],vv[ff_[:,2]])).sum()/6; assert vol>0,(o_['name'],'is inside out',vol)
if CLOTH: out.append(dict(name='cloth',**{k:cloth[k] for k in ('v','n','f','uv','w')}))
print('tris',sum(len(o['f']) for o in out),{o['name']:len(o['f']) for o in out})
pickle.dump((out,FOOT),open('low.pkl','wb'))
# ---------------------------------------------------------- bake
R=ctypes.CDLL(KIT+'/librast.so'); v=np.concatenate([o['v'] for o in out]).astype(F); n=np.nan_to_num(np.concatenate([o['n'] for o in out])).astype(F); n[np.linalg.norm(n,axis=1)<.5]=(0,0,1); uv=np.concatenate([o['uv'] for o in out]).astype(F); off=np.cumsum([0]+[len(o['v']) for o in out]); f=np.concatenate([o['f']+k for o,k in zip(out,off)]).astype(np.int32); part=np.repeat(np.arange(len(out)),[len(o['f']) for o in out])
e1,e2=v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]; d1,d2=uv[f[:,1]]-uv[f[:,0]],uv[f[:,2]]-uv[f[:,0]]; det=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]; det=np.where(np.abs(det)<1e-14,1e-14,det); tu=(e1*d2[:,1:2]-e2*d1[:,1:2])/det[:,None]; tv=(e2*d1[:,0:1]-e1*d2[:,0:1])/det[:,None]; ar=np.linalg.norm(np.cross(e1,e2),axis=1,keepdims=True)
tu=tu/(np.linalg.norm(tu,axis=1,keepdims=True)+1e-12)*ar; tv=tv/(np.linalg.norm(tv,axis=1,keepdims=True)+1e-12)*ar; T=np.zeros_like(v); Bt=np.zeros_like(v)
for k in range(3):
    for c in range(3): T[:,c]+=np.bincount(f[:,k],tu[:,c],len(v)); Bt[:,c]+=np.bincount(f[:,k],tv[:,c],len(v))
T-=n*(T*n).sum(1,keepdims=True); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-12; sg=np.where((np.cross(n,T)*-Bt).sum(1)<0,-1.,1.).astype(F)
import bpy
from mathutils.bvhtree import BVHTree; from mathutils import Vector
hard=(part<len(out)-1) if CLOTH else np.ones(len(part),bool); al_=[i for i,o_ in enumerate(out) if o_['name'] in getattr(foe,'ALONE',())]; bvh=BVHTree.FromPolygons(v.tolist(),f[hard&~np.isin(part,al_)].tolist()); own_={i:BVHTree.FromPolygons(v.tolist(),f[part==i].tolist()) for i in al_}; vp_=np.repeat(np.arange(len(out)),[len(o_['v']) for o_ in out]); K=24; ph=np.arange(K)*2.39996; ct=np.sqrt(1-(np.arange(K)+.5)/K); st=np.sqrt(1-ct**2); u,fi_,inv=np.unique(np.round(np.c_[v,n*.5],3),axis=0,return_index=True,return_inverse=True); inv=inv.ravel(); ao=np.zeros(len(u),F)      # ALONE: pieces carried clear of the body in play but lying on it at rest (a shield): they shade nothing and nothing shades them
for i in range(len(u)):
    bv_=own_.get(vp_[fi_[i]],bvh); p=u[i,:3]; nn=u[i,3:]*2; nn=nn/(np.linalg.norm(nn)+1e-9); a=np.cross(nn,(1,0,0) if abs(nn[0])<.8 else (0,1,0)); a/=np.linalg.norm(a)+1e-9; b=np.cross(nn,a); q=Vector(p+nn*.004); s_=0
    for dd in (a[None]*(st*np.cos(ph))[:,None]+b[None]*(st*np.sin(ph))[:,None]+nn[None]*ct[:,None]): h=bv_.ray_cast(q,dd,.22)[3]; s_+=1. if h is None else min(1,h/.22)**.6
    ao[i]=s_/K
ao=np.nan_to_num(ao[inv],nan=.5); log('ao',ao.mean()); idm=np.full(S*S,-1,np.int32); bc=np.zeros((S*S,2),F); R.rast(P_(np.ascontiguousarray(uv)),I_(np.ascontiguousarray(f)),len(f),S,I_(idm),P_(bc)); px=np.where(idm>=0)[0]; log('texels',len(px)/S/S)
alb=np.zeros((S*S,3),F); orm=np.zeros((S*S,3),F); emi=np.zeros((S*S,3),F); nrm=np.zeros((S*S,3),F); nrm[:]=(.5,.5,1); alpha=np.ones(S*S,F)
mix=lambda a,b,t:a*(1-t)+b*t; col=lambda *c:np.array(c,F)[None]; inject(); paint=foe.paint
CH=600000
for pi,o in enumerate(out[:-1] if CLOTH else out):
    pc=PC[pi]; sel=px[part[idm[px]]==pi]
    for s in range(0,len(sel),CH):
        q=sel[s:s+CH]; tr=f[idm[q]]; b=np.c_[bc[q],1-bc[q].sum(1)].astype(F); I=lambda X:(X[tr]*b[...,None]).sum(1); P0,N0,T0=I(v),I(n),I(T); N0/=np.linalg.norm(N0,axis=1,keepdims=True)+1e-9; T1=T0-N0*(T0*N0).sum(1,keepdims=True); T1/=np.linalg.norm(T1,axis=1,keepdims=True)+1e-9; B1=np.cross(N0,T1)*np.sign((sg[tr]*b).sum(1))[:,None]; a0=(ao[tr]*b).sum(1)
        p=P0+N0*.0055; tt=np.zeros(len(p),F)
        for _ in range(20): dd=pc.f.pts(p); stp=np.where(dd>1e-4,np.clip(dd*.85,0,.004),0); stp=np.where(tt+stp>.016,0,stp); p=(p-N0*stp[:,None]).astype(F); tt+=stp
        miss=np.abs(pc.f.pts(p))>.0018; p2=P0.astype(F).copy()
        for _ in range(4): p2=(p2-pc.f.grad(p2,.001)*np.clip(pc.f.pts(p2),-.01,.01)[:,None]).astype(F)
        p=np.where(miss[:,None],p2,p).astype(F); g=pc.f.grad(p,.0006); g=np.where((((g*N0).sum(1)<.05)|(np.linalg.norm(g,axis=1)<.5))[:,None],N0,g); _,m=pc.f.pts(p,mat=True); w=wts(m); h,mp=height(pc,p,w); ta=np.cross(g,(.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True)+1e-9; tb=np.cross(g,ta); ep=.0005
        ha,_=height(pc,(p+ta*ep).astype(F),w); hb,_=height(pc,(p+tb*ep).astype(F),w); sl=np.clip(np.c_[(ha-h)/ep,(hb-h)/ep],-1.4,1.4)*.9; N=g-ta*sl[:,:1]-tb*sl[:,1:]; N/=np.linalg.norm(N,axis=1,keepdims=True); oc=np.zeros(len(p),F)
        for ds,wt in ((.0018,.28),(.005,.34),(.012,.38)): oc+=wt*np.clip(pc.f.pts((p+g*ds).astype(F))/ds,0,1)
        oc=np.clip(oc*np.clip(1+h*110,.35,1.05),0,1); a_,r_,e_=paint(pc,p,mp,w,N,oc*.6+a0*.4); alb[q]=a_; orm[q]=np.c_[.10+.90*np.clip(a0*1.1,0,1)*oc,r_.clip(.05,1),foe.metal(pc,p,mp,w) if hasattr(foe,'metal') else 0*r_]; emi[q]=e_; tn=np.c_[(N*T1).sum(1),(N*B1).sum(1),(N*N0).sum(1)]; tn[:,2]=np.maximum(tn[:,2],.12); nrm[q]=tn/np.linalg.norm(tn,axis=1,keepdims=True)*.5+.5
    log(o['name'],len(sel))
y0=S
if CLOTH:
    # cloth strip, painted flat: weave, fold shade, stains, tears cut by alpha
    y0=int((1-FOOT)*S); H=S-y0; X,Y=np.meshgrid((np.arange(S)+.5)/S,(np.arange(H)+.5)/H); q3=lambda a,b,z=0.:np.stack([X*a,Y*b,X*0+z],-1).reshape(-1,3).astype(F); N_n=lambda a,b,z,o:noise(q3(a,b,z),1.,z,o).reshape(H,S)
    A_,ro,al_,Hm=foe.paint_cloth(X,Y,N_n)   # linear albedo HxSx3, roughness, alpha, height
    _n,_l,_st,_=cv2.connectedComponentsWithStats((al_>.5).astype(np.uint8),connectivity=4); _ok=np.zeros(_n,bool); _ok[np.unique(_l[:max(2,len(al_)//12)])]=1; _ok|=_st[:,4]>.004*al_.size; al_=al_*_ok[_l]       # scraps torn loose from their cloth would hang in the air
    gx=cv2.Sobel(Hm.astype(F),cv2.CV_32F,1,0,ksize=3)*1.5; gy=cv2.Sobel(Hm.astype(F),cv2.CV_32F,0,1,ksize=3)*1.5; Ns=np.stack([-gx,gy,np.ones_like(gx)],-1); Ns/=np.linalg.norm(Ns,axis=-1,keepdims=True)
    alb.reshape(S,S,3)[y0:]=A_; orm.reshape(S,S,3)[y0:]=np.stack([.45+.55*ss(-.9,.9,Hm-cv2.GaussianBlur(Hm,(0,0),S/170)),ro,0*ro],-1); nrm.reshape(S,S,3)[y0:]=Ns*.5+.5; emi.reshape(S,S,3)[y0:]=0; alpha.reshape(S,S)[y0:]=al_
for q in (alb,orm,emi,nrm): np.nan_to_num(q,copy=False,nan=.5)
have=(idm>=0).reshape(S,S); have[y0:]=True; _,lab=cv2.distanceTransformWithLabels((~have).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL); pos=np.zeros(lab.max()+1,np.int64); hv=np.where(have.ravel())[0]; pos[lab.ravel()[hv]]=hv; src=pos[lab.ravel()]
srgb=lambda x:np.where(x<=.0031308,12.92*x,1.055*np.clip(x,0,None)**(1/2.4)-.055); os.makedirs('tex',exist_ok=True); U8=lambda im:(im[src].reshape(S,S,-1)*255+.5).clip(0,255).astype(np.uint8)
imgs={}
for nm,im in (('albedo',srgb(alb.clip(0,1))),('orm',orm),('emit',srgb(emi.clip(0,1))),('normal',nrm)):
    x=U8(im)[:,:,::-1]; x=np.dstack([x,(alpha.reshape(S,S)*255).astype(np.uint8)]) if nm=='albedo' else x; ok,b=cv2.imencode('.webp',x,[cv2.IMWRITE_WEBP_QUALITY,101 if nm=='normal' else 92]); imgs[nm]=b.tobytes(); open(f'tex/{nm}.webp','wb').write(imgs[nm]); getattr(foe,'EXTERNAL',False) and open(f'tex/{foe.NAME}_{nm}.webp','wb').write(imgs[nm]); print(nm,len(b)//1024,'KB')
# ---------------------------------------------------------- glb: the shipped nodes, skin and clips kept, the meshes replaced
NAME=getattr(foe,'NAME',os.path.basename(os.getcwd())); EXT=getattr(foe,'EXTERNAL',False); MN=getattr(foe,'MESH_NODE',None); M1,M2=getattr(foe,'MATERIALS',('Bones','Shroud')); ALPHA=CLOTH
g=lambda a:np.stack([a[:,0],a[:,2],-a[:,1]],1).astype('<f4'); w=np.concatenate([o['w'] for o in out]); w[w<.02]=0; top=np.argsort(-w,1)[:,:4]; ww=np.take_along_axis(w,top,1); print('unweighted',(ww.sum(1)<1e-6).sum()); assert (ww.sum(1)>1e-6).all(),'a vertex follows no bone'; ww/=ww.sum(1,keepdims=True); top=np.where(ww>0,top,0)
o=bytearray(); BV=[]; AC=[]
def put(x,kind,target=None,mm=False):
    raw=x if isinstance(x,bytes) else x.tobytes()
    while len(o)%4: o.extend(b'\0')
    BV.append(dict(buffer=0,byteOffset=len(o),byteLength=len(raw),**({'target':target} if target else {}))); o.extend(raw)
    if kind is None: return len(BV)-1
    a=dict(bufferView=len(BV)-1,componentType={'<f4':5126,'|u1':5121,'<u4':5125}[x.dtype.str],count=len(x),type=kind)
    if mm: a['min']=x.min(0).astype(float).tolist(); a['max']=x.max(0).astype(float).tolist()
    AC.append(a); return len(AC)-1
SZ={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}; NC=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16); done={}
def keep(i):                                          # a shipped accessor, copied tight
    if i in done: return done[i]
    a=dict(js['accessors'][i]); bv=js['bufferViews'][a['bufferView']]; n_=SZ[a['componentType']]*NC[a['type']]; st=bv.get('byteStride') or n_; o0=bv.get('byteOffset',0)+a.pop('byteOffset',0); raw=b''.join(bn[o0+k*st:o0+k*st+n_] for k in range(a['count'])) if st!=n_ else bytes(bn[o0:o0+n_*a['count']])
    a['bufferView']=put(raw,None); AC.append(a); done[i]=len(AC)-1; return done[i]
at=dict(POSITION=put(g(v),'VEC3',34962,True),NORMAL=put(g(n),'VEC3',34962),TANGENT=put(np.c_[g(T),sg].astype('<f4'),'VEC4',34962),TEXCOORD_0=put(uv.astype('<f4'),'VEC2',34962),JOINTS_0=put(top.astype('u1'),'VEC4',34962),WEIGHTS_0=put(ww.astype('<f4'),'VEC4',34962)); NODES=getattr(foe,'NODES',{}); pn=[o_['name'] for o_ in out]; own=np.isin(part,[pn.index(q) for v_ in NODES.values() for q in ([v_] if isinstance(v_,str) else v_)])      # parts the game finds by node name (Bell, Kin_shield_hand_l): a mesh node each, same skin
i1=put(f[hard&~own].astype('<u4').reshape(-1,1),'SCALAR',34963); iN={k:put(f[np.isin(part,[pn.index(q) for q in ([v_] if isinstance(v_,str) else v_)])].astype('<u4').reshape(-1,1),'SCALAR',34963) for k,v_ in NODES.items()}; i2=put(f[~hard].astype('<u4').reshape(-1,1),'SCALAR',34963) if CLOTH else None
mesh_nodes=[i for i,x in enumerate(js['nodes']) if 'mesh' in x]; keepn=next((i for i in mesh_nodes if js['nodes'][i].get('name')==MN),next(i for i in mesh_nodes if 'skin' in js['nodes'][i])); nodes=[]
for i,x in enumerate(js['nodes']):
    x=dict(x)
    if i==keepn: x['mesh']=0
    elif x.get('name') in NODES: x['mesh']=1+list(NODES).index(x['name'])
    elif 'mesh' in x: x=None
    nodes.append(x)
mp={}; nn=[]
for i,x in enumerate(nodes):
    if x is not None: mp[i]=len(nn); nn.append(x)
for x in nn:
    if 'children' in x: x['children']=[mp[c] for c in x['children'] if c in mp] or x.pop('children') and None
    if x.get('children') is None: x.pop('children',None)
miss=[k for k in NODES if k not in [x.get('name') for x in nn]]; assert not miss,('not a node of the shipped glb',miss)
sk2=dict(sk,joints=[mp[c] for c in sk['joints']],inverseBindMatrices=keep(sk['inverseBindMatrices'])); 
if 'skeleton' in sk: sk2['skeleton']=mp[sk['skeleton']]
an=[dict(a,channels=[dict(c,target=dict(c['target'],node=mp[c['target']['node']])) for c in a['channels'] if c['target'].get('node') in mp],samplers=[dict(q,input=keep(q['input']),output=keep(q['output'])) for q in a['samplers']]) for a in js.get('animations',[])]
KN=('albedo','normal','orm','emit')
def mat(nm,**k):
    if EXT: return dict(name=nm,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=1),**k)
    return dict(name=nm,pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicRoughnessTexture=dict(index=2)),normalTexture=dict(index=1),occlusionTexture=dict(index=2),emissiveTexture=dict(index=3),emissiveFactor=[1,1,1],**k)
prims=[dict(attributes=at,indices=i1,material=0)]+([dict(attributes=at,indices=i2,material=1)] if CLOTH else [])
js2=dict(asset=dict(version='2.0',generator='Umbral Reaches: '+NAME+' sculpt'),scene=0,scenes=[dict(js['scenes'][0],nodes=[mp[c] for c in js['scenes'][0]['nodes'] if c in mp])],nodes=nn,skins=[sk2],meshes=[dict(name=js['nodes'][keepn].get('name','G_Body'),primitives=prims)]+[dict(name=k,primitives=[dict(attributes=at,indices=iN[k],material=0)]) for k in NODES],materials=[mat(M1)]+([mat(M2,doubleSided=True,alphaMode='MASK',alphaCutoff=.5)] if CLOTH else []))
if an: js2['animations']=an
if not EXT: js2.update(textures=[dict(sampler=0,extensions=dict(EXT_texture_webp=dict(source=i))) for i in range(4)],samplers=[dict(magFilter=9729,minFilter=9987)],images=[dict(bufferView=put(imgs[k],None),mimeType='image/webp',name=M1+'_'+k) for k in KN],extensionsUsed=['EXT_texture_webp'],extensionsRequired=['EXT_texture_webp'])
js2.update(accessors=AC,bufferViews=BV,buffers=[dict(byteLength=0)])
while len(o)%4: o.extend(b'\0')
js2['buffers'][0]['byteLength']=len(o); Jb=json.dumps(js2,separators=(',',':')).encode(); Jb+=b' '*(-len(Jb)%4); open(NAME+'.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(Jb)+len(o))+struct.pack('<II',len(Jb),0x4E4F534A)+Jb+struct.pack('<II',len(o),0x004E4942)+bytes(o)); log(NAME,'verts',len(v),'tris',len(f),'joints',len(names),'clips',len(an),'glb KB',len(o)//1024)
