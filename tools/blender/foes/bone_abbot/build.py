"""python3 build.py <map size> : game mesh, maps (external, <boss>_gear_*.jpg/png) and the glb with the shipped nodes, skin and clips kept"""
import sys,time,pickle,cv2,os,ctypes; KIT=os.environ.get('FOE_KIT','../kit'); sys.path[:0]=[os.getcwd(),KIT]; from mesh import *; import xatlas
S=int(sys.argv[1]); t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True); BV=ctypes.CDLL(os.path.abspath(KIT+'/libbvh.so')); BV.bvh_new.restype=ctypes.c_void_p; R_=ctypes.CDLL(os.path.abspath(KIT+'/librast.so'))
class Piece: pass
PC={}; low={}; W={}
def wts(m): return m/(m.sum(1,keepdims=True)+1e-6)
import hashlib
def lowmesh(k,spec,P,f_):                                                # decimated to its count: gently if that will do, harder if not
    h=hashlib.md5(P.arr().tobytes()+repr(spec[1:]).encode()+b'3').hexdigest(); fn='/tmp/ab_low_%s.pkl'%k
    if os.path.exists(fn):
        d=pickle.load(open(fn,'rb'))
        if d[0]==h: return d[1],d[2]
    v,f=clean(*f_.mesh(spec[3])); 
    for ag in (3,5,7,9):
        v2,f2=fs.simplify(v,f,target_count=spec[4],agg=ag); v2,f2=np.asarray(v2,F),np.asarray(f2,np.int32)
        if len(f2)<spec[4]*1.12: break
    v2,f2=clean(v2,f2,10); pickle.dump((h,v2,f2),open(fn,'wb')); return v2,f2
for k,spec in {**PARTS,**LIB}.items():
    P=spec[0](); pc=Piece(); pc.f=Field(P,spec[1],spec[2],cs=.02); pc.vol=pc.f.dirvol(.008); v2,f2=lowmesh(k,spec,P,pc.f); vol=(v2[f2[:,0]].astype(float)*np.cross(v2[f2[:,1]],v2[f2[:,2]])).sum(); assert vol>0,(k,'inside out')
    low[k]=(v2,f2); PC[k]=pc; W[k]=wsmooth(labelweights(P,v2,WBLEND.get(k,.0035)),f2,WSMOOTH.get(k,0)) if k in PARTS else None
log('low',{k:len(low[k][1]) for k in low})
# ---- one map: every sculpt once, the cloth its strip
at=xatlas.Atlas(); K_=list(low)
for k in K_: at.add_mesh(low[k][0]*DENS.get(k,1.),low[k][1].astype(np.uint32),vnormals(*low[k]))
co=xatlas.ChartOptions(); co.max_iterations=2; co.normal_deviation_weight=1.; co.max_cost=5.; po=xatlas.PackOptions(); po.padding=4; po.resolution=2048; po.bilinear=True; at.generate(co,po); log('charts',at.chart_count,at.width,at.height,round(at.utilization,2))
base={}
for i,k in enumerate(K_):
    vm,ff,uv=at[i]; base[k]=dict(name=k,v=low[k][0][vm],n=np.nan_to_num(vnormals(*low[k])[vm]),f=ff.astype(np.int32),uv=(uv.astype(float)*[1,1-FOOT]).astype(F),w=W[k][vm] if W[k] is not None else None)
