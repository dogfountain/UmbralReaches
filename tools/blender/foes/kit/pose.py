"""The sculpt in the game's own clips with its own paint, no bake: python3 ../kit/pose.py out.jpg [coarse=1.7] [shots=idle:.3:f,idle:.3:s,idle:.3:b,idle:.3:p] [arch=shambler] [W=480]  -- run in the foe's folder (~30 s).
Weights, cloth and paint are build.py's, so what tears or stretches here tears in the game. View letters as in see.sh."""
import sys,os,json,struct,time; t00=time.time(); KIT=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[os.getcwd(),KIT]
OUT=sys.argv[1]; Q=float(sys.argv[2]) if len(sys.argv)>2 else 1.7; SHOTS=sys.argv[3] if len(sys.argv)>3 else 'idle:.3:f,idle:.3:s,idle:.3:b,idle:.3:p'; ARCH=sys.argv[4] if len(sys.argv)>4 else 'shambler'; WID=int(sys.argv[5]) if len(sys.argv)>5 else 480
import foe; foe.PARTS={k:(a,b,c,h*Q,t) for k,(a,b,c,h,t) in foe.PARTS.items()}; sys.argv=['x','256']; exec(open(KIT+'/build.py').read().split('# ---------------------------------------------------------- uv')[0]); import cv2,ctypes
mix=lambda a,b,t:a*(1-t)+b*t; col=lambda *c:np.array(c,F)[None]; inject()
TOG=lambda p:np.stack([p[...,0],p[...,2],-p[...,1]],-1); FROMG=lambda p:np.stack([p[...,0],-p[...,2],p[...,1]],-1)
def clips():
    C={}
    for f_ in ('anim_humanoid','anim_foe_mocap'):
        d_=open(f'/home/claude/umbralreaches/art/models/aaa/{f_}.glb','rb').read(); n_=struct.unpack('<I',d_[12:16])[0]; j_=json.loads(d_[20:20+n_]); b_=d_[20+n_+8:]
        for a_ in j_['animations']:
            if a_['name'].startswith(ARCH+'_'): C[a_['name'][len(ARCH)+1:]]=(j_,b_,a_)
    return C
def acc(j_,b_,i):
    a_=j_['accessors'][i]; bv=j_['bufferViews'][a_['bufferView']]; c={'SCALAR':1,'VEC3':3,'VEC4':4}[a_['type']]; return np.frombuffer(b_,'<f4',a_['count']*c,bv.get('byteOffset',0)+a_.get('byteOffset',0)).reshape(-1,c)
def qm(q): x,y,z,w=q/np.linalg.norm(q); return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def gpose(j_,over):
    N=j_['nodes']; par={c:i for i,x in enumerate(N) for c in x.get('children',[])}; G={}
    def g_(i):
        if i in G: return G[i]
        x=N[i]; o_=over.get(i,{}); M=np.eye(4); s_=np.array(o_.get('scale',x.get('scale',[1,1,1])),float); M[:3,:3]=qm(np.array(o_.get('rotation',x.get('rotation',[0,0,0,1])),float))*s_; M[:3,3]=o_.get('translation',x.get('translation',[0,0,0])); G[i]=(g_(par[i])@M) if i in par else M; return G[i]
    return {N[i].get('name'):g_(i) for i in range(len(N))},par
CL=clips(); PAR={}
_p={c:i for i,x in enumerate(js['nodes']) for c in x.get('children',[])}
for i,x in enumerate(js['nodes']):
    if x['name'] in names: PAR[x['name']]=js['nodes'][_p[i]]['name'] if i in _p and js['nodes'][_p[i]]['name'] in names else None
