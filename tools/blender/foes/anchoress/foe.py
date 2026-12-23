"""The Anchoress. They opened her cell in the cliff and she would not come out, so the cliff came with her: a starved woman in grey wool who carries the crag her cell was cut in on her back,
her bound face in its lit doorway, held to it by the chain she put on herself. Right fist: the stone anchor on its chain. Left: the caged lantern (the weak point)."""
import sys; from anatomy import *; import lib
NAME='anchoress'; F=np.float32; UC=J['UpperChest']; CR=np.cross
def nrm_(v): v=A(v,float); return v/(np.linalg.norm(v)+1e-12)
def rot(yaw=0,pitch=0,roll=0):
    cy,sy,cp,sp,cr,sr=np.cos(yaw),np.sin(yaw),np.cos(pitch),np.sin(pitch),np.cos(roll),np.sin(roll); return A([[cy,-sy,0],[sy,cy,0],[0,0,1]])@A([[1,0,0],[0,cp,-sp],[0,sp,cp]])@A([[cr,0,sr],[0,1,0],[-sr,0,cr]])
def _planes(p,c,h,N,D,r,k,mat,op,gid=0): i=len(lib.PLANES); lib.PLANES.extend([[*n,d] for n,d in zip(N,D)]); p.add(3,c,h,ra=r,k=k,mat=mat,op=op,yaw=len(N),gid=gid); p.p[-1][23]=i
def hewn(p,c,h,R=np.eye(3),rng=None,chip=.30,skew=.045,r=.004,k=.003,mat=1,op=0):      # a dressed block: six faces a little out of true, edges and corners knocked off
    h=A(h,float); N=[];D=[]; mn=h.min()
    for i in range(3):
        for s in (1,-1): e=np.zeros(3); e[i]=s; n=nrm_(e+rng.normal(0,skew,3)); N.append(n); D.append(h[i]*rng.uniform(.93,1.02))
    for i,j in ((0,1),(0,2),(1,2)):
        for s in (1,-1):
            for t in (1,-1): e=np.zeros(3); e[i]=s; e[j]=t; n=nrm_(e+rng.normal(0,.16,3)); N.append(n); D.append(np.abs(n)@h-mn*chip*min(rng.exponential(.55),1.7))
    for s in range(8): e=A([1 if s&1 else -1,1 if s&2 else -1,1 if s&4 else -1]); n=nrm_(e+rng.normal(0,.22,3)); N.append(n); D.append(np.abs(n)@h-mn*chip*(.3+min(rng.exponential(.8),2.4)))
    _planes(p,c,h,A(N)@R.T,D,r,k,mat,op)
def crag(p,c,h,R=np.eye(3),rng=None,n=15,lo=.74,r=.006,k=.010,mat=0,op=0):               # living rock: a broken polyhedron, two faces along the bed
    h=A(h,float); i=np.arange(n)+.5; ph=np.arccos(1-2*i/n); th=np.pi*(1+5**.5)*i; N=np.stack([np.cos(th)*np.sin(ph),np.sin(th)*np.sin(ph),np.cos(ph)],1)+rng.normal(0,.22,(n,3)); N/=np.linalg.norm(N,axis=1,keepdims=True); N=N@rot(rng.uniform(0,6)).T; D=np.linalg.norm(N*h,axis=1)*rng.uniform(lo,1.,n)
    N=np.r_[N,[nrm_(V(0,0,1)+rng.normal(0,.05,3)),nrm_(V(0,0,-1)+rng.normal(0,.05,3))]]; D=np.r_[D,h[2]*rng.uniform(.70,.92),h[2]*rng.uniform(.70,.92)]; _planes(p,c,h,N@R.T,D,r,k,mat,op)
