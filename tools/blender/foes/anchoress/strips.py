"""parts laid on as tubes: chain links, hair, roots, grass. One strip at the foot of the atlas paints them (x: iron 0-.24, hair .26-.52, root .54-.76, grass .78-1)."""
from foe import *; from wts import *; from scipy.spatial import cKDTree
RG=dict(iron=(.004,.236),hair=(.264,.516),root=(.544,.756),grass=(.784,.996)); CO=dict(iron=(.055,.045,.042),hair=(.30,.28,.26),root=(.09,.06,.045),grass=(.10,.12,.05))
class G:
    def __init__(s): s.v=[];s.f=[];s.uv=[];s.w=[];s.n=[];s.c=[];s.k=0;s.count={}
    def tube(s,pts,r,sides,kind,w,flat=1.,ref=None,closed=False,rng=None):
        pts=A(pts,float); n=len(pts); T=(np.roll(pts,-1,0)-np.roll(pts,1,0)) if closed else np.gradient(pts,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-9; u=np.cross(T,ref if ref is not None else (.31,.52,.8)); u/=np.linalg.norm(u,axis=1,keepdims=True)+1e-9; v=np.cross(T,u); a=np.arange(sides+1)/sides*2*np.pi; r=np.broadcast_to(r,n)
        N=u[:,None]*np.cos(a)[None,:,None]+v[:,None]*np.sin(a)[None,:,None]*flat; V_=pts[:,None]+N*r[:,None,None]; N/=np.linalg.norm(N,axis=2,keepdims=True); w=np.broadcast_to(w,(n,NB)); m=n
        if closed: V_=np.concatenate([V_,V_[:1]]); N=np.concatenate([N,N[:1]]); w=np.concatenate([w,w[:1]]); m=n+1
        lo,hi=RG[kind]; du=min({'iron':.055,'hair':.016,'root':.03,'grass':.02}[kind],hi-lo); u0=rng.uniform(lo,hi-du); l=1. if kind!='iron' else .5; v0=rng.uniform(0,1-l); uv=np.stack(np.broadcast_arrays(u0+a/(2*np.pi)*du,(v0+np.linspace(.02,.98,m)*l)[:,None]),-1)
        q=np.arange(m*(sides+1)).reshape(m,sides+1)+s.k; A0,B0,C0,D0=q[:-1,:-1],q[:-1,1:],q[1:,1:],q[1:,:-1]; f=np.concatenate([np.stack([A0,B0,C0],-1).reshape(-1,3),np.stack([A0,C0,D0],-1).reshape(-1,3)]); s.v.append(V_.reshape(-1,3)); s.n.append(N.reshape(-1,3)); s.uv.append(uv.reshape(-1,2)); s.f.append(f); s.w.append(np.repeat(w,sides+1,0)); s.c.append(np.tile(CO[kind],(q.size,1))); s.k+=q.size; s.count[kind]=s.count.get(kind,0)+len(f)
    def links(s,path,L,r,wf,rng,sides=4,seg=6,sag=0.,ref=(0,0,1.)):          # forged links along a path, each turned across the last
        p=A(path,float); d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]; pit=L-2.3*r; n=max(int(round(d[-1]/pit)),1); at=lambda x:np.stack([np.interp(x,d,p[:,i]) for i in range(3)],-1)
        for i in range(n):
            c0=at((i+.5)*d[-1]/n); t=nrm_(at(min((i+.5)*d[-1]/n+L*.4,d[-1]))-at(max((i+.5)*d[-1]/n-L*.4,0))); rf=ref(c0) if callable(ref) else A(ref,float); a=np.cross(t,rf); a=nrm_(a) if np.linalg.norm(a)>.05 else nrm_(np.cross(t,(1,.2,.1))); b=np.cross(t,a); ph=(np.pi/4 if i%2 else -np.pi/4)+rng.normal(0,.10); e=a*np.cos(ph)+b*np.sin(ph); h=np.linspace(0,2*np.pi,seg,endpoint=False)+np.pi/seg; W=L*.31*rng.uniform(.95,1.05); ll=L/2*rng.uniform(.98,1.03)
            q=[c0+t*np.sign(np.cos(x))*(ll-W)*min(1,abs(np.cos(x))*2.2)+t*np.cos(x)*(W-r)+e*np.sin(x)*(W-r) for x in h]; s.tube(q,r,sides,'iron',wf(c0),closed=True,ref=np.cross(t,e),rng=rng)
    def out(s): return dict(v=np.concatenate(s.v),n=np.concatenate(s.n),f=np.concatenate(s.f).astype(np.int32),uv=np.concatenate(s.uv),w=np.concatenate(s.w).astype(F),c=np.concatenate(s.c))