def matrices(clip,t):                         # each bone turns as the clip's bone does from its own rest; joints keep this body's lengths
    j_,b_,a_=CL[clip]; T=max(acc(j_,b_,s_['input'])[-1,0] for s_ in a_['samplers'])*t; over={}
    for c in a_['channels']:
        s_=a_['samplers'][c['sampler']]; ti=acc(j_,b_,s_['input'])[:,0]; v_=acc(j_,b_,s_['output']); k=min(np.searchsorted(ti,T),len(ti)-1); k0=max(k-1,0); u=0 if ti[k]==ti[k0] else np.clip((T-ti[k0])/(ti[k]-ti[k0]),0,1); a0,a1=v_[k0],v_[k]
        if c['target']['path']=='rotation' and a0@a1<0: a1=-a1
        over.setdefault(c['target']['node'],{})[c['target']['path']]=a0*(1-u)+a1*u
    G1,_=gpose(j_,over); G0,_=gpose(j_,{}); D={}; X={}; un=lambda M:M/np.linalg.norm(M,axis=0)
    for n in names:
        D[n]=un(G1[n][:3,:3])@un(G0[n][:3,:3]).T if n in G1 else None
    def pos(n):
        if n in X: return X[n]
        p_=PAR[n]
        if D[n] is None: D[n]=np.eye(3) if p_ is None else (pos(p_),D[p_])[1]
        r=TOG(J[n].astype(float))
        if n in('Hips','Root') or p_ is None: X[n]=r+(G1[n][:3,3]-G0[n][:3,3] if n in G1 else 0)
        else: X[n]=pos(p_)+D[p_]@(r-TOG(J[p_].astype(float)))
        return X[n]
    for n in names: pos(n)
    for n in names:
        if n=='Prop_staff': D[n]=np.eye(3)                          # the game's grip keeps the staff upright in the fist
    return np.array([D[n] for n in names]),np.array([X[n] for n in names])
pieces=[(k,low[k][0],low[k][1],vnormals(*low[k]),W[k],None) for k in low]+([('cloth',cloth['v'].astype(F),cloth['f'],cloth['n'],cloth['w'],cloth['uv'])] if CLOTH else [])
off=np.cumsum([0]+[len(p[1]) for p in pieces]); RV=np.concatenate([p[1] for p in pieces]).astype(float); RN=np.concatenate([p[3] for p in pieces]).astype(float); FA=np.concatenate([p[2]+o for p,o in zip(pieces,off)]); WT=np.concatenate([p[4] for p in pieces]).astype(float); PI=np.repeat(np.arange(len(pieces)),[len(p[2]) for p in pieces]); UV_=np.concatenate([p[5] if p[5] is not None else np.zeros((len(p[1]),2)) for p in pieces])
WT/=WT.sum(1,keepdims=True); print('tris',{p[0]:len(p[2]) for p in pieces})
if CLOTH:
    TS=1024; Hh=int(FOOT*TS); X_,Y_=np.meshgrid((np.arange(TS)+.5)/TS,(np.arange(Hh)+.5)/Hh); q3=lambda a,b,z=0.:np.stack([X_*a,Y_*b,X_*0+z],-1).reshape(-1,3).astype(F); N_n=lambda a,b,z,o:noise(q3(a,b,z),1.,z,o).reshape(Hh,TS); CA,_,CAL,CH_=foe.paint_cloth(X_,Y_,N_n)