SH_=[shells(s) for s in SHEETS]; HA=tubes()
def tangents(o):
    v,n,uv,f=o['v'],o['n'],o['uv'],o['f']; e1,e2=v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]; d1,d2=uv[f[:,1]]-uv[f[:,0]],uv[f[:,2]]-uv[f[:,0]]; det=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]; det=np.where(np.abs(det)<1e-14,1e-14,det); tu=(e1*d2[:,1:2]-e2*d1[:,1:2])/det[:,None]; tv=(e2*d1[:,0:1]-e1*d2[:,0:1])/det[:,None]; ar=np.linalg.norm(np.cross(e1,e2),axis=1,keepdims=True)
    tu=tu/(np.linalg.norm(tu,axis=1,keepdims=True)+1e-12)*ar; tv=tv/(np.linalg.norm(tv,axis=1,keepdims=True)+1e-12)*ar; T=np.zeros_like(v); B=np.zeros_like(v)
    for k in range(3):
        for c in range(3): T[:,c]+=np.bincount(f[:,k],tu[:,c],len(v)); B[:,c]+=np.bincount(f[:,k],tv[:,c],len(v))
    T-=n*(T*n).sum(1,keepdims=True); l=np.linalg.norm(T,axis=1,keepdims=True); T=np.where(l>1e-9,T/(l+1e-12),np.cross(n,(.3,.5,.8))); o['t']=T.astype(F); o['sg']=np.where((np.cross(n,T)*-B).sum(1)<0,-1.,1.).astype(F)
for o in [*base.values(),*SH_,HA]: o['n'][np.linalg.norm(o['n'],axis=1)<.5]=(0,0,1); tangents(o)
out=[base[k] for k in PARTS]
for (k,M,t,w) in INST:
    b=base[k]; s=np.cbrt(np.linalg.det(M)); Rm=M/s; out.append(dict(name=k,v=(b['v']@M.T+t).astype(F),n=(b['n']@Rm.T).astype(F),t=(b['t']@Rm.T).astype(F),sg=b['sg'],f=b['f'],uv=b['uv'],w=np.repeat(wvec(w)[None],len(b['v']),0)))
out+=SH_+[HA]; tc={}; [tc.__setitem__(o['name'],tc.get(o['name'],0)+len(o['f'])) for o in out]; print('tris',sum(tc.values()),tc)
# ---- occlusion: rays against the whole figure; a library piece against its own kind packed round it
def ao_of(tris,p,n,dist,K=40):
    T=np.ascontiguousarray(tris.reshape(-1,9),F); own=np.zeros(len(T),np.int32); b=ctypes.c_void_p(BV.bvh_new(P_(T),I_(own),ctypes.c_long(len(T)))); ph=np.arange(K)*2.39996; ct=np.sqrt(1-(np.arange(K)+.5)/K); st=np.sqrt(1-ct**2); a=np.cross(n,np.where(np.abs(n[:,:1])<.8,A([(1.,0,0)]),A([(0,1.,0)]))); a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-9; bb=np.cross(n,a); o=np.zeros(len(p),F); org=np.ascontiguousarray(p+n*dist*.022,F); m=len(p)
    for i in range(K): d=np.ascontiguousarray(a*st[i]*np.cos(ph[i])+bb*st[i]*np.sin(ph[i])+n*ct[i],F); t=np.empty(m,F); tri=np.empty(m,np.int32); fc=np.empty(m,F); nr=np.empty((m,3),F); BV.bvh_hit(b,P_(org),P_(d),P_(np.full(m,dist,F)),I_(np.full(m,-1,np.int32)),ctypes.c_long(m),P_(t),I_(tri),P_(fc),P_(nr)); o+=np.where(tri<0,1,np.clip(t/dist,0,1)**.6)/K
    return o
ALL=np.concatenate([o['v'][o['f']].reshape(-1,9) for o in out if o['name']!='hair'])
for o in [base[k] for k in PARTS]+SH_: o['ao']=ao_of(ALL,o['v'],o['n'],.20)
for k in LIB:
    b=base[k]; me=b['v'][b['f']]; L=[me]
    if k[:5]=='skull': L+=[me+A(q,F) for q in ((.135,.01,0),(-.135,.01,0),(.06,.02,-.175),(-.07,.02,-.175))]; g=.4; L.append(A([[(-g,.075,-g),(g,.075,-g),(g,.075,g)],[(-g,.075,-g),(g,.075,g),(-g,.075,g)]],F))
    if k=='knob': L+=[me+A(q,F) for q in ((.05,0,0),(-.05,0,0),(.02,0,.036),(-.02,0,-.036))]
    if k=='vert': L+=[me+A((0,0,z),F) for z in (.0335,-.0335)]
    b['ao']=ao_of(np.concatenate(L).reshape(-1,9),b['v'],b['n'],.16)