def strips(M):
    g=G(); rng=np.random.default_rng(55); near=lambda k:(lambda t,w:(lambda p:w[t.query(p)[1]]))(cKDTree(M[k][0]),M[k][1]); one=lambda b:W0(1,**{b:1.})[0]
    fr=Field(robep(),*PARTS['robe'][1:3]); fh=Field(habitp(),*PARTS['habit'][1:3]); fd=Field(headp(),*PARTS['head'][1:3]); fv=Field(veilp(),*PARTS['veil'][1:3])
    def on(fs,pts,off,push=True):                                             # out of the cloth, never into the air
        p=A(pts,F).copy()
        for _ in range(14):
            d=np.stack([f.pts(p) for f in fs],1); k=d.argmin(1); gr=np.stack([f.grad(p) for f in fs],1)[np.arange(len(p)),k]; p=(p+gr*np.clip(off-d.min(1),-.006 if not push else 0,.012)[:,None]).astype(F)
        return p
    # ---- harness: two chains over the shoulders to the ring, two from the ring round the waist to the rock
    wh=near('habit'); uc=one('UpperChest'); L,r=.040,.0052
    H=[crv([(-.165,.055,1.470),(-.140,-.020,1.468),(-.095,-.085,1.425),(-.045,-.130,1.345),(-.014,-.150,1.303)],50),crv([(.165,.055,1.470),(.142,-.022,1.466),(.100,-.085,1.420),(.050,-.130,1.340),(.014,-.150,1.303)],50),crv([(-.016,-.150,1.268),(-.062,-.125,1.200),(-.108,-.070,1.130),(-.125,.020,1.090),(-.105,.120,1.082)],50),crv([(.016,-.150,1.268),(.066,-.122,1.212),(.112,-.065,1.150),(.128,.030,1.112),(.120,.130,1.108)],50)]
    nout=lambda f:(lambda p:f.grad(p[None].astype(F),.01)[0])
    for i,h in enumerate(H):
        q=on([fh,fd,fv],h,.0085); q[0]=h[0]; q[-1]=h[-1]; q=crv(q[::7].tolist()+[q[-1]],60)
        g.links(q,L,r,lambda p:(uc if p[2]>1.33 or p[1]>.06 else wh(p)*.5+uc*.5),rng,ref=nout(fh))
    # ---- round the skirt: one caught up at her left, one slack, a tail with the eye torn out of the wall
    wr=near('robe'); a=np.linspace(HA,HA+2*np.pi,90); dz=lambda a:(a-HA+np.pi)%(2*np.pi)-np.pi
    q=on([fr],[rp(x,.945-.125*np.exp(-(dz(x)/.62)**2)+.012*np.sin(2*x),.012) for x in a],.0095); g.links(q,.044,.0060,wr,rng,ref=nout(fr))
    q=on([fr],[rp(x,.905-.095*np.exp(-(dz(x)/.75)**2)-.120*np.exp(-((dz(x)+2.0)/1.0)**2)+.01*np.sin(3*x),.014) for x in a],.0095); g.links(q,.044,.0060,wr,rng,ref=nout(fr))
    HP=rp(HA,HZ,.030); q=on([fr],[HP+V(.004*np.sin(t*5),.0-.020*t,-.40*t) for t in np.linspace(0,1,30)],.010); g.links(q,.044,.0060,wr,rng,ref=nout(fr)); e=q[-1]; g.tube([e+V(np.cos(x)*.020,0,-.018+np.sin(x)*.020) for x in np.linspace(0,2*np.pi,12,endpoint=False)],.0068,6,'iron',wr(e),closed=True,ref=(0,1,0),rng=rng); g.tube([e+V(0,0,-.036),e+V(.002,0,-.070),e+V(.012,.002,-.100)],[.0085,.0075,.0016],6,'iron',wr(e),rng=rng)
    # ---- the anchor's chain, plumb from the fist, and the slack from the shackle to it
    c0,c1,an=one('Prop_chain_0'),one('Prop_chain_1'),one('Prop_anchor'); X=J['Prop_chain_0']; X1=X+AX*.45+V(0,0,-.205); g.links([X+V(0,0,.050),X,X1],.046,.0062,lambda p:c0,rng,ref=(0,1,0)); g.links([X1,X+AX+V(0,0,-.400)],.046,.0062,lambda p:c1 if p[2]>.655 else an,rng,ref=(0,1,0))
    E0,H0=J['RightLowerArm'],J['RightHand']; f=nrm_(H0-E0); c=E0+f*np.linalg.norm(H0-E0)*.90; d=nrm_(V(0,0,-1)-f*(-f[2])); s0=c+d*.062; g.links(crv([s0,lerp(s0,X,.35)+V(-.004,0,-.060),lerp(s0,X,.75)+V(-.006,0,-.050),X+V(-.004,.004,-.016)],20),.034,.0046,lambda p:one('RightHand'),rng,ref=(0,1,.3))
    # ---- her hair, nine winters of it: out from under the veil, down over the breast; some of it has gone into the rock
    hd,nk=one('Head'),one('Neck'); cl={1:'Cloth_cloak_4_',-1:'Cloth_cloak_0_'}
    def hw(q,x):
        z=q[:,2]; w=np.zeros((len(q),NB),F); a=ss(1.50,1.56,z); b=(1-a)*ss(1.24,1.42,z); c=(1-a)*(1-ss(1.24,1.42,z)); w[:,ix['Head']]=a; w[:,ix['UpperChest']]=b+c*.45; w[:,ix[cl[x]+'1']]=c*.35; w[:,ix[cl[x]+'2']]=c*.20; return w
    def path(x,u,l,xe,n):
        q=crv([HT(x*(.061+.012*u),-.052+.024*u,.040-.026*rng.random()),HT(x*(.074+.010*u),-.058,-.030),V(x*(.078+.030*u),-.090,1.440),V(lerp(x*.09,xe,.7),-.125,1.440-l*.40),V(xe,-.120,1.440-l*.75),V(xe+rng.normal(0,.014),-.108,1.440-l)],n); s=np.linspace(0,1,n); q[:,0]+=np.sin(s*rng.uniform(7,11)+rng.uniform(0,6))*(.002+.010*s)*rng.uniform(.6,1.2); return q,s
    for x in (1,-1):                                                                       # locks, matted at the core, loose at the ends
        nl=6 if x<0 else 5
        for i in range(nl):
            u=(i+.5)/nl; q,s=path(x,u,rng.uniform(.26,.52)*(1.12 if x<0 else .82),x*(.048+.072*u+rng.normal(0,.006)),12); q[2:]=on([fh,fd,fv,fr],q[2:],.0095); w=hw(q,x); g.tube(q,.0058*rng.uniform(.8,1.2)*np.interp(s,[0,.2,.6,.9,1],[.7,1.,.8,.30,.04]),4,'hair',w,ref=(0,-1,.1),rng=rng)
            for j in range(3):
                ph=j*2.09+rng.uniform(-.4,.4); tw=rng.uniform(2.,5.)*rng.choice([-1,1]); rr=.0046+.0085*s**1.6*rng.uniform(.5,1.4); o=np.stack([np.cos(ph+tw*s)*rr,-np.abs(np.sin(ph+tw*s))*rr*.75,0*s],1); g.tube(q+o+np.outer(s**2,V(0,0,rng.uniform(-.05,.05))),rng.uniform(.0017,.0030)*np.interp(s,[0,.2,.7,1],[.8,1.,.7,.05]),3,'hair',w,rng=rng)
        for i in range(8): u=rng.random(); q,s=path(x,u,rng.uniform(.25,.62),x*(.045+.085*u),10); q[2:]=on([fh,fd,fv,fr],q[2:],.0065); g.tube(q,rng.uniform(.0009,.0016)*np.interp(s,[0,.7,1],[1,.9,.1]),3,'hair',hw(q,x),rng=rng)
    for a0,l in ((-1.985,.40),(-1.900,.31)):                                               # the cord's two ends, knotted
        s=np.linspace(0,1,17); q=on([fr],[rp(a0+.05*np.sin(z_*4+a0*9),1.020-l*z_,.010) for z_ in s],.0085); r=.0062+.0056*np.max([np.exp(-((s-c_)/.022)**2) for c_ in (.40,.68,.96)],0); r[-1]=.002; g.tube(q,r,6,'hair',wr(q),rng=rng)
    for x,y,z in ((-.205,.040,1.800),(-.200,.050,1.700),(-.170,.090,1.880),(.195,.095,1.690),(.150,.130,1.840),(-.10,.150,1.905),(-.19,.075,1.62),(.175,.120,1.60),(.06,.16,1.92),(-.215,.02,1.75),(.16,.14,1.76)):
        s0=1 if x>0 else -1; a0=HT(s0*.070,.030+.03*rng.random(),.020+.10*rng.random()); q=crv([a0,lerp(a0,V(x,y,z),.5)+V(0,0,-.030*rng.uniform(.3,1.4)),V(x,y,z)],9); u=np.linspace(0,1,9)[:,None]; g.tube(q,rng.uniform(.0014,.0030)*np.interp(u[:,0],[0,.6,1],[1,.8,1.2]),3,'hair',hd*(1-u)+uc*u,rng=rng)
    # ---- roots torn out with the rock, grass still growing on it
    cv=M['crag'][0]; 
    from foe import FLAMES
    cand=np.where((cv[:,1]>.12)&(cv[:,2]<1.45))[0]; low=cand[np.argsort(cv[cand,2]+rng.uniform(0,.25,len(cand)))[:len(cand)//4]]
    for i in rng.choice(low,34,replace=False):
        p=cv[i]; l=rng.uniform(.10,.36)*(1.4 if rng.random()<.2 else 1); q=[p+V(0,0,.015)]; d=nrm_(V(rng.normal(0,.5),rng.uniform(-.1,.6),-1.)); n=9
        for _ in range(n-1): d=nrm_(d+rng.normal(0,.22,3)+V(0,0,-.12)); q.append(q[-1]+d*l/(n-1))
        g.tube(q,rng.uniform(.0025,.0070)*np.interp(np.linspace(0,1,n),[0,.3,1],[1.2,.8,.12]),4,'root',uc,rng=rng)
        for _ in range(2): j=int(rng.integers(2,7)); e=nrm_(rng.normal(0,.6,3)+V(0,0,-.7)); g.tube([q[j],q[j]+e*.03,q[j]+e*.06+V(0,0,-.012)],[.0022,.0015,.0003],3,'root',uc,rng=rng)
    top=np.where((cv[:,2]>1.72)&(cv[:,1]>.10))[0]; cent=rng.choice(top,9,replace=False)
    for i in cent:
        for _ in range(int(rng.integers(6,12))): p=cv[i]+rng.normal(0,.010,3)*V(1,1,.3)-V(0,0,.008); d=nrm_(V(rng.normal(0,.55),rng.normal(.1,.5),1)); l=rng.uniform(.035,.095); g.tube([p,p+d*l*.55,p+d*l+V(d[0],d[1],-.6)*l*.35],[.0022,.0016,.0003],3,'grass',uc,rng=rng)
    print('strips',g.count); return g.out()