B=ctypes.CDLL(KIT+'/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p; ims=[]; RP=TOG(np.array([J[n] for n in names]).astype(float))
for sh in SHOTS.split(','):
    cl,t,vw=sh.split(':')[:3]; zoom=float(sh.split(':')[3]) if sh.count(':')>2 else 1.; Rm,Xm=matrices(cl,float(t)) if cl!='rest' else (np.repeat(np.eye(3)[None],len(names),0),RP); VG=TOG(RV); MB=np.einsum('vb,bij->vij',WT,Rm); PV=np.einsum('vij,vj->vi',MB,VG)+WT@(Xm-np.einsum('bij,bj->bi',Rm,RP)); PV=FROMG(PV); lo_=PV.min(0); hi_=PV.max(0)
    TR=np.ascontiguousarray(PV[FA].reshape(-1,9),F); own_=np.zeros(len(TR),np.int32); bb=ctypes.c_void_p(B.bvh_new(P_(TR),I_(own_),ctypes.c_long(len(TR))))
    def hit(o,d,tm):
        n=len(o); o=np.ascontiguousarray(o,F); d=np.ascontiguousarray(d,F); tm=np.full(n,tm,F); sk_=np.full(n,-1,np.int32); t_=np.empty(n,F); tri=np.empty(n,np.int32); fc=np.empty(n,F); nr=np.empty((n,3),F); B.bvh_hit(bb,P_(o),P_(d),P_(tm),I_(sk_),ctypes.c_long(n),P_(t_),I_(tri),P_(fc),P_(nr)); return t_,tri,fc
    def bary(p,tri):
        a,b,c=(PV[FA[tri,i]] for i in range(3)); e0,e1,e2=b-a,c-a,p-a; d00=(e0*e0).sum(1); d01=(e0*e1).sum(1); d11=(e1*e1).sum(1); d20=(e2*e0).sum(1); d21=(e2*e1).sum(1); dn=d00*d11-d01*d01+1e-18; v_=(d11*d20-d01*d21)/dn; w_=(d00*d21-d01*d20)/dn; return np.stack([1-v_-w_,v_,w_],1).clip(0,1)
    def solid(o,d,tm):                      # nearest hit that alpha and back faces do not let through
        o=o.astype(F).copy(); T=np.zeros(len(o),F); res=np.full(len(o),-1,np.int32); act=np.arange(len(o))
        for _ in range(7):
            t_,tri,fc=hit(o[act],d[act],tm); ok=tri>=0; act=act[ok]; t_,tri,fc=t_[ok],tri[ok],fc[ok]
            if not len(act): break
            p_=o[act]+d[act]*t_[:,None]; cth=(PI[tri]==len(pieces)-1) if CLOTH else np.zeros(len(tri),bool); thru=(~cth)&(fc<0)
            if cth.any(): bc_=bary(p_[cth],tri[cth]); uv=(UV_[FA[tri[cth]]]*bc_[...,None]).sum(1); iy=((uv[:,1]-(1-FOOT))/FOOT*Hh).clip(0,Hh-1).astype(int); ix_=(uv[:,0]*TS).clip(0,TS-1).astype(int); thru[cth]=CAL[iy,ix_]<.5
            T[act]+=t_; res[act[~thru]]=tri[~thru]; o[act]=p_+d[act]*2e-4; act=act[thru]
            if not len(act): break
        return T,res
    h=1.72; look=A((0,0,h*.5)); dist=h*1.75+.5; dv=dict(f=(-.62,.32,-1.),s=(-1.,.18,.08),b=(.55,.25,1.),t=(-.5,1.,-.7),p=(-.55,.10,-1.),q=(.75,.12,-1.))[vw]; dv=A((-dv[0],dv[2],dv[1]),float)          # the studio turns the foe round (rotation.y = PI)
    if vw in'pq': look=FROMG(Xm[names.index('Head')])+A((0,0,.04)); dist=h*.62
    dv/=np.linalg.norm(dv); eye=look+dv*dist*zoom; H_=int(WID*1.25); fw=-dv; r_=np.cross(fw,(0,0,1)); r_/=np.linalg.norm(r_); u_=np.cross(r_,fw); tn=np.tan(np.radians(19)); X,Y=np.meshgrid((np.arange(WID)+.5-WID/2)/(H_/2)*tn,-(np.arange(H_)+.5-H_/2)/(H_/2)*tn); D_=(fw+X[...,None]*r_+Y[...,None]*u_).reshape(-1,3); D_/=np.linalg.norm(D_,axis=1,keepdims=True); O_c=np.broadcast_to(eye,D_.shape); T,tri=solid(O_c,D_.astype(F),50.); im=np.zeros((len(D_),3),F); im[:]=(.020,.030,.055)
    fl=(D_[:,2]<-1e-3); tf=-eye[2]/np.where(fl,D_[:,2],-1); fl&=(tri<0); im[fl]=(.045,.050,.075); h_=np.where(tri>=0)[0]; tri_=tri[h_]; p=(O_c[h_]+D_[h_]*T[h_,None]); bc=bary(p,tri_); rest=(RV[FA[tri_]]*bc[...,None]).sum(1).astype(F); n0=(RN[FA[tri_]]*bc[...,None]).sum(1); n0/=np.linalg.norm(n0,axis=1,keepdims=True)+1e-9; Mb=(MB[FA[tri_]]*bc[...,None,None]).sum(1); alb=np.zeros((len(p),3),F); rg_=np.full(len(p),.8,F); emi=np.zeros((len(p),3),F); N=n0.copy()
    for pi,pp in enumerate(pieces):
        s_=PI[tri_]==pi
        if not s_.any(): continue
        if pp[5] is None:
            pc=PC[pi]; q=rest[s_].copy()
            for _ in range(4): q=(q-pc.f.grad(q,.001)*np.clip(pc.f.pts(q),-.01,.01)[:,None]).astype(F)
            g=pc.f.grad(q,.0008); g=np.where((g*n0[s_]).sum(1,keepdims=True)<.05,n0[s_],g).astype(F); _,m=pc.f.pts(q,mat=True); w=wts(m); hh,mp=height(pc,q,w); ta=np.cross(g,(.31,.5,.81)); ta/=np.linalg.norm(ta,axis=1,keepdims=True)+1e-9; tb=np.cross(g,ta); ep=.0007; ha,_=height(pc,(q+ta*ep).astype(F),w); hb,_=height(pc,(q+tb*ep).astype(F),w); N[s_]=g-ta*np.clip((ha-hh)/ep,-1.4,1.4)[:,None]*.9-tb*np.clip((hb-hh)/ep,-1.4,1.4)[:,None]*.9; oc=np.zeros(len(q),F)
            for ds,wt in((.0018,.28),(.005,.34),(.012,.38)): oc+=wt*np.clip(pc.f.pts((q+g*ds).astype(F))/ds,0,1)
            oc=np.clip(oc*np.clip(1+hh*110,.35,1.05),0,1); a_,rr,e_=foe.paint(pc,q,mp,w,N[s_],oc*.6+.4*oc); alb[s_]=a_*(.35+.65*oc[:,None]); rg_[s_]=rr; emi[s_]=e_
        else:
            uv=(UV_[FA[tri_[s_]]]*bc[s_][...,None]).sum(1); iy=((uv[:,1]-(1-FOOT))/FOOT*Hh).clip(0,Hh-1).astype(int); ix_=(uv[:,0]*TS).clip(0,TS-1).astype(int); alb[s_]=CA[iy,ix_]; rg_[s_]=.92
    N=FROMG(np.einsum('vij,vj->vi',Mb,TOG(N))); N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9; cth=(PI[tri_]==len(pieces)-1) if CLOTH else np.zeros(len(tri_),bool); N[cth]*=np.sign(-(N[cth]*D_[h_][cth]).sum(1,keepdims=True)); L=np.zeros_like(alb); q=(p+N*.004).astype(F); vv=-D_[h_]
    ml=A((.45,.52,.68)); ml/=np.linalg.norm(ml); lam=A((1.7,-2.0,1.6))
    for ld,lc,dl in((np.broadcast_to(ml,q.shape),A((.45,.73,1.))*1.05*3.1,9.),(lam-q,A((1.,.62,.30))*2.2*2.2,None)):
        dd=np.linalg.norm(ld,axis=1); ld=(ld/dd[:,None]).astype(F); sh_=solid(q,ld,9.)[1]<0; at_=1. if dl else ((1-(dd/9.)**4).clip(0,1)**2/dd)[:,None]*1.; nl=np.clip((N*ld).sum(1),0,1); hv=ld+vv; hv/=np.linalg.norm(hv,axis=1,keepdims=True); sp=np.clip((N*hv).sum(1),0,1)**(2/np.maximum(rg_,.15)**4)*.05/np.maximum(rg_,.2)**2; L+=((alb/np.pi*nl[:,None]+(sp*nl)[:,None])*(sh_[:,None]*lc)*at_).astype(F)
    aor=np.zeros(len(q),F); rg=np.random.default_rng(0)
    for i in range(6): v_=rg.normal(size=(len(q),3)); v_/=np.linalg.norm(v_,axis=1,keepdims=True); v_=v_+N; v_/=np.linalg.norm(v_,axis=1,keepdims=True)+1e-6; aor+=(hit(q,v_,.4)[1]<0)/6
    im[h_]=L+alb*A((.3,.42,.7))*.35*aor[:,None]+emi*1.6; im=im*1.2; im=np.clip((im*(6.2*im+.5))/(im*(6.2*im+1.7)+.06),0,1); im=im.reshape(H_,WID,3); ims.append((im[:,:,::-1]*255).astype(np.uint8)); print(sh,round(time.time()-t00,1),'s',flush=True)
n=min(4,len(ims)); rows=[np.hstack(ims[i:i+n]+[np.zeros_like(ims[0])]*(n-len(ims[i:i+n]))) for i in range(0,len(ims),n)]; cv2.imwrite(OUT,np.vstack(rows),[1,91]); print('wrote',OUT)