log('ao')
# ---- bake
idm=np.full(S*S,-1,np.int32); bc=np.zeros((S*S,2),F); alb=np.zeros((S*S,3),np.uint8); orm=np.zeros((S*S,3),np.uint8); emi=np.zeros((S*S,3),np.uint8); nrmm=np.zeros((S*S,3),np.uint8); have=np.zeros(S*S,bool); nrmm[:]=(128,128,255)
srgb=lambda x:np.where(x<=.0031308,12.92*x,1.055*np.clip(x,1e-6,None)**(1/2.4)-.055); u8=lambda x:(np.nan_to_num(x,nan=.5)*255+.5).clip(0,255).astype(np.uint8); CH=400000
def write(q,a_,ao_,r_,me_,e_,tn): alb[q]=u8(srgb(a_.clip(0,1))); orm[q]=u8(np.c_[ao_,r_.clip(.05,1),me_.clip(0,1)]); emi[q]=u8(srgb(e_.clip(0,1))); tn[:,2]=np.maximum(tn[:,2],.12); nrmm[q]=u8(tn/np.linalg.norm(tn,axis=1,keepdims=True)*.5+.5); have[q]=True
for o in [base[k] for k in K_]+SH_:
    k=o['name']; cl=k not in base; f=o['f'][:o['outer']] if cl else o['f']; f=np.ascontiguousarray(f,np.int32); idm[:]=-1; R_.rast(P_(np.ascontiguousarray(o['uv'],F)),I_(f),len(f),S,I_(idm),P_(bc)); sel=np.where(idm>=0)[0]; s=KS.get(k,1.)
    for c0 in range(0,len(sel),CH):
        q=sel[c0:c0+CH]; tr=f[idm[q]]; b=np.c_[bc[q],1-bc[q].sum(1)].astype(F); I=lambda X:(X[tr]*b[...,None]).sum(1); P0,N0,T0=I(o['v']),I(o['n']),I(o['t']); N0/=np.linalg.norm(N0,axis=1,keepdims=True)+1e-9; T1=T0-N0*(T0*N0).sum(1,keepdims=True); T1/=np.linalg.norm(T1,axis=1,keepdims=True)+1e-9; B1=np.cross(N0,T1)*np.sign((o['sg'][tr]*b).sum(1))[:,None]; a0=(o['ao'][tr]*b).sum(1)
        if cl:
            uvp=I(o['uv']); u0,u1=[x['uv'] for x in SHEETS if x['name']==k][0]; U=((uvp[:,0]-u0)/(u1-u0)).astype(F); V=((uvp[:,1]-(1-FOOT+.006))/(FOOT-.012)).astype(F); p=P0.astype(F); g=N0; H=lambda x,du=0:cloth_h(k,x,U,V); h,mp=H(p); ta=np.cross(g,(.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True)+1e-9; tb=np.cross(g,ta); ep=.0008; ha,_=H((p+ta*ep).astype(F)); hb,_=H((p+tb*ep).astype(F)); sl=np.clip(np.c_[(ha-h)/ep,(hb-h)/ep],-1.2,1.2); N=g-ta*sl[:,:1]-tb*sl[:,1:]; N/=np.linalg.norm(N,axis=1,keepdims=True); oc=np.clip(1+h*45,.45,1.05); a_,r_,me_,e_=cloth_paint(k,p,U,V,mp,N,np.clip(a0*1.1,0,1)*oc); aov=.12+.88*np.clip(a0*1.1,0,1)*np.clip(oc,0,1)
        else:
            pc=PC[k]; mx=.016/s; p=P0+N0*.0055/s; tt=np.zeros(len(p),F)
            for _ in range(20): dd=pc.f.pts(p); stp=np.where(dd>1e-4,np.clip(dd*.85,0,.004/s),0); stp=np.where(tt+stp>mx,0,stp); p=(p-N0*stp[:,None]).astype(F); tt+=stp
            miss=np.abs(pc.f.pts(p))>.0018/s; p2=P0.astype(F).copy()
            for _ in range(4): p2=(p2-pc.f.grad(p2,.001)*np.clip(pc.f.pts(p2),-.01,.01)[:,None]).astype(F)
            p=np.where(miss[:,None],p2,p).astype(F); g=pc.f.grad(p,.0006/s); g=np.where((((g*N0).sum(1)<.05)|(np.linalg.norm(g,axis=1)<.5))[:,None],N0,g); _,m=pc.f.pts(p,mat=True); w=wts(m); h,mp=height(k,pc,p,w,g); ta=np.cross(g,(.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True)+1e-9; tb=np.cross(g,ta); ep=.0005/s
            ha,_=height(k,pc,(p+ta*ep).astype(F),w,g); hb,_=height(k,pc,(p+tb*ep).astype(F),w,g); sl=np.clip(np.c_[(ha-h)/ep,(hb-h)/ep],-1.4,1.4)*.9; N=g-ta*sl[:,:1]-tb*sl[:,1:]; N/=np.linalg.norm(N,axis=1,keepdims=True); oc=np.zeros(len(p),F)
            for ds,wt in ((.0018,.28),(.005,.34),(.012,.38)): oc+=wt*np.clip(pc.f.pts((p+g*ds/s).astype(F))/(ds/s),0,1)
            oc=np.clip(oc*np.clip(1+h*s*110,.35,1.05),0,1); a_,r_,me_,e_=paint(k,p,mp,w,N,oc*.6+a0*.4); aov=.10+.90*np.clip(a0*1.1,0,1)*oc
        tn=np.c_[(N*T1).sum(1),(N*B1).sum(1),(N*N0).sum(1)]; write(q,a_,aov,r_,me_,e_,tn)
    log(k,len(sel))
# hair: its own lanes, painted flat
y0=int((1-FOOT)*S); x0,x1=int(.9125*S),int(.9515*S); Y,X=np.mgrid[y0:S,x0:x1].astype(F)/S; q3=np.stack([X*900,(Y-(1-FOOT))*14,0*X],-1).reshape(-1,3).astype(F); st=noise(q3,1.,2.,2).reshape(X.shape)[...,None]; V=((Y-(1-FOOT))/FOOT)[...,None]; lane=((X-.914)/.036)[...,None]
hc=mix(np.array([.11,.098,.088],F),np.array([.46,.43,.38],F),ss(.25,.75,st))*np.where(lane>.5,.42,1.); hc=mix(hc,np.array([.34,.26,.16],F),ss(.55,1.,V)*.45); q=(np.arange(y0,S)[:,None]*S+np.arange(x0,x1)[None]).ravel(); n_=len(q); write(q,hc.reshape(-1,3),(.45+.55*(1-V*.2)*np.ones_like(st)).ravel(),np.full(n_,.62),np.zeros(n_),np.zeros((n_,3)),np.stack([(st.ravel()-.5)*1.2,0*st.ravel(),np.ones(n_)],1))
log('texels',have.mean().round(3)); hv=have.reshape(S,S); _,lb_=cv2.distanceTransformWithLabels((~hv).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL); pos=np.zeros(lb_.max()+1,np.int32); w_=np.where(have)[0]; pos[lb_.ravel()[w_]]=w_; src=pos[lb_.ravel()]; os.makedirs('tex',exist_ok=True)
for nm,im,ext in (('albedo',alb,'jpg'),('orm',orm,'jpg'),('emit',emi,'jpg'),('normal',nrmm,'png')): cv2.imwrite(f'tex/{NAME}_gear_{nm}.{ext}',im[src].reshape(S,S,3)[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,93,cv2.IMWRITE_JPEG_SAMPLING_FACTOR,cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444] if ext=='jpg' else [cv2.IMWRITE_PNG_COMPRESSION,6])
log('maps')
# ---- glb
v,n,t,sg,uv,w=[np.concatenate([o[k] for o in out]) for k in ('v','n','t','sg','uv','w')]; off=np.cumsum([0]+[len(o['v']) for o in out]); f=np.concatenate([o['f']+k for o,k in zip(out,off)]).astype(np.uint32); g=lambda a:np.stack([a[:,0],a[:,2],-a[:,1]],1).astype('<f4')
w=w.copy(); w[w<.02]=0; top=np.argsort(-w,1)[:,:4]; ww=np.take_along_axis(w,top,1); assert (ww.sum(1)>1e-6).all(); ww/=ww.sum(1,keepdims=True); top=np.where(ww>0,top,0); o_=bytearray(); BF=[]; AC=[]
def put_(raw,target=None):
    while len(o_)%4: o_.extend(b'\0')
    BF.append(dict(buffer=0,byteOffset=len(o_),byteLength=len(raw),**({'target':target} if target else {}))); o_.extend(raw); return len(BF)-1
def pacc(x,kind,target,mm=False):
    a=dict(bufferView=put_(x.tobytes(),target),componentType={'<f4':5126,'|u1':5121,'<u4':5125}[x.dtype.str],count=len(x),type=kind)
    if mm: a['min']=x.min(0).astype(float).tolist(); a['max']=x.max(0).astype(float).tolist()
    AC.append(a); return len(AC)-1
done={}
def keep(i):
    if i not in done: x=acc(i); a=dict(js['accessors'][i]); a.pop('byteOffset',0); a['bufferView']=put_(np.ascontiguousarray(x).tobytes()); AC.append(a); done[i]=len(AC)-1
    return done[i]
at_=dict(POSITION=pacc(g(v),'VEC3',34962,True),NORMAL=pacc(g(n),'VEC3',34962),TANGENT=pacc(np.c_[g(t),sg].astype('<f4'),'VEC4',34962),TEXCOORD_0=pacc(uv.astype('<f4'),'VEC2',34962),JOINTS_0=pacc(top.astype('u1'),'VEC4',34962),WEIGHTS_0=pacc(ww.astype('<f4'),'VEC4',34962)); fi=pacc(f.reshape(-1,1).astype('<u4'),'SCALAR',34963)
nodes=[dict(x) for x in js['nodes']]; kn=[i for i,x in enumerate(nodes) if x.get('name')=='G_Gear'][0]; drop=[i for i,x in enumerate(nodes) if 'mesh' in x and i!=kn]; nodes[kn]['mesh']=0; mp={}; nn=[]
for i,x in enumerate(nodes):
    if i not in drop: mp[i]=len(nn); nn.append(x)
for x in nn:
    if 'children' in x: x['children']=[mp[c] for c in x['children'] if c in mp]
sk2=dict(sk,joints=[mp[c] for c in sk['joints']],inverseBindMatrices=keep(sk['inverseBindMatrices'])); [sk2.__setitem__('skeleton',mp[sk['skeleton']]) for _ in [0] if 'skeleton' in sk]
an=[dict(a,channels=[dict(c,target=dict(c['target'],node=mp[c['target']['node']])) for c in a['channels']],samplers=[dict(q,input=keep(q['input']),output=keep(q['output'])) for q in a['samplers']]) for a in js['animations']]
j2=dict(asset=dict(version='2.0',generator='Umbral Reaches: '+NAME+' sculpt'),scene=0,scenes=[dict(js['scenes'][0],nodes=[mp[c] for c in js['scenes'][0]['nodes'] if c in mp])],nodes=nn,skins=[sk2],meshes=[dict(name='G_Gear',primitives=[dict(attributes=at_,indices=fi,material=0)])],materials=[dict(name=NAME+'_gear',pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=1))],animations=an,accessors=AC,bufferViews=BF,buffers=[dict(byteLength=0)])
import struct,json
while len(o_)%4: o_.extend(b'\0')
j2['buffers'][0]['byteLength']=len(o_); Jb=json.dumps(j2,separators=(',',':')).encode(); Jb+=b' '*(-len(Jb)%4); open(NAME+'.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(Jb)+len(o_))+struct.pack('<II',len(Jb),0x4E4F534A)+Jb+struct.pack('<II',len(o_),0x004E4942)+bytes(o_)); log(NAME,'verts',len(v),'tris',len(f),'joints',len(names),'clips',len(an),'glb KB',len(o_)//1024)