def shard(p,x,y,ang,zb,zt,hw,t,rng,yaw=0.,pitch=0.,lam=3,k=.006,mat=0,zc=1.5):      # a blade of slate: laminae broken off at different heights, the tip snapped on the slant
    ax=rot(yaw,pitch,ang); y_=y
    for i in range(lam):
        j=i-(lam-1)/2; hw_=hw*1.18; top=zt-(zt-zc)*(0 if i==lam//2 else rng.uniform(.10,.42)); bot=zb+(zc-zb)*(0 if i==lam//2 else rng.uniform(.05,.40)); L=(top-bot)/2/np.cos(ang); m=(top+bot)/2; c=V(x,y_,zc)+ax@V(0,0,1)*(m-zc)/np.cos(ang)+ax@V(rng.uniform(-.22,.22)*hw_*(j!=0),j*t*1.45,0); w=hw_*(1 if j==0 else rng.uniform(.62,1.0)); th=t*.88
        s_=rng.choice([-1,1]); sl=rng.uniform(.18,.55); N=[(0,1,rng.normal(0,.03)),(0,-1,rng.normal(0,.03)),(1,rng.normal(0,.10),.10),(-1,rng.normal(0,.10),.10),(s_*sl,rng.normal(0,.12),1),(-s_*rng.uniform(1.2,2.2),rng.normal(0,.12),1),(rng.uniform(-.6,.6),0,-1),(rng.choice([-1,1])*rng.uniform(1.,2.),rng.normal(0,.1),-1)]; D=[th,th,w,w,None,None,L*.90,None]
        for u in (1,-1): N+=[(u,.9*rng.choice([-1,1]),rng.normal(0,.12)),(u*rng.uniform(1.5,4),rng.normal(0,.2),rng.choice([-1,1]))]; D+=[None,None]
        n_=[];d_=[]
        for q,d in zip(N,D):
            q=nrm_(q); n_.append(q)
            if d is not None: d_.append(d)
            elif abs(q[1])>.4: d_.append((abs(q)@V(w,th,0))*rng.uniform(.70,.92))
            elif q[2]>.3 and len(d_)<6: d_.append(q@V(np.sign(q[0])*w*(rng.uniform(-.05,.15) if abs(q[0])<.6 else rng.uniform(.45,.85)),0,L))
            elif q[2]<-.2 and len(d_)<9: d_.append(q@V(np.sign(q[0])*w*rng.uniform(-.1,.4),0,-L))
            else: d_.append((abs(q)@V(w,0,L))*rng.uniform(.72,.90))
        _planes(p,c,(w,th,L),A(n_)@ax.T,d_,.004,k,mat,0)
def strap(p,pts,r,nr,flat=4.,k=.004,mat=0,op=0):                                       # a flat band along points, nr = its face normals
    pts=A(pts,float); r=np.broadcast_to(r,len(pts)); nr=np.broadcast_to(A(nr,float),pts.shape); lib.Prims.G+=1; g=lib.Prims.G
    for i in range(len(pts)-1):
        n=nr[i]+nr[i+1]; d=pts[i+1]-pts[i]; n=nrm_(n-d*(n@d)/(d@d+1e-12)); p.add(4,pts[i],pts[i+1],ra=r[i],rb=r[i+1],k=k,mat=mat,op=op,gid=g,dir=d); p.p[-1][19:23]=[*n,flat]
def loft(p,a,b,ra,rb,k=.01,mat=0,op=0): p.add(5,a,b,ra=ra[0],rb=rb[0],k=k,mat=mat,op=op,dir=(0,0,-1)); p.p[-1][19:21]=[ra[1],rb[1]]
BED=rot(.30,.16,-.24)                                                                   # the tilt of the cliff's beds, all through the crag
FLAMES=[]                                                                               # where candles burn: the bake lights the stone from them
# ------------------------------------------------------------------ the crag: rock, dressed stone, mortar and wax, light, iron
ARC=dict(z=1.690,w=.148,c=.070,y=-.105)
def candle(p,x,y,z,h,r,rng,lit=True):
    p.chain([V(x,y,z-.02),V(x+rng.normal(0,.002),y,z+h*.6),V(x+rng.normal(0,.003),y,z+h)],[r*1.12,r,r*.92],k=.004,mat=2)
    for _ in range(4): a=rng.uniform(0,6.28); l=rng.uniform(.4,1.); o=V(np.cos(a),np.sin(a),0)*r*.93; p.chain([V(x,y,z+h-.002)+o,V(x,y,z+h*(1-l*.6))+o*1.10,V(x,y,z+h*(1-l))+o*1.14],[.0030,.0034,.0046],k=.004,mat=2)
    p.ell(V(x,y,z),(r*1.9,r*1.7,.006),k=.010,mat=2)
    if lit: p.ell(V(x,y,z+h+.014),(.0062,.0062,.0150),k=.002,mat=EMBER); p.ell(V(x+.001,y,z+h+.028),(.0032,.0032,.012),k=.006,mat=EMBER); FLAMES.append((x,y,z+h+.014))
def cragp():
    rng=np.random.default_rng(41); p=LP(); p.cur='UpperChest'; FLAMES.clear(); B0=BED
    for q in (dict(x=-.095,y=.255,ang=-.13,zb=.98,zt=2.30,hw=.135,t=.040),dict(x=.055,y=.235,ang=.07,zb=.90,zt=2.10,hw=.140,t=.042),dict(x=-.190,y=.195,ang=-.34,zb=1.16,zt=2.12,hw=.095,t=.036,yaw=.30),dict(x=.185,y=.215,ang=.33,zb=1.10,zt=1.93,hw=.110,t=.038,yaw=-.30),
              dict(x=-.270,y=.130,ang=-.55,zb=1.32,zt=1.83,hw=.070,t=.034,yaw=.65),dict(x=.265,y=.150,ang=.60,zb=1.30,zt=1.74,hw=.075,t=.034,yaw=-.60),dict(x=.010,y=.320,ang=.02,zb=1.10,zt=1.86,hw=.150,t=.036),dict(x=-.110,y=.330,ang=-.22,zb=1.18,zt=1.62,hw=.100,t=.030),
              dict(x=.030,y=.290,ang=.16,zb=.74,zt=1.30,hw=.080,t=.036),dict(x=-.120,y=.240,ang=.10,zb=.86,zt=1.45,hw=.085,t=.036,yaw=.2),dict(x=-.060,y=.080,ang=-.20,zb=1.80,zt=2.20,hw=.120,t=.040,pitch=.20),dict(x=-.165,y=.060,ang=-.42,zb=1.72,zt=2.06,hw=.070,t=.034,yaw=.45,pitch=.10),dict(x=.055,y=.110,ang=.20,zb=1.80,zt=2.06,hw=.085,t=.036,pitch=.12)): shard(p,rng=rng,**q)
    base=Field(p,(-.60,-.35,.66),(.60,.60,2.42),marg=.06)                                 # rubble wedged where the blades meet
    for i in range(64):
        c=V(rng.uniform(-.34,.36),rng.uniform(.02,.42),rng.uniform(.95,1.95)); q=c[None].astype(F)
        for _ in range(8): q=(q-base.grad(q)*np.clip(base.pts(q),-.05,.05)[:,None]).astype(F)
        if abs(float(base.pts(q)[0]))>.02: continue
        s=rng.choice([.030,.044,.062],p=[.35,.40,.25]); crag(p,q[0]-base.grad(q)[0]*s*rng.uniform(.35,.70),(s*rng.uniform(.9,1.4),s*rng.uniform(.7,1.),s*rng.uniform(.8,1.5)),rot(rng.uniform(-.6,.6),rng.normal(0,.2),rng.normal(0,.5)),rng,13,.74,k=.006)
    crag(p,(.215,.120,1.600),(.090,.110,.085),rot(.3),rng,17,.84,k=.012); crag(p,(-.10,.13,2.0),(.10,.09,.11),rot(.3),rng,17,.84,k=.012); crag(p,(-.225,.120,1.60),(.070,.100,.140),rot(.3),rng,17,.84,k=.012)
    # what she lived in: the hollow for her head, for her back, and for the arms to swing
    p.ell((0,-.060,1.690),(.146,.225,.200),k=.020,mat=1,op=1); p.ell((0,-.140,1.800),(.092,.280,.112),k=.030,mat=1,op=1); loft(p,(0,-.10,.86),(0,-.10,1.56),(.170,.205),(.185,.215),k=.030,mat=0,op=1)
    for a,b,r in (((.15,-.05,1.385),(.40,-.05,1.63),.070),((.15,-.05,1.38),(.35,-.06,1.16),.072),((-.15,-.05,1.385),(-.40,-.12,1.58),.070),((-.15,-.05,1.38),(-.35,-.06,1.16),.072)): p.cone(a,b,r,r+.008,k=.020,op=1)
    p.ell((.205,-.12,1.86),(.125,.180,.170),k=.020,mat=0,op=1)                             # her left side of the doorway is broken out
    # the doorway: dressed stones of a pointed arch, whole on her right, two left hanging at the crown on her left
    a=ARC; Rr=a['w']+a['c']; ap=np.arccos(a['c']/Rr); th=.076
    def vous(sd,t0,t1,dy=0.,dr=0.,tw=0.,dp=.062):
        t=(t0+t1)/2; u=V(-np.cos(t),0,np.sin(t)); q=V(a['c'],a['y']+dy,a['z'])+u*(Rr+th/2+dr); R_=np.stack([u,V(0,1,0),CR(u,V(0,1,0))],1)@rot(0,tw,rng.normal(0,.02)); s=V(sd,1,1); hewn(p,q*s*V(-1,1,1) if sd<0 else q*V(1,1,1),(th/2,dp,(t1-t0)*(Rr+th/2)/2*.965),(R_ if sd>0 else np.diag([-1,1,1])@R_@np.diag([1,1,-1])),rng,.34,mat=1)
    T=np.array([0,.21,.44,.63,.86,1.06])/1.06*ap
    for i in range(5): vous(1,T[i],T[i+1],rng.normal(0,.006),rng.normal(0,.003),rng.normal(0,.03),.062+rng.uniform(-.006,.008))
    vous(-1,ap*.80,ap*.985,.004,.002,.05); vous(-1,ap*.56,ap*.785,-.006,-.004,.07,.058); vous(-1,ap*.335,ap*.545,-.016,.006,.16,.055)
    x0=-(a['w']+th/2)
    for z,h,w,d in ((1.646,.040,.043,.066),(1.560,.040,.040,.060)): hewn(p,(x0+rng.normal(0,.004),a['y']+.030+rng.normal(0,.006),z),(w,d,h),rot(rng.normal(0,.05),0,rng.normal(0,.03)),rng,.34,mat=1)
    for x,y,z,h in ((.205,.060,1.640,(.052,.055,.034)),(.178,.105,1.712,(.042,.050,.032)),(.232,.120,1.705,(.040,.046,.030)),(-.215,.020,1.735,(.036,.060,.040)),(-.205,.030,1.830,(.034,.055,.042))): hewn(p,(x,y,z),h,rot(rng.normal(0,.12),rng.normal(0,.04),rng.normal(0,.05)),rng,.42,mat=1)
    for x,y,z,h in ((-.285,.045,1.815,(.046,.056,.033)),(-.262,.035,1.888,(.054,.058,.034)),(-.176,.030,1.950,(.050,.056,.032)),(-.283,.050,1.957,(.045,.052,.030)),(-.200,.040,2.020,(.058,.054,.033)),(-.082,.030,2.012,(.052,.056,.030)),(-.140,.045,2.086,(.050,.050,.031)),(.028,.040,2.018,(.050,.054,.031)),(-.245,.055,2.086,(.040,.046,.030))): hewn(p,(x+rng.normal(0,.003),y+rng.normal(0,.007),z),h,rot(rng.normal(0,.05),rng.normal(0,.03),rng.normal(0,.035)),rng,.36,mat=1)      # what is left of the cell's front wall, in courses
    t=np.linspace(.02,ap*1.0,15); m=np.stack([a['c']-np.cos(t)*(Rr+th+.004),np.full(15,a['y']-.052),a['z']+np.sin(t)*(Rr+th+.004)],1); p.chain(m,np.full(15,.0115),k=.006,mat=1); p.chain(m+V(0,.016,.0)+(m-V(a['c'],0,a['z']))*V(.05,0,.05),np.full(15,.009),k=.006,mat=1); p.ell(m[0]+V(-.002,-.004,-.012),(.018,.020,.020),k=.008,mat=1)                 # the drip mould and its stop
    for i in range(5):                                                                    # lime mortar squeezed out of the joints
        tt=T[i+1] if i<4 else ap*.99; u=V(-np.cos(tt),0,np.sin(tt)); q=V(a['c'],a['y'],a['z'])+u*Rr; p.chain([q+u*.004+V(0,-.052,0),q+u*.030+V(0,-.057,0),q+u*.066+V(0,-.052,0)],[.007,.0055,.006],k=.007,mat=2)
    # the squint in the back, barred, a candle's light behind it
    SQ=V(.015,.335,1.565); fw=V(0,1,0)
    p.chain([SQ+V(0,.12,-.085),SQ+V(0,.12,.085)],[.030,.030],k=.008,mat=1,op=1); p.chain([SQ+V(0,.02,-.085),SQ+V(0,.02,.075),SQ+V(0,.02,.095)],[.026,.026,.012],k=.006,mat=3,op=1); p.chain([SQ+V(0,.075,-.10),SQ+V(0,.075,.09)],[.034,.030],k=.012,mat=1,op=1)
    for x,z,h in ((-.060,-.075,(.032,.040,.036)),(-.058,.005,(.029,.042,.040)),(-.056,.080,(.030,.040,.032)),(.062,-.082,(.034,.040,.030)),(.058,-.012,(.029,.043,.036)),(.060,.066,(.031,.040,.038)),(.002,.140,(.062,.044,.028)),(.0,-.140,(.078,.050,.026))): hewn(p,SQ+V(x,.075,z),h,rot(rng.normal(0,.05),rng.normal(0,.03),rng.normal(0,.03)),rng,.36,mat=1)
    p.chain([SQ+V(0,.082,-.125),SQ+V(0,.080,.12)],[.0058,.0058],k=.002,mat=4); [p.chain([SQ+V(-.045,.082,z),SQ+V(.045,.082,z+rng.normal(0,.004))],[.0050,.0050],k=.002,mat=4) for z in (-.055,.005,.062)]
    # candles: on the broken sill by her left cheek, two behind her head on her right
    for x,y,h,r in ((.200,.030,.052,.0135),(.231,.062,.030,.0150),(.178,.066,.080,.0125),(.214,.092,.020,.012)): candle(p,x,y,1.678,h,r,rng)
    candle(p,-.108,.070,1.585,.050,.012,rng); candle(p,.105,.080,1.590,.034,.013,rng)
    for x,y,z in ((-.165,.075,1.475),(.165,.075,1.475),(-.105,.140,1.085),(.120,.150,1.110)):       # iron eyes let into the rock: the harness hangs from them
        s=1 if x>0 else -1; p.cone((x,y+.05,z),(x,y,z),.0085,.0075,k=.004,mat=4); p.tor((x,y-.012,z),(1,0,0),.0145,.0052,k=.003,mat=4)
    return p
# ------------------------------------------------------------------ the habit: undyed wool, lime at the hem
RC=[(1.055,.112,.092,.004),(.97,.146,.114,.004),(.88,.158,.126,.006),(.70,.180,.146,.012),(.48,.205,.176,.024),(.26,.236,.214,.044),(.09,.272,.258,.066),(.012,.292,.284,.078)]     # z, x radius, y radius, y of the middle: it drags behind
def ring(z): R=A(RC)[::-1]; return [float(np.interp(z,R[:,0],R[:,i])) for i in (1,2,3)]
def rp(a,z,o=0.): rx,ry,yc=ring(z); return V(np.cos(a)*(rx+o),yc+np.sin(a)*(ry+o),z)
HA=-.86; HZ=.800                                                                          # where the chain has caught the skirt up: front, on her left
def robep():
    rng=np.random.default_rng(17); p=LP(); p.cur='Hips'
    for a,b in zip(RC[:-1],RC[1:]): loft(p,(0,b[3],b[0]-.004),(0,a[3],a[0]+.004),(b[1]-.018,b[2]-.018),(a[1]-.010,a[2]-.010),k=.020)
    an=[-2.86,-2.40,-2.18,-1.80,-1.36,.06,.40,.98,1.30,1.86,2.42,2.70]                    # the big folds stand in clusters, none on the caught side
    for i,a0 in enumerate(an):
        z=np.linspace(1.03,.006,13); w=rng.normal(0,.035,13).cumsum(); w-=w[0]; big=rng.uniform(.70,1.40); kick=rng.choice([-1,1])*rng.uniform(.03,.10)
        q=[rp(a0+w[j]*(1.05-zz)*.9+kick*max(.16-zz,0)/.16,zz,-.014+.016*max(.14-zz,0)/.14) for j,zz in enumerate(z)]; p.chain(q,(.0070+.0290*((1.05-z)/1.05)**.8)*big,k=.022)
        o=rng.choice([-1,1])*rng.uniform(.14,.20); q=[rp(a0+o+w[j]*(1.05-zz)*.9,zz,.010) for j,zz in enumerate(z)]; p.chain(q[1:],np.interp(np.linspace(0,1,12),[0,.35,1],[.003,.011,.019]),k=.020,mat=-1,op=1)
    for i in range(15):                                                                    # small folds between, that start and die where they like
        a0=rng.uniform(-np.pi,np.pi); z0=rng.uniform(.35,1.00); l=rng.uniform(.22,.55); z=np.linspace(z0,max(z0-l,.02),7); d=rng.normal(0,.26); p.chain([rp(a0+d*(z0-zz),zz,-.005) for zz in z],np.array([.25,.7,1,1,.95,.7,.3])*rng.uniform(.008,.015),k=.016)
    HP=rp(HA,HZ,.012)
    for e,r,b_ in ((.15,.016,1.2),(-.19,.019,1.2),(.37,.014,1.3),(-.41,.015,1.3),(.62,.024,1.5),(.86,.019,1.7),(1.10,.022,1.9),(1.38,.015,2.2),(-.66,.024,1.5),(-.90,.018,1.7),(-1.16,.021,2.0),(-1.42,.014,2.2)):     # tied back like a curtain: the folds leave the catch together and fall past the opening
        t=np.linspace(0,1,12); a=HA+e*t**(1/b_)+rng.normal(0,.012,12); z=HZ-(HZ-.012)*t**1.15; p.chain([rp(a_,z_,.002+.010*np.sin(t_*np.pi)) for a_,z_,t_ in zip(a,z,t)],r*np.interp(t,[0,.12,.5,1],[.42,.62,.95,1.25]),k=.013); a+=np.sign(e)*.115*t; p.chain([rp(a_,z_,.016) for a_,z_ in zip(a[2:],z[2:])],np.interp(t[2:],[.1,.5,1],[.003,.011,.018]),k=.013,mat=-1,op=1)
    for i in range(6): a=rng.uniform(0,6.28); p.chain([HP,HP+V(np.cos(a)*.010,-.006,np.sin(a)*.012),HP+V(np.cos(a)*.034,.004,np.sin(a)*.036)],[.012,.013,.006],k=.008)          # the bunch in the link
    for i in range(18):                                                                    # where it breaks on the ground: heaped, stiff with lime
        a=rng.uniform(.0,2*np.pi)-.35; l=rng.uniform(.10,.30); t=np.linspace(-l,l,6); s=rng.uniform(-.006,.026); p.chain([rp(a+u,.022+.020*np.cos(u/l*1.4),s) for u in t],np.array([.5,1,1.15,1.1,.9,.4])*rng.uniform(.011,.021),k=.016)
    for a,b in zip(RC[3:-1],RC[4:]): loft(p,(0,b[3],b[0]-.05),(0,a[3],a[0]+.001),(b[1]-.032,b[2]-.032),(a[1]-.030,a[2]-.030),k=.010,mat=-1,op=1)       # hollow: her feet stand in it
    p.chain([V(-.22,-.225,-.035),V(-.06,-.262,-.030),V(.10,-.262,-.020),V(.25,-.215,-.030)],[.050,.078,.086,.050],k=.012,mat=-1,op=1)                      # worn away in front: her toes stand out of it
    for a0,h,w in ((-1.98,.17,.013),(-1.22,.23,.016),(-.62,.13,.012),(-.12,.20,.014),(.70,.15,.013),(1.62,.24,.016),(2.18,.14,.012),(2.95,.21,.015),(-2.62,.16,.013)):      # torn where she trod on it
        d=rng.normal(0,.10); t=np.linspace(0,1,6); [p.chain([rp(a0+d*u_+.03*np.sin(u_*5+a0),-.03+(h+.03)*u_,of) for u_ in t],np.interp(t,[0,.3,1],[w*1.5,w,.0015]),k=.005,mat=-1,op=1) for of in (.004,-.016,-.034)]
    for q,r in (([V(-.24,-.20,-.03),V(-.235,-.18,.11)],[.040,.004]),([V(-.02,.40,-.03),V(-.01,.36,.16)],[.050,.004]),([V(-.29,.10,-.03),V(-.28,.10,.08)],[.034,.004])): p.chain(q,r,k=.008,mat=-1,op=1)
    return p
RING=V(0,-.146,1.285)
def habitp():
    rng=np.random.default_rng(23); p=LP(); w=.152; y0=-.012
    p.cur='Hips'; loft(p,(0,.004,.985),(0,.004,1.055),(.098,.080),(.104,.086),k=.012)
    for j,(z,ph) in enumerate(((1.0245,.3),(1.0385,1.7),(1.0520,3.1))): t=np.linspace(0,2*np.pi,29); p.chain([V(np.cos(b)*(.1225-.0015*j),.004+np.sin(b)*(.1010-.0010*j),z+.0035*np.sin(2*b+ph)-.010*max(-np.sin(b),0)) for b in t],np.full(29,.0074)+.0006*np.sin(t*23),k=.0025,mat=3)       # the cord, three times round
    p.ell(V(-.050,-.094,1.028),(.017,.013,.016),k=.004,mat=3)
    p.cur='Spine'; loft(p,(0,.004,1.062),(0,-.004,1.17),(.119,.098),(.116,.096),k=.030); p.cur='Chest'; loft(p,(0,-.004,1.16),(0,-.012,1.27),(.115,.096),(.132,.108),k=.030); p.cur='UpperChest'; p.ell((0,-.012,1.335),(.138,.110,.110),k=.040); p.ell((0,-.006,1.415),(.110,.080,.055),k=.045)
    p.cur='Neck'; p.cone((0,-.004,1.42),(0,-.016,1.475),.070,.058,k=.03)
    for x,sd in ((1,'Left'),(-1,'Right')):
        S0,E0,H0=J[sd+'UpperArm'],J[sd+'LowerArm'],J[sd+'Hand']; d=nrm_(E0-S0); L_=np.linalg.norm(E0-S0); f=nrm_(H0-E0)
        p.cur=sd+'Shoulder'; p.cone((x*.070,-.012,1.408),S0+V(-x*.006,0,.010),.046,.043,k=.040)
        p.cur=sd+'UpperArm'; p.chain([S0,S0+d*L_*.35,S0+d*L_*.7,E0],[.0455,.0420,.0415,.0450],k=.030)
        p.cur=sd+'LowerArm'; dn=V(0,0,-1); g=nrm_(dn-f*(dn@f)); q=[E0,E0+f*.045+g*.012,E0+f*.090+g*.030,E0+f*.128+g*.046]; p.chain(q,[.046,.050,.057,.064],k=.025)                         # the sleeve falls open below the elbow
        for i in range(7):                                                                  # folds running from the shoulder and the bent elbow
            a=rng.uniform(0,6.28); u=nrm_(CR(d,V(.2,.9,.1))); v=CR(d,u); o=lambda t,r:(u*np.cos(a+t)+v*np.sin(a+t))*r; p.cur=sd+'UpperArm'; p.chain([S0+d*.035+o(0,.036),S0+d*.11+o(.35,.037),S0+d*.18+o(.8,.034),E0+o(1.25,.036)],np.array([.6,1,1,.7])*rng.uniform(.007,.0115),k=.012)
        for i in range(4): t=-.050+.030*i; c=E0+(d*t if t<0 else f*t); ax=d if t<0 else f; a=np.linspace(-1.5,1.9,8)+rng.uniform(-.4,.4); u=nrm_(CR(ax,V(0,0,1))); v=CR(ax,u); p.cur=sd+('UpperArm' if t<0 else 'LowerArm'); p.chain([c+(u*np.cos(b)+v*np.sin(b))*.040+ax*.012*np.sin(b*2+i) for b in a],np.array([.4,.8,1,1.1,1,1,.7,.4])*.0085,k=.010)
        for i in range(8): a=i/8*6.28+rng.uniform(-.2,.2); u=nrm_(CR(f,V(0,0,1))); v=CR(f,u); o=u*np.cos(a)+v*np.sin(a); p.cur=sd+'LowerArm'; p.chain([E0+f*.02+o*.036,q[2]+o*.050,q[3]+f*.012+o*.0615],[.004,.0085,.0125],k=.012)
        p.chain([E0+f*.060+g*.022,q[3]+f*.05+g*.022],[.030,.060],k=.008,mat=-1,op=1)
        for i in range(5): a=rng.uniform(0,6.28); u=nrm_(CR(f,V(0,0,1))); v=CR(f,u); o=u*np.cos(a)+v*np.sin(a); p.chain([q[3]+f*.03+o*.066,q[3]+f*rng.uniform(-.018,.012)+o*.060],[.011,.002],k=.005,mat=-1,op=1)
    p.cur='UpperChest'
    for i in range(15):                                                                    # the wool pulled to the ring on her breast by the chain
        a=rng.uniform(-2.7,2.7); r1=rng.uniform(.09,.16); c=V(0,-.125,1.285); e=c+V(np.sin(a)*r1,.045*abs(np.sin(a)),np.cos(a)*r1*.95); m=lerp(c,e,.5)+V(0,-.010,0); z=lerp(c,e,.8)[2]; p.cur='UpperChest' if z>1.24 else 'Chest' if z>1.13 else 'Spine'; p.chain(crv([c+(e-c)*.10,m,e],6),np.array([.3,.8,1,1,.8,.4])*rng.uniform(.005,.0085),k=.015)
    p.cur='UpperChest'; p.tor(RING,(0,1,.12),.0235,.0064,k=.002,mat=4); L_=RING+V(0,-.004,-.070); hewn(p,L_,(.0265,.0115,.0250),np.eye(3),rng,.20,.02,r=.003,k=.002,mat=4); p.chain(crv([L_+V(-.017,0,.022),L_+V(-.017,0,.044),L_+V(0,0,.058),L_+V(.017,0,.044),L_+V(.017,0,.022)],11),np.full(11,.0052),k=.002,mat=4); p.ell(L_+V(0,-.013,-.002),(.0055,.006,.0055),k=.002,mat=4,op=1); p.cone(L_+V(0,-.013,-.004),L_+V(0,-.013,-.014),.0022,.0034,k=.001,mat=4,op=1); strap(p,[L_+V(-.027,-.0115,.014),L_+V(.027,-.0115,.014)],.004,(0,-1,0),3,k=.001,mat=4); strap(p,[L_+V(-.027,-.0115,-.018),L_+V(.027,-.0115,-.018)],.004,(0,-1,0),3,k=.001,mat=4)
    for i in range(9): a=rng.uniform(0,6.28); z=rng.uniform(1.03,1.13); p.cur='Spine'; p.chain([V(np.cos(b)*.111,.002+np.sin(b)*.091,z+.018*np.sin((b-a)*1.3+i)) for b in np.linspace(a,a+rng.uniform(.9,1.9),7)],np.array([.4,.8,1,1,.9,.7,.4])*rng.uniform(.006,.010),k=.011)
    return p
# ------------------------------------------------------------------ her face
HO=J['Head']+V(0,.004,.004); SC=.97; HT=lambda x,y,z:V(x,y,z)*SC+HO
def headp():
    rng=np.random.default_rng(5); p=LP(); LN=4; p.cur='Head'
    p.ell(HT(0,.020,.108),(.0860,.1040,.0900),k=.012,mat=LN); p.ell(HT(0,-.010,.030),(.0800,.0760,.0850),k=.030,mat=LN); p.cur='Neck'; p.chain([HT(0,.012,-.020),J['Neck']+V(0,.004,.030),J['Neck']+V(0,.002,-.020)],[.074,.066,.080],k=.030,mat=LN)
    p.cur='UpperChest'; p.ell((0,-.026,1.420),(.116,.090,.048),k=.030,mat=LN); p.ell((0,-.054,1.362),(.100,.072,.066),k=.030,mat=LN)
    for i in range(11):                                                                    # the wimple hangs in swags from ear to ear, under the chin and down to the breast
        u=i/10; z=lerp(1.545,1.345,u); dp=lerp(.030,.085,u)*rng.uniform(.8,1.15); w_=lerp(.070,.112,u); yb=lerp(-.060,-.092,u); th=np.linspace(-1.75,1.75,11)+rng.normal(0,.05); q=[V(np.sin(t)*w_,-.022+yb*max(np.cos(t),-.2)-.012*np.cos(t)*u,z+.030-dp*max(np.cos(t),0)**1.6+rng.normal(0,.0015)) for t in th]
        p.cur='Neck' if u<.35 else 'UpperChest'; p.chain(q,np.array([.4,.7,.9,1,1.05,1.1,1.05,1,.9,.7,.4])*rng.uniform(.0075,.0115),k=.0085,mat=LN)
    p.cur='UpperChest'; th=np.linspace(-1.7,1.7,15); p.chain([V(np.sin(t)*.118,-.026-.100*max(np.cos(t),-.2),1.372-.078*max(np.cos(t),0)**1.3+.006*np.sin(t*7)) for t in th],np.full(15,.0062),k=.007,mat=LN)
    p.cur='Head'
    for i in range(9): z=rng.uniform(.045,.165); a0=rng.uniform(.9,2.4)*rng.choice([-1,1]); r_=np.sqrt(max(1-((z-.108)/.092)**2,.05)); p.chain([HT(np.sin(a)*.087*r_,.020-np.cos(a)*.105*r_,z+.012*np.sin(a*2)) for a in np.linspace(a0,a0+rng.uniform(.5,1.1),6)],np.array([.4,.9,1,1,.8,.4])*rng.uniform(.0045,.0075),k=.009,mat=LN)
    for z0,sl,r0 in ((.104,.010,.0058),(.121,-.012,.0066),(.138,.008,.0050)):                     # the coif wound across the brow
        r_=np.sqrt(1-((z0-.108)/.092)**2)*(.965 if z0>.13 else 1.); p.chain([HT(np.sin(a)*.0868*r_,.020-np.cos(a)*.1048*r_,z0+sl*np.sin(a)) for a in np.linspace(-1.6,1.6,13)],np.array([.5,.8,1,1,1.05,1,.95,1,1,1.05,1,.8,.5])*r0,k=.005,mat=LN)
    p.ell(HT(0,-.130,.026),(.0585,.0980,.0720),k=.008,mat=LN,op=1)                         # the opening
    h=LP(); head(h,1.05,nose=.92,ears=0,eye=0,sc=SC,teeth=True,lips=.75,brow=.55,mouth=.62,seed=7)
    for r,l in zip(h.p,h.lab): p.p.append(r); p.lab.append(l)
    p.cur='Head'; hf=Field(h,(-.16,-.24,1.44),(.16,.16,1.80),marg=.05)
    def front(x,z):                                                                        # the skin's y straight ahead of (x,z)
        y=np.linspace(-.20,.02,220); d_=hf.pts(np.stack([np.full(220,x),y,np.full(220,z)],1)); i=np.argmax(d_<0) if (d_<0).any() else 219; return y[i]
    tt=np.linspace(0,2*np.pi,33); rim=[]
    for t in tt: x_,_,z_=HT(np.sin(t)*.0600,0,.024+np.cos(t)*(.0720 if np.cos(t)>0 else .0900)); rim.append(V(x_,min(front(x_*.94,z_),-.045)+.0005 if np.cos(t)>-.55 else -.052-.030*abs(np.cos(t)),z_))
    rim=A(rim); rim[:,1]=np.convolve(np.r_[rim[-4:-1,1],rim[:,1],rim[1:4,1]],np.ones(7)/7,'valid'); p.chain(rim,np.full(33,.0068)+rng.normal(0,.0007,33),k=.007,mat=LN); p.chain(rim*V(1.10,1,1)+V(0,.012,.006),np.full(33,.0075),k=.010,mat=LN)
    for x in (1,-1):                                                                       # what nine winters took: the cheek, the lines round the mouth, cords beneath the jaw
        p.chain([HT(x*.050,-.060,.012),HT(x*.047,-.062,-.012),HT(x*.040,-.066,-.030)],[.005,.011,.005],k=.014,mat=SKIN,op=1); p.chain(crv([HT(x*.019,-.0945,.006),HT(x*.0300,-.0850,-.012),HT(x*.0330,-.0740,-.036)],7),[.0012,.0020,.0024,.0024,.0020,.0016,.001],k=.004,mat=SKIN,op=1)
    p.chain([HT(-.030,-.088,.083),HT(-.012,-.098,.086),HT(.012,-.098,.085),HT(.030,-.088,.082)],[.001,.0016,.0016,.001],k=.003,mat=SKIN,op=1); p.chain([HT(-.026,-.087,.094),HT(0,-.096,.097),HT(.028,-.086,.093)],[.001,.0015,.001],k=.003,mat=SKIN,op=1)
    # the band over her eyes, wound twice, knotted behind on the left, its light coming through
    hull=[]; t=np.linspace(0,2*np.pi,33); cy_=HO[1]+.012*SC
    for a_ in t:
        u=V(np.sin(a_),-np.cos(a_),0); rr=np.linspace(.03,.16,200); best=0
        for dz in (.030,.040,.050,.060): c_=V(0,cy_,HO[2]+dz*SC); d_=hf.pts(c_+rr[:,None]*u); best=max(best,rr[np.where(d_<0)[0].max()] if (d_<0).any() else 0)
        hull.append(max(best,.090*SC*np.clip((-np.cos(a_-np.pi))*0+.2,0,1),1/np.sqrt((np.sin(a_)/.0835)**2+(np.cos(a_)/.108)**2)*SC if np.cos(a_)<.55 else 0))
    hull=A(hull); U_=np.stack([np.sin(t),-np.cos(t)],1); from scipy.spatial import ConvexHull; eq=ConvexHull((U_*hull[:,None])[:-1]).equations; pr=U_@eq[:,:2].T; hull=np.where(pr>1e-6,-eq[:,2]/np.where(pr>1e-6,pr,1),9.).min(1)
    hull=np.convolve(np.r_[hull[-3:-1],hull,hull[1:3]],[.1,.2,.4,.2,.1],'valid')
    for dz,w_,tl,off in ((.0480,.0225,.05,.0022),(.0370,.0150,-.10,.0050)):
        N_=[nrm_((np.sin(a_),-np.cos(a_),-.03)) for a_ in t]; pts=[V(0,cy_,HO[2]+dz*SC+tl*np.sin(a_)*.10+.014*max(-np.cos(a_),0)*-1+.016*max(-np.cos(a_),0)*2)+V(np.sin(a_),-np.cos(a_),0)*(r_+off) for a_,r_ in zip(t,hull)]; strap(p,pts,w_*SC*(1+.08*np.sin(t*5)),N_,6.5,k=.0035,mat=LN)
        for j in range(3): pp=[q_+V(0,0,rng.uniform(-.010,.010))+A(n_)*.0024 for q_,n_ in zip(pts,N_)]; i0=int(rng.integers(0,22)); p.chain(pp[i0:i0+10],np.array([.3,.7,1,1,1,1,1,.9,.6,.3])*.0024,k=.004,mat=LN)
    k0=HT(.050,.105,.055); p.ell(k0,(.016,.012,.014),k=.006,mat=LN)
    for dx,l in ((.012,.17),(-.006,.12)): q=crv([k0,k0+V(dx,.012,-.05),k0+V(dx*2,.004,-l)],7); strap(p,q,[.008,.011,.013,.014,.014,.013,.010],(.3,1,0),5,k=.004,mat=LN)
    return p
def veilp():
    rng=np.random.default_rng(12); p=LP(); p.cur='Head'; O=HT(0,.026,.108)
    p.ell(O,(.0970,.1140,.0985),k=.012); p.cur='Neck'; loft(p,(0,.018,1.500),(0,.006,1.665),(.112,.104),(.094,.104),k=.030); p.cur='UpperChest'; loft(p,(0,.020,1.400),(0,.018,1.510),(.158,.108),(.112,.104),k=.030); loft(p,(0,.034,1.285),(0,.022,1.41),(.150,.090),(.158,.108),k=.030)
    for i in range(12):                                                                    # its fall from the crown over the shoulders
        a=lerp(-2.45,2.45,i/11)+rng.normal(0,.09); s,c_=np.sin(a),np.cos(a); big=rng.uniform(.35,1.5); q=[O+V(s*.060,c_*.070,.074),O+V(s*.093,c_*.108,.018),V(s*.098,.016+c_*.106,1.585),V(s*.114,.018+c_*.106,1.500),V(s*.158,.020+c_*.112,1.402),V(s*.158,.034+c_*.096,1.300+rng.uniform(-.02,.03))]
        r=np.interp(np.linspace(0,1,11),[0,.3,.6,1],[.0035,.0065,.0100,.0145])*big
        for j,(b0,b1) in enumerate((('Head',(0,4)),('Neck',(3,7)),('UpperChest',(6,11)))): p.cur=b0; p.chain(crv(q,11)[b1[0]:b1[1]],r[b1[0]:b1[1]],k=.020)
    lo_,hi_=(-.24,-.24,1.22),(.24,.22,1.82); outer=Field(p,lo_,hi_,cs=.02); cut=LP(); cut.cur='Head'; cut.chain([V(0,-.165,1.20),V(0,-.160,1.36),V(0,-.150,1.50),V(0,-.144,1.60),V(0,-.150,1.640)],[.150,.128,.098,.088,.082],k=.006); cut=Field(cut,lo_,hi_,cs=.02)
    p.ell(O+V(0,-.004,-.004),(.0905,.1070,.0905),k=.004,mat=-1,op=1); loft(p,(0,.006,1.26),(0,.006,1.62),(.143,.091),(.080,.086),k=.010,mat=-1,op=1)
    p.chain([V(0,-.165,1.20),V(0,-.160,1.36),V(0,-.150,1.50),V(0,-.144,1.60),V(0,-.150,1.640)],[.150,.128,.098,.088,.082],k=.006,mat=-1,op=1)                 # open down the front
    for x in (1,-1):                                                                       # the front edge rolled
        q=crv([V(0,-.112,1.713),V(x*.050,-.108,1.692),V(x*.076,-.085,1.650),V(x*.085,-.072,1.600),V(x*.092,-.070,1.505),V(x*.120,-.078,1.410),V(x*.138,-.060,1.300)],15).astype(F)
        for _ in range(25):                                                               # the edge is where the opening meets the cloth
            for f_ in (outer,cut): st=f_.grad(q)*np.clip(f_.pts(q),-.012,.012)[:,None]; st[0,0]=0; q=(q-st).astype(F)
        q=q.astype(float); r=np.interp(np.linspace(0,1,15),[0,.5,1],[.0058,.0075,.0095])*rng.uniform(.9,1.1,15)
        for b0,(i,j) in (('Head',(0,8)),('Neck',(7,10)),('UpperChest',(9,15))): p.cur=b0; p.chain(q[i:j],r[i:j],k=.008)
    for i in range(7): a=rng.uniform(-2.2,2.2); p.chain([V(np.sin(a)*.165,.034+np.cos(a)*.105,1.262),V(np.sin(a)*.160,.034+np.cos(a)*.100,1.262+rng.uniform(.02,.07))],[.022,.003],k=.005,mat=-1,op=1)
    return p
# ------------------------------------------------------------------ arms and feet
def handp(side):
    x=1 if side=='Left' else -1; rng=np.random.default_rng(31+x); p=LP(); arm(p,side,.96,.72,claws=.0,curl=.35,fingers=1.10,rng=rng); keep=[(r,l) for r,l in zip(p.p,p.lab) if 'UpperArm' not in l]; p.p=[r for r,_ in keep]; p.lab=[l for _,l in keep]
    for n,L in (('Index',.017),('Middle',.021),('Ring',.015),('Little',.012),('Thumb',.015)):                   # nails grown long and broken on the stone
        a,b=J[side+n+('Intermediate' if n!='Thumb' else 'Proximal')],J[side+n+'Distal']; u=nrm_(b-a); p.cur=side+n+'Distal'; pal=nrm_(CR(J[side+'MiddleProximal']-J[side+'Hand'],J[side+'IndexProximal']-J[side+'LittleProximal'])); pal*=-1 if pal@V(-x,0,-1)<0 else 1; e=b+u*.0215+pal*.004; l=L*rng.uniform(.5,1.3); p.chain([e-u*.010-pal*.0035,e+u*l*.5-pal*.0025,e+u*l+pal*l*.25],[.0052,.0046,.0026],k=.0018,mat=BONE)
    E0,H0=J[side+'LowerArm'],J[side+'Hand']; f=nrm_(H0-E0); L_=np.linalg.norm(H0-E0); u=nrm_(CR(f,V(0,0,1))); v=CR(f,u); p.cur=side+'LowerArm'
    if side=='Left':                                                                       # linen wound to the knuckles of the lantern hand
        t=np.linspace(0,7.2*np.pi,70); s=np.linspace(.52,.985,70)*L_; r_=np.interp(s/L_,[.5,.8,1.],[.0225,.0185,.0205]); q=[E0+f*s_+(u*np.cos(a)+v*np.sin(a))*rr for s_,a,rr in zip(s,t,r_)]; N_=[u*np.cos(a)+v*np.sin(a) for a in t]; strap(p,q,.0125+rng.normal(0,.001,70),N_,5.,k=.003,mat=4)
    else:                                                                                  # the shackle she closed on the anchor hand
        c=E0+f*L_*.90; strap(p,[c+(u*np.cos(a)+v*np.sin(a))*.0265 for a in np.linspace(0,2*np.pi,19)],.0145,[u*np.cos(a)+v*np.sin(a) for a in np.linspace(0,2*np.pi,19)],3.2,k=.002,mat=3); [p.tor(c+f*s_*.0125,f,.0275,.0040,k=.002,mat=3) for s_ in (1,-1)]; g=nrm_(V(0,0,-1)-f*(-f[2])); p.ell(c+g*.034,(.010,.010,.012),k=.004,mat=3); p.tor(c+g*.050,nrm_(CR(f,g)),.0125,.0042,k=.002,mat=3)
        for a in (.6,2.4,4.0): p.ell(c+(u*np.cos(a)+v*np.sin(a))*.032,(.0055,)*3,k=.002,mat=3)
    return p
def feetp():
    p=LP()
    for sd,x in (('Left',1),('Right',-1)):
        q=LP(); leg(q,sd,.95,.80,nails=.008,rng=np.random.default_rng(3+x))
        for r,l in zip(q.p,q.lab):
            if 'Lower' in l or 'Foot' in l or 'Toes' in l: p.p.append(r); p.lab.append(l)
    return p
# ------------------------------------------------------------------ the anchor: a stone out of her own wall, caged in iron, with flukes
AX=V(-.080,0,0); AP=J['Prop_anchor']+AX                                                   # it hangs against the skirt, not in it
def anchorp():
    rng=np.random.default_rng(8); p=LP(); p.cur='Prop_anchor'; C_=AP+V(0,0,-.215); hewn(p,C_+V(0,0,.010),(.074,.058,.140),rot(.35,.03,.05),rng,.62,.075,r=.006,k=.004,mat=0); crag(p,C_+V(.022,-.018,-.070),(.072,.062,.070),rot(.8,.2,.1),rng,13,.76,k=.006); crag(p,C_+V(-.030,.020,.075),(.058,.054,.060),rot(.2,.3,.1),rng,13,.76,k=.006)
    top=AP+V(0,0,-.030); crown=AP+V(0,0,-.385); IR=4
    p.tor(AP+V(0,0,-.004),(0,1,0),.0235,.0068,k=.003,mat=IR); p.ell(top,(.017,.017,.013),k=.006,mat=IR)
    for i in range(4):                                                                     # four straps down the stone to the crown
        a=.45+i*np.pi/2+rng.normal(0,.06); o=V(np.cos(a),np.sin(a),0); q=crv([top,top+o*.062+V(0,0,-.030),top+o*.094+V(0,0,-.110),top+o*.094+V(0,0,-.230),top+o*.050+V(0,0,-.320),crown],15); N_=[nrm_(V(o[0],o[1],.9 if j<3 else -.9 if j>11 else 0)) for j in range(15)]; strap(p,q+rng.normal(0,.0012,q.shape),.0128,N_,2.6,k=.003,mat=IR)
        for z in (.085,.265): p.ell(top+o*.100+V(0,0,-z),(.0068,)*3,k=.002,mat=IR)
    for z,r_ in ((.100,.093),(.250,.092)): t=np.linspace(0,2*np.pi,21); strap(p,[top+V(np.cos(b)*r_,np.sin(b)*r_,-z+.004*np.sin(3*b+z*50)) for b in t],.0118,[V(np.cos(b),np.sin(b),0) for b in t],2.8,k=.003,mat=IR)
    p.ell(crown,(.026,.026,.022),k=.008,mat=IR); p.chain([crown,crown+V(0,0,-.022)],[.016,.006],k=.004,mat=IR)
    for i in range(4):                                                                     # flukes: two and two, one of them snapped short
        a=1.23+i*np.pi/2; o=V(np.cos(a),np.sin(a),0); L=1. if i!=2 else .60; q=crv([crown,crown+o*.075+V(0,0,-.020),crown+o*.145+V(0,0,.030),crown+o*.172+V(0,0,.105)],13)[:int(13*L)]; p.chain(q,np.interp(np.linspace(0,L,len(q)),[0,.5,1],[.0165,.0145,.0085]),k=.006,mat=IR)
        if L==1.: tip=q[-1]; t_=nrm_(q[-1]-q[-3]); strap(p,[tip-t_*.045+o*.004,tip-t_*.012+o*.004,tip+t_*.030],[.021,.026,.002],o,3.4,k=.003,mat=IR)
    return p
# ------------------------------------------------------------------ the lantern: horn panes in a little iron cell
LA=nrm_((.42,-.10,-.90)); LB=J['Cloth_lantern_0'].copy(); LU=nrm_(CR(LA,V(0,1,0))); LV=CR(LA,LU); LC=V(.541,-.232,.910); LT=lambda u,v,d:LC+LU*u+LV*v+LA*d
def lanternp():
    rng=np.random.default_rng(9); p=LP(); p.cur='Cloth_lantern_0'; IR=4; R0,R1=.050,.056; n=6; TT=[2*np.pi*i/n+.3 for i in range(n)]
    p.chain([LT(0,0,-.052),LT(0,0,.054)],[.040,.046],k=.004,mat=1)                          # the horn, lit from inside
    for i in range(n):
        a,b=TT[i],TT[i]+2*np.pi/n; m=(a+b)/2; p.chain([LT(np.cos(a)*R0,np.sin(a)*R0,-.056),LT(np.cos(a)*R1,np.sin(a)*R1,.060)],[.0058,.0062],k=.002,mat=IR)
        for d,r in ((-.056,R0),(.060,R1),(.004,(R0+R1)/2+.001)): p.chain([LT(np.cos(a)*r,np.sin(a)*r,d),LT(np.cos(b)*r,np.sin(b)*r,d)],[.0056 if d else .003]*2 if d!=.004 else [.0033]*2,k=.002,mat=IR)
        p.chain([LT(np.cos(m)*R0*.90,np.sin(m)*R0*.90,-.056),LT(np.cos(m)*R1*.90,np.sin(m)*R1*.90,.060)],[.0034]*2,k=.002,mat=IR)
        p.chain([LT(np.cos(a)*R1,np.sin(a)*R1,.060),LT(np.cos(a)*.048,np.sin(a)*.048,.080)],[.006,.004],k=.004,mat=IR)
        p.chain(crv([LT(np.cos(a)*.060,np.sin(a)*.060,-.057),LT(np.cos(a)*.040,np.sin(a)*.040,-.078),LT(0,0,-.102)],6),[.0062,.0058,.0056,.0054,.005,.005],k=.006,mat=IR)
    hw=lambda d0,d1,r0,r1,mat:p.cone(LT(0,0,d0),LT(0,0,d1),r0,r1,k=.004,mat=mat)
    p.chain([LT(0,0,-.064),LT(0,0,-.076),LT(0,0,-.092),LT(0,0,-.104)],[.050,.040,.021,.010],k=.004,mat=IR); p.ell(LT(0,0,.066),(.056,.056,.010),k=.004,mat=IR,yaw=0,pitch=0) if False else p.tor(LT(0,0,.064),LA,.030,.027*.34,k=.010,mat=IR); hw(.058,.066,.040,.040,IR) if False else None
    p.chain([LT(0,0,.064),LT(0,0,.074)],[.036,.018],k=.010,mat=IR)
    top=LT(0,0,-.108); p.tor(top-LA*.010,LU,.0135,.0042,k=.002,mat=IR)
    g=J['Prop_lantern']+V(.018,-.036,-.030); s_=nrm_(J['LeftIndexProximal']-J['LeftLittleProximal']); q=crv([top-LA*.012+s_*.001,lerp(top,g,.45)+s_*.034,g+s_*.026,g-s_*.026,lerp(top,g,.45)-s_*.034,top-LA*.012-s_*.001],17); p.chain(q,np.full(17,.0040),k=.003,mat=IR)      # the bail in her fingers
    for i in range(3): a=rng.uniform(0,6.28); p.chain([LT(np.cos(a)*.050,np.sin(a)*.050,.062),LT(np.cos(a)*.054,np.sin(a)*.054,.085+.01*i)],[.0060,.0035],k=.006,mat=2)
    return p
PARTS=dict(crag=(cragp,(-.62,-.30,.70),(.62,.52,2.44),.0040,18500),robe=(robep,(-.42,-.36,-.08),(.42,.46,1.10),.0036,11500),habit=(habitp,(-.50,-.34,.94),(.50,.24,1.52),.0030,7600),head=(headp,(-.20,-.22,1.26),(.20,.20,1.80),.0018,12000),veil=(veilp,(-.24,-.24,1.22),(.24,.22,1.82),.0026,5000),
  hand_l=(lambda:handp('Left'),(.27,-.44,.86),(.58,.02,1.26),.0017,3500),hand_r=(lambda:handp('Right'),(-.58,-.44,.86),(-.27,.02,1.26),.0017,3800),feet=(feetp,(-.26,-.24,-.02),(.26,.08,.23),.0022,1700),anchor=(anchorp,(-.78,-.47,.17),(-.32,-.03,.68),.0022,4700),lantern=(lanternp,(.40,-.36,.76),(.68,-.12,1.10),.0014,3800))
DENS=dict(veil=1.1,crag=.80,robe=.90,habit=1.05,head=2.0,hand_l=1.5,hand_r=1.5,feet=1.,anchor=1.1,lantern=1.8)
CLAY=dict(veil=[(.075,.066,.070)]*5,crag=[(.10,.10,.12),(.26,.24,.22),(.55,.48,.38),(1.,.55,.12),(.05,.045,.045)],robe=[(.11,.10,.10)]*5,habit=[(.11,.10,.10)]*3+[(.40,.36,.28),(.05,.045,.045)],head=[(.42,.33,.29),(.10,.03,.03),(.62,.53,.40),(1.,.55,.12),(.45,.39,.31)],hand_l=[(.42,.33,.29),(.24,.07,.06),(.62,.53,.40),(1.,.55,.12),(.45,.39,.31)],hand_r=[(.42,.33,.29),(.24,.07,.06),(.62,.53,.40),(.05,.045,.045),(.05,.045,.045)],feet=[(.38,.30,.27),(.24,.07,.06),(.62,.53,.40),(1.,.55,.12),(.1,.1,.1)],anchor=[(.13,.13,.14),(.2,.2,.2),(.55,.48,.38),(1.,.5,.1),(.06,.05,.05)],lantern=[(.2,.2,.2),(1.,.50,.12),(.6,.5,.4),(1.,.6,.2),(.06,.05,.05)])
