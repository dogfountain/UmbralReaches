"""The Bone Abbot: Abbot Osric has put his ossuary on. A cope built like a charnel wall (courses of skulls between courses of long bones, thinning down to torn garnet), candles run down over the
skulls on his shoulders, a split mitre of shoulder blades, his ribs stood open like doors round the burning reliquary, the dead holding on to him; his crozier is Brother Lisle, who went down to count:
the whole spine, bowed, with the lantern in its teeth. The count is scratched into all of it.
Three kinds of piece: PARTS (one-off sculpts, SDF), LIB (sculpts used many times: skulls, long bones, candles... one bake each, placed by INST), SHEETS (cloth: two shells, torn by geometry)."""
from anatomy import *
NAME='bone_abbot'; MATERIALS=('bone_abbot_gear',); FOOT=.27; GOLD=DARK
def nrm(v): v=A(v,float); return v/(np.linalg.norm(v)+1e-12)
def rot(face,up):                                                       # library space (face -y, up z) -> world: columns x,y,z
    f=nrm(face); z=A(up,float); z=nrm(z-f*np.dot(z,f)); y=-f; return np.stack([np.cross(y,z),y,z],1)
WT={}
def lab(**w): k='|'.join('%s=%.3f'%q for q in sorted(w.items()) if q[1]>.004); WT[k]={n:v for n,v in w.items() if v>.004}; return k
INST=[]; RG=np.random.default_rng(1090)
def put(lib,at,R,s,w): INST.append((lib,np.asarray(R,float)*s,A(at,float),w))
# ------------------------------------------------------------------------------------------- where the cloth hangs
KT=[0,.07,.15,.23,.33,.50,.75,.93,1.]
SR,SZ=[.080,.130,.200,.262,.300,.342,.405,.470,.505],[1.566,1.538,1.505,1.445,1.330,1.120,.700,.250,.0]          # the cope at his side
BR,BZ=[.072,.112,.160,.194,.212,.226,.285,.390,.480],[1.585,1.568,1.525,1.440,1.300,1.100,.660,.190,-.06]          # and down his back
OP=[34,40,50,62,82,95,99,100,100]                                       # half the opening in front, degrees
def cope(phi,t,out=0.):                                                 # phi degrees from the front, + his left; t neck..hem
    phi,t=np.broadcast_arrays(np.asarray(phi,float),np.asarray(t,float)); a=np.radians(phi); f=lambda q:np.interp(t,KT,q); b=np.clip(-np.cos(a),0,1)**1.3
    x=np.sin(a)*(f(SR)+out); y=.018-np.cos(a)*(f(BR)*(1-.12*(1-b))+out); return np.stack([x,y,f(SZ)*(1-b)+f(BZ)*b],-1)
def cnormal(phi,t):
    e=.004; du=cope(phi+e*200,t)-cope(phi-e*200,t); dt=cope(phi,min(t+e,1))-cope(phi,max(t-e,0)); n=np.cross(dt,du); n=nrm(n); c=cope(phi,t)-A((0,.018,1.30)); return n if np.dot(n,c)>0 else -n
CK={1:-95,2:-130,3:-176,4:146,6:95}                                     # cloak chains round him
def chain_w(name,k,n,z,W,g):                                            # hat weights down one spring chain
    zz=A([J['%s_%d_%d'%(name,k,i)][2] for i in range(n)]); L=zz[0]-zz[1]; x=(zz[0]-z)/L-.5
    for i in range(n):
        q=np.clip(1-np.abs(x-i),0,1); q=np.where((i==0)&(x<0),1,q); q=np.where((i==n-1)&(x>n-1),1,q); W['%s_%d_%d'%(name,k,i)]=W.get('%s_%d_%d'%(name,k,i),0)+g*q
def between(phi,table):                                                 # share of each chain at this angle
    ks=sorted(table,key=lambda k:table[k]); ang=A([table[k] for k in ks],float); out={k:0. for k in ks}; p=(np.asarray(phi,float)+180)%360-180
    for i in range(len(ks)):
        a0=ang[i]; a1=ang[(i+1)%len(ks)]+(360 if i==len(ks)-1 else 0); q=(p-a0)%360; sp=(a1-a0); m=q<=sp; u=ss(0,1,q/sp); out[ks[i]]=out[ks[i]]+np.where(m,1-u,0); out[ks[(i+1)%len(ks)]]=out[ks[(i+1)%len(ks)]]+np.where(m,u,0)
    return out
def body_w(z): u,c,p=ss(1.24,1.36,z),ss(1.12,1.24,z),ss(1.02,1.12,z); return dict(UpperChest=u,Chest=c*(1-u),Spine=p*(1-c)*(1-u),Hips=(1-p)*(1-c)*(1-u))
def cope_w(phi,t):                                                      # so many dead are heavy: the wall goes with his back and only half with the cloth chains, the torn end more
    P=cope(phi,t); z=P[...,2]; g=ss(.20,.46,t)*(.46+.26*ss(.55,.9,t)); sd=np.abs(np.sin(np.radians(phi)))**3*ss(.08,.18,t)*(1-ss(.30,.48,t))*.40; W={}; L=np.asarray(phi)%360<180
    for k,q in body_w(z).items(): W[k]=(1-g)*(1-sd)*q
    W['LeftShoulder']=(1-g)*sd*L; W['RightShoulder']=(1-g)*sd*(~L if isinstance(L,np.ndarray) else (not L))
    for k,q in between(phi,CK).items(): chain_w('Cloth_cloak',k,4,z,W,g*q)
    return W
def scal(W): return {k:float(v) for k,v in W.items() if float(v)>.02}
RT=[1.075,.950,.868,.585,.301,.080,.004]; RX=[.142,.176,.204,.252,.312,.392,.450]; RY=[.104,.124,.140,.200,.280,.372,.440]
RK={0:0,1:45,2:86,3:130,4:180,5:-130,6:-88,7:-44}
def robe_r(phi,z): a=np.radians(phi); f=lambda q:np.interp(-np.asarray(z),-A(RT),q); return np.sin(a)*f(RX),-.018-np.cos(a)*f(RY)
def pipes(phi,t,seed,n,amp,top=(.0,.45),w=(.10,.20)):                     # gathered cloth: rounded pipes with narrow valleys, dying out upward at different heights
    r=np.random.default_rng(seed); a=np.radians(phi); o=np.zeros(np.broadcast(phi,t).shape)
    for i in range(n):
        c=(i+r.uniform(-.32,.32))/n*2*np.pi; q=np.angle(np.exp(1j*(a-c-.16*r.normal()*(t-.5)))); o=o+amp*r.uniform(.55,1.25)*np.exp(-np.abs(q/(r.uniform(*w)*(1+.35*t)))**2.2)*ss(r.uniform(*top)-.12,1.,t+.10)
    return o
def robe_f(phi,z): u=1-np.asarray(z)/1.075; return pipes(phi,u,41,15,.078,w=(.080,.150))-.012*ss(0,1,u)+.006*np.sin(np.asarray(phi)*.21+z*11)*ss(.9,.5,z)
def robe_at(phi,z,out=0.): x,y=robe_r(phi,z); f=float(robe_f(np.asarray(float(phi)),z))+out; a=np.radians(phi); return A((float(x)+np.sin(a)*f,float(y)-np.cos(a)*f,z))
def robe_w(phi,z):
    W={}; g=ss(.93,.76,z); W['Hips']=1-g
    for k,q in between(phi,RK).items(): chain_w('Cloth_robe',k,3,z,W,g*q)
    return W
# ------------------------------------------------------------------------------------------------- the library
B0=dict(mat=BONE)
def jawprims(p,O,sc,op=-.012,teeth=True):
    T=lambda *q:A(q,float)*sc+O
    for x in (1,-1):
        p.chain(A([T(x*.056,.000,.026),T(x*.055,-.002,-.012),T(x*.050,-.022,-.044+op),T(x*.034,-.066,-.056+op),T(x*.012,-.098,-.060+op),T(0,-.101,-.060+op)]),sc*A([.0075,.0105,.0115,.0110,.0125,.0125]),k=.010*sc,**B0); p.cone(T(x*.055,-.020,-.020),T(x*.053,-.030,.012),.008*sc,.0045*sc,k=.010*sc,**B0)
    if teeth:
        for i in range(10):
            th=(i-4.5)/4.5*1.18; u=A((.0265*np.sin(th),-.073-.0255*np.cos(th),-.047+op))
            if i in (3,): continue
            p.cone(T(*u),T(*(u+A((0,0,.0165)))),.0046*sc,.0038*sc,k=.0008*sc,**B0)
def L_skull(v):
    def f():
        p=LP(); skullprims(p,A((0,0,0.)),1.,eyes=False,teeth=v!=3); rng=np.random.default_rng(50+v)
        if v==1: jawprims(p,A((0,.002,-.004)),1.,op=-.010)
        if v==2: p.ell((.040,-.020,.168),(.034,.040,.026),k=.004,op=1,mat=EMBER); p.ell((.030,.010,.150),(.022,.030,.022),k=.010,op=1,mat=EMBER)      # stove in
        if v==3: p.ell((0,-.092,-.012),(.040,.026,.018),k=.012,op=1,mat=BONE); p.chain(crv([(-.03,-.07,.150),(-.012,-.055,.166),(.012,-.04,.172),(.030,-.01,.176)],8),np.full(8,.0030),k=.003,mat=EMBER,op=1)
        if v==4:                                                            # wax has run over it
            p.cur='Hips'; p.ell((.004,.004,.168),(.060,.064,.018),k=.020,mat=SKIN)
            for i in range(11):
                a=i/11*2*np.pi+rng.uniform(-.2,.2); r=.050; l=rng.uniform(.03,.115); c,s=np.cos(a),np.sin(a); q=[(c*r*.7,.004+s*r*.8,.176),(c*.068,.006+s*.082,.140),(c*.076,.008+s*.094,.140-l*.55),(c*.074,.006+s*.092,.140-l)]; p.chain(crv(q,8),np.array([.010,.010,.009,.0080,.0072,.0070,.0085,.0095])*rng.uniform(.7,1.1),k=.008,mat=SKIN)
        return p
    return f
def L_femur(v):
    def f():
        p=LP(); L=.34; b=(.012,-.010)[v%2]; p.bone((0,0,-L/2),(0,0,L/2),.0125,1.25,1.25,k=.010,bow=(b,.006,0))
        for s in (1,-1): p.ell((s*.0135,-.004,L/2),(.0165,.0215,.0170),k=.006,**B0)
        if v==0: p.ell((.024,0,-L/2-.004),(.0185,)*3,k=.007,**B0); p.ell((-.014,.004,-L/2+.010),(.012,.013,.020),k=.010,**B0)
        else: p.ell((.012,0,-L/2),(.0165,.0145,.0150),k=.006,**B0); p.ell((-.012,.003,-L/2+.004),(.0145,.0140,.0140),k=.006,**B0)
        return p
    return f
def L_knob():                                                           # a long bone end on, as they stack them in the wall
    p=LP(); p.cone((0,.05,0),(0,-.004,0),.0135,.0150,k=.01,**B0)
    for s in (1,-1): p.ell((s*.0150,-.012,.001*s),(.0180,.0185,.0195),k=.006,**B0)
    return p
def L_vert():                                                           # y back (the spine's own), z along the column
    p=LP(); p.ell((0,-.006,0),(.0240,.0190,.0150),k=.004,**B0); p.ell((0,-.006,.013),(.0262,.0208,.0052),k=.005,**B0); p.ell((0,-.006,-.013),(.0262,.0208,.0052),k=.005,**B0)
    p.chain(A([(0,.012,0),(0,.034,-.006),(0,.062,-.020)]),[.0100,.0075,.0032],k=.007,**B0)
    for x in (1,-1): p.chain(A([(x*.010,.012,.002),(x*.028,.017,.003),(x*.044,.024,.006)]),[.0085,.0066,.0052],k=.006,**B0); p.ell((x*.012,.016,.013),(.006,.006,.009),k=.005,**B0)
    return p
def L_candle(v):
    def f():
        rng=np.random.default_rng(70+v); H=(.21,.14,.085,.27)[v]; p=LP(); r=.0165+.003*(v%2); bx,by=rng.uniform(-.010,.010,2); C=lambda u:A((bx*np.sin(u*2.4),by*u*u,H*u)); 
        p.chain(A([C(u) for u in np.linspace(0,1,7)]),r*np.array([1.35,1.10,1.,.98,.97,.98,1.02]),k=.008,mat=SKIN); p.ell(tuple(C(1.)+A((0,0,.001))),(r*.80,r*.80,.0050),k=.004,op=1,mat=SKIN)
        for i in range(9):
            a=i/9*2*np.pi+rng.uniform(-.25,.25); l=rng.uniform(.25,1.02); c,s=np.cos(a),np.sin(a); q=[C(1-u*l)+A((c,s,0))*r*(1.0+.14*(u>.05)) for u in np.linspace(0,1,7)]; p.chain(crv(q,9),np.array([.0030,.0050,.0045,.0040,.0038,.0040,.0046,.0056,.0066])*rng.uniform(.8,1.25),k=.004,mat=SKIN)
        for i in range(6): a=rng.uniform(0,6.28); q=rng.uniform(.8,1.7)*r; p.ell((np.cos(a)*q,np.sin(a)*q,.002),(rng.uniform(.010,.018),rng.uniform(.010,.018),.0075),k=.010,mat=SKIN)
        t=C(1.); p.cone(t-A((0,0,.004)),t+A((.001,0,.012)),.0016,.0013,k=.001,mat=DARK)
        p.chain(A([t+A((0,0,.012)),t+A((0,0,.024)),t+A((.001,0,.041)),t+A((.004,0,.068))]),[.0030,.0088,.0058,.0006],k=.003,mat=EMBER); return p
    return f
def handprims(p,W,d,pal,s,curl,rng,x=1,mat=BONE):                                # a dead hand: wrist W, along d, palm pal
    d=nrm(d); pal=nrm(pal-d*np.dot(pal,d)); sd=np.cross(d,pal)*x; p.ell(W+d*.010*s,(.015*s,.015*s,.011*s),k=.006*s,mat=mat)
    for i in range(4):
        o=(i-1.5)*.0145*s; q=W+d*.018*s+sd*o*.62; k0=W+d*(.062-.005*abs(i-1.2))*s+sd*o*1.15-pal*.004*s; p.bone(q,k0,.0046*s,1.3,1.5,k=.004*s,mat=mat); a=.0; b=k0
        for L,r,c in ((.036,.0044,.55),(.024,.0039,.85),(.020,.0033,.70)):
            a+=c*curl*rng.uniform(.8,1.2); e=b+(d*np.cos(a)+pal*np.sin(a))*L*s*(1-.10*(i==3)); p.bone(b,e,r*s,1.4,1.3,k=.003*s,mat=mat); b=e
        p.chain([b,b+(d*np.cos(a+.3)+pal*np.sin(a+.3))*.012*s],[.0036*s,.0008*s],k=.002*s,mat=mat)
    b=W+d*.012*s-sd*.016*s; a=.5
    for L,r in ((.030,.0050),(.026,.0044),(.020,.0036)): e=b+(d*np.cos(a)-sd*np.sin(a)*.8+pal*.45*curl)*L*s; p.bone(b,e,r*s,1.35,1.3,k=.003*s,mat=mat); b=e; a-=.25
def L_arm(v):                                                           # forearm and hand: hangs down -z from the elbow (0,0,0), palm -y... or clutching
    def f():
        rng=np.random.default_rng(90+v); p=LP(); s=1.; w=A((.004,-.004,-.235)); p.bone((.006,0,0),w+A((.009,0,0)),.0080,1.7,1.35,bow=(.006,0,0)); p.bone((-.008,.004,0),w+A((-.009,0,0)),.0072,1.45,1.5,bow=(-.008,0,0))
        for i in range(4): a=rng.uniform(0,6.28); p.chain(crv([(np.cos(a)*.010,np.sin(a)*.008,-.01),(np.cos(a+.6)*.012,np.sin(a+.6)*.008,-.12),(np.cos(a+1.2)*.010,np.sin(a+1.2)*.006,-.23)],7),np.array([.002,.0036,.0040,.0034,.003,.0026,.002]),k=.004,mat=SINEW)
        handprims(p,w,(0,0,-1.),(0,-1.,0),1.05,(1.15,.35)[v],rng); return p
    return f
def L_cage():                                                           # breast of one of the dead, spine trailing: origin at the throat, face -y
    p=LP(); rng=np.random.default_rng(21); path=crv([(0,.045,-.52),(0,.030,-.42),(0,.050,-.30),(0,.075,-.18),(0,.060,-.05),(0,.030,.03)],17)
    for i,c in enumerate(path): p.ell(tuple(c),(.0200,.0170,.0125),k=.006,**B0); p.cone(c+A((0,.010,0)),c+A((0,.040,-.016)),.0085,.0035,k=.006,**B0)
    for x in (1,-1):
        for i in range(8):
            z=-.030-.038*i; w=np.interp(i,[0,2,6,7],[.075,.118,.135,.120]); f=np.interp(i,[0,3,7],[-.045,-.085,-.050]); q=crv([(x*.014,.062,z),(x*w*.62,.076,z+.003),(x*w,.018,z-.020),(x*w*.90,f*.6,z-.046),(x*w*.45,f,z-.058)]+([(x*.012,f-.008,z-.046)] if i<6 else []),13); r=np.full(13,.0078)
            if (x,i) in ((1,3),(-1,5)): q=q[:8]; r=r[:8]*np.r_[np.ones(6),.8,.4]
            p.chain(q,r,k=.005,**B0)
        p.chain(crv([(x*.012,-.062,-.030),(x*.07,-.050,-.014),(x*.150,.010,-.020)],7),np.full(7,.0085),k=.006,**B0); p.ell((x*.085,.082,-.10),(.042,.009,.060),k=.008,mat=BONE,yaw=x*.35)
    p.ell((0,-.080,-.11),(.018,.009,.075),k=.008,**B0)
    for k in range(7): a=rng.uniform(-.06,.06); p.chain(crv([(a,.02,-.26),(a*1.2,.03,-.36),(a*.6+rng.normal(0,.02),.03,-.50)],7),np.array([.004,.006,.006,.005,.004,.003,.001]),k=.008,mat=SINEW)
    return p
LIB={'cage':(L_cage,(-.19,-.13,-.60),(.19,.15,.07),.0034,760),'upper':(lambda:(lambda p:(p.bone((0,0,0),(0,0,-.29),.0115,1.75,1.7),p)[1])(LP()),(-.035,-.035,-.33),(.035,.035,.04),.0026,70),'skull0':(L_skull(0),(-.10,-.13,-.05),(.10,.13,.20),.0026,190),'skull1':(L_skull(1),(-.10,-.13,-.10),(.10,.13,.20),.0026,250),'skull2':(L_skull(2),(-.10,-.13,-.05),(.10,.13,.20),.0026,200),'skull3':(L_skull(3),(-.10,-.13,-.05),(.10,.13,.20),.0026,180),'skull4':(L_skull(4),(-.11,-.13,-.06),(.11,.13,.21),.0026,260),
  'femur0':(L_femur(0),(-.06,-.04,-.21),(.06,.04,.21),.0022,100),'femur1':(L_femur(1),(-.06,-.04,-.21),(.06,.04,.21),.0022,100),'vert':(L_vert,(-.06,-.04,-.04),(.06,.08,.03),  .0018,100),
  'candle0':(L_candle(0),(-.06,-.06,-.015),(.06,.06,.30),.0018,150),'candle1':(L_candle(1),(-.06,-.06,-.015),(.06,.06,.23),.0018,150),'candle2':(L_candle(2),(-.06,-.06,-.015),(.06,.06,.17),.0018,150),'candle3':(L_candle(3),(-.06,-.06,-.015),(.06,.06,.35),.0018,150),
  'arm0':(L_arm(0),(-.07,-.12,-.40),(.07,.06,.03),.0018,250),'arm1':(L_arm(1),(-.07,-.12,-.42),(.07,.06,.03),.0018,250)}
# --------------------------------------------------------------------------------------- the wall he wears
def wall():
    rng=RG; lift=A((0,0,1.))
    def row(t,sc,p0,p1,skip=0.,out=.004,pit=.0,libs=('skull0','skull0','skull0','skull1','skull1','skull2','skull3','skull3'),free=0.):      # free: half the width left open for the one on his back
        ph=np.linspace(p0,p1,400); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(cope(ph,t,out),axis=0),axis=1))]; x=0.; q=sc
        while x<s[-1]:
            f=np.interp(x,s,ph); q1=q; q=sc*rng.choice([.74,.90,1.,1.10,1.30],p=[.18,.24,.26,.20,.12])*rng.uniform(.95,1.05); x+=.120*(q+q1)/2*rng.uniform(.90,1.06)
            if rng.random()<skip or abs(f-180)<free: continue
            tt=t+rng.uniform(-.013,.013)+.014*np.sin(np.radians(f)*3+t*20); N_=cnormal(f,tt); h=nrm(A((N_[0],N_[1],0))); h=nrm(h+A((0,-1.15,0))*ss(125,75,abs((f+180)%360-180))); pt=pit+rng.uniform(-.30,.22); face=h*np.cos(pt)+A((0,0,np.sin(pt))); yw=rng.uniform(-.55,.55); c,s_=np.cos(yw),np.sin(yw); face=A((face[0]*c-face[1]*s_,face[0]*s_+face[1]*c,face[2]))
            ro=rng.uniform(-.30,.30)*(1 if rng.random()<.8 else 3.2); up=A((0,0,1.))*np.cos(ro)+np.cross(face,(0,0,1.))*np.sin(ro); R=rot(face,up); at=cope(f,tt,out+rng.uniform(-.010,.012))-R@A((0,.028,.075))*q; put(libs[int(rng.integers(len(libs)))],at,R,q,scal(cope_w(f,tt)))
    def course(t,p0,p1,rows=2,sc=.64,out=.012,free=0.):                      # long bones laid along the wall, no two level, one or two slipped
        for j in range(rows):
            tt=t+j*.030; ph=np.linspace(p0,p1,300); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(cope(ph,tt),axis=0),axis=1))]; x=.05*j
            while x<s[-1]-.05:
                q=sc*rng.uniform(.78,1.12); f=np.interp(x+.17*q,s,ph); x+=.36*q*rng.uniform(.82,1.02)
                if abs(f-180)<free: continue
                N_=cnormal(f,tt); al=nrm(np.cross(N_,(0,0,1.))); dn=np.cross(al,N_); g=rng.normal(0,.10)+(rng.random()<.14)*rng.choice([-.5,.5]); put('femur%d'%int(rng.integers(2)),cope(f,tt,out+rng.uniform(-.004,.010)),rot(N_,al*np.cos(g)+dn*np.sin(g)),q,scal(cope_w(f,tt)))
    row(.040,.40,92,268,pit=.10,free=26); row(.108,.44,60,300,out=.006,pit=.05,free=29); row(.182,.46,54,306,.04,out=.012,pit=-.05,free=28); row(.250,.45,60,300,.02,out=.006,pit=-.12,free=25); course(.296,82,278,2,free=17); row(.380,.45,84,276,.05,pit=-.10,free=12); row(.442,.42,88,272,.10,pit=-.08); course(.484,90,268,2,.60); row(.550,.42,94,262,.30,pit=-.06); row(.600,.38,98,258,.52)
    # one rides on his back: his spine is the ridge of the wall, his arms come over the shoulders and reach for the light, he looks past the Abbot's ear
    R=rot((.04,-1.,.14),A((-.10,.14,1.))); at=cope(180,.150,.078); wb=dict(UpperChest=.50,Chest=.38,Spine=.12); wu=dict(UpperChest=1.); sb=1.02; put('cage',at,R,sb,wb); L=lambda q:at+R@A(q,float)*sb
    hd=A((-.170,.040,1.640)); nk=crv([(-.010,.215,1.535),(-.075,.170,1.555),(-.140,.100,1.590)],4)
    for i in range(3): d=nrm(nk[i+1]-nk[i]); put('vert',nk[i],rot(A((-.1,-1.,.2)),d),.80,wu)
    put('skull1',hd,rot((-.30,-.86,.42),(.34,.30,.88)),.86,wu)
    for x,el,hn in ((-1,(-.136,-.030,1.572),(-.088,-.172,1.335)),(1,(.132,-.026,1.580),(.100,-.172,1.350))):
        el,hn=A(el),A(hn); sh=L((x*-.150,.010,-.030)); d=nrm(sh-el); put('upper',sh,rot(np.cross(d,(1.,0,.2)),d),np.linalg.norm(sh-el)/.29,wu); put('arm0',el,rot((x*-.12,.96,.1),el-hn),np.linalg.norm(el-hn)/.32,wu)
    # below the wall it comes apart: long bones on cords, a few heads slipped down after them
    for i,f in enumerate((102,107,115,128,133,136,151,166,171,187,193,196,211,224,229,241,252,257)):
        f+=rng.uniform(-2,2); t=(.612 if i%3 else .645)+rng.uniform(-.020,.020); N_=cnormal(f,t); dn=nrm(cope(f,t+.05)-cope(f,t)); sc=rng.choice([.46,.58,.72,.86]); R=rot(N_,-dn+rng.normal(0,.13,3))
        if i in (2,8,13): put('arm1',cope(f,t,.010),rot(N_,-dn),.70,scal(cope_w(f,t+.05)))
        else: put('femur%d'%(i%2),cope(f,t+.11*sc,.012),R,sc,scal(cope_w(f,t+.09*sc)))
    # shoulders heaped: more on his left; the candles stand where the wax has run
    for (f,t,o,sc,lb,cs) in ((78,.170,.050,.56,'skull4',((0,.0,'candle3',1.),(.026,.030,'candle1',1.),(-.030,.016,'candle2',.95))),(108,.135,.048,.50,'skull4',((.004,.01,'candle0',1.05),(-.028,-.014,'candle2',1.))),(62,.115,.040,.46,'skull0',()),(94,.225,.052,.48,'skull1',((0,.01,'candle2',.9),)),
                          (-74,.175,.046,.54,'skull4',((0,.01,'candle1',.80),(-.028,-.012,'candle2',1.05))),(-104,.165,.044,.48,'skull4',((0,.01,'candle0',1.05),)),(-90,.215,.046,.46,'skull1',()),(178,.092,.030,.42,'skull0',()),(150,.070,.040,.42,'skull4',((0,0,'candle1',.95),)),(-140,.080,.036,.42,'skull4',((0,0,'candle2',1.),(.022,.016,'candle1',.8)))):
        P=cope(f,t,0.)+A((0,0,o)); h=nrm(A((np.sin(np.radians(f)),-np.cos(np.radians(f))-.55,rng.uniform(-.25,.05)))); R=rot(h,A((rng.uniform(-.15,.15),rng.uniform(-.1,.1),1.))); w=scal(cope_w(f,t)); at=P-R@A((0,.0,.060))*sc; put(lb,at,R,sc,w)
        for (dx,dy,c,q) in cs: tilt=A((rng.uniform(-.07,.07),rng.uniform(-.07,.07),1.)); put(c,at+R@(A((dx,dy,.176-6*(dx*dx+dy*dy)))*1.)*sc if False else at+R@A((dx/sc,dy/sc,.180-7*(dx*dx+dy*dy)/sc**2))*sc,rot((np.cos(rng.uniform(0,6)),np.sin(rng.uniform(0,6)),0),tilt),q,w)
    # climbing: one before his left knee with a hand up to the tallies, one dragged at the back of the hem
    def climber(at,face,up,s_,w,arms,look,sk='skull1'):
        R=rot(face,up); at=A(at,float); put('cage',at,R,s_,w); L=lambda q:at+R@A(q,float)*s_; put('skull0',L((0,-.020,.060)),rot(look,A(up)*.6+A((0,0,.6))),s_*.96,w)
        for x,el,hd,wr in arms:
            sh=L((x*.150,.010,-.030)); el,hd=A(el,float),A(hd,float); d=nrm(sh-el); l1=np.linalg.norm(sh-el); put('upper',sh,rot(np.cross(d,(1.,0,.2)),d),l1/.29,w); d2=nrm(el-hd); put('arm%d'%0,el,rot(-A(wr,float),d2),np.linalg.norm(el-hd)/.30,w)
    w=scal(robe_w(40.,.60)); o=nrm(A((np.sin(np.radians(40)),-np.cos(np.radians(40)),0))); C_=robe_at(40,.54)+o*.075+A((0,0,.06))
    h1,h2=robe_at(20,.850,.018),robe_at(56,.800,.016); climber(C_,-o+A((0,0,-.10)),A((-.16,.10,1.))-o*.06,.60,w,((-1,C_+A((-.115,-.045,.085))+o*.015,h1+A((-.0,0,-.070))+o*.010,o),(1,C_+A((.075,.055,.105))+o*.035,h2+A((.006,.0,-.066))+o*.012,o)),-o*.62+A((-.10,0,1.)))
    for f,z,q,t in ((-31,.43,.66,.22),):          # and a forearm that would not let go of the stole
        o=nrm(A((np.sin(np.radians(f)),-np.cos(np.radians(f)),0))); P=robe_at(f,z,.012); el=robe_at(f+t*18,z-.30*q,.014); put('arm0',el,rot(o,el-P),q,scal(robe_w(float(f),z-.06)))
def lab_w(**w): return w
# ------------------------------------------------------------------------------------------------ one-off sculpts
RELIQ=A((0,-.122,1.350))
def breast():
    rng=np.random.default_rng(8); p=LP(); p.cur='UpperChest'; S0,S1=J['Spine'],J['Chest']
    # the trunk: hide shrunk on the bone, opened
    p.ell((0,.040,1.390),(.128,.090,.125),k=.02,mat=SINEW); p.ell((0,.030,1.475),(.105,.062,.050),k=.04,mat=SINEW); p.cur='Chest'; p.ell((0,.030,1.250),(.112,.080,.105),k=.04,mat=SINEW); p.cur='Spine'; p.ell((0,.020,1.120),(.108,.074,.100),k=.05,mat=SINEW)
    p.cur='UpperChest'; p.ell((0,-.085,1.350),(.088,.088,.118),k=.022,mat=SINEW,op=1)                                                          # the hollow
    # ribs: out from the side, then stood open like doors
    for x in (1,-1):
        for i in range(7):
            z=1.446-.039*i; w=np.interp(i,[0,2,6],[.100,.126,.120]); o=np.interp(i,[0,2,4,6],[.070,.128,.122,.080])*(1.10 if x>0 else .92); p.cur='UpperChest' if i<5 else 'Chest'; L=rng.uniform(.95,1.3); brk=(x,i) in ((1,4),(-1,1))
            q=crv([(x*w*.55,.112,z+.018),(x*w*1.02,.052,z+.004),(x*w*1.06,-.030,z-.018),(x*(w*.92),-.092,z-.030),(x*(w*.76+o*.42),-.104-.068*L,z-.030),(x*(w*.76+o*1.05),-.104-.084*L,z-.006+.014*(3-i)*.6)],19); q+=rng.normal(0,.0011,q.shape)
            r=np.interp(np.linspace(0,1,19),[0,.3,.75,.94,1],[.0088,.0112,.0108,.0072,.0024])*1.12
            if brk: q=q[:14]; r=r[:14]*np.r_[np.ones(12),.8,.35]
            p.chain(q,r,k=.007,**B0); p.chain(q[6:12]+A((x*.002,.006,-.004)),np.array([.004,.008,.009,.008,.006,.003]),k=.012,mat=SINEW)
        p.cur='UpperChest'; p.chain(crv([(x*.016,-.066,1.470),(x*.060,-.072,1.488),(x*.115,-.030,1.500),(x*.160,-.006,1.482)],10),np.array([.0140,.0120,.0105,.0098,.0095,.0098,.0105,.0115,.0125,.0140]),k=.008,**B0)
        for k in range(4): a=rng.uniform(-.5,.5); p.chain(crv([(x*(.03+.02*k),-.060,1.480-.01*k),(x*(.07+.012*k),-.056,1.455-.012*k),(x*.118,-.030,1.440-.020*k)],7),rng.uniform(.0035,.0062)*np.array([.6,1,1.1,1,1,.8,.6]),k=.006,mat=SINEW)
    p.ell((0,-.060,1.458),(.020,.011,.030),k=.010,**B0)
    for k in range(9): x=rng.uniform(-.075,.075); p.cur='Spine'; p.chain(crv([(x*.9,-.040-.012*rng.random(),1.235),(x*1.1,-.052,1.16),(x*1.25,-.050,1.06)],8),rng.uniform(.005,.010)*np.array([.5,1,1.1,1,.9,.9,.8,.6]),k=.010,mat=SINEW)
    p.cur='Neck'; neck(p,1.,.62); return p
def reliquary():
    p=LP(); p.cur='UpperChest'; C=RELIQ; up=nrm((0,-.12,1.)); X=A((1.,0,0)); Y=np.cross(up,X); T=lambda x,y,z:C+X*x+Y*y+up*z; G_=dict(mat=GOLD); rng=np.random.default_rng(5)
    # the heart: lopsided, vessels cut short, alight
    p.ell(tuple(T(.004,0,.006)),(.0310,.0270,.0360),k=.004,mat=EMBER); p.ell(tuple(T(-.012,-.003,.020)),(.0220,.0210,.0230),k=.014,mat=EMBER); p.ell(tuple(T(.010,0,-.026)),(.0170,.0160,.0240),k=.014,mat=EMBER)
    for a,b,r in (((.006,0,.034),(.012,-.002,.064),.0085),((-.010,.004,.036),(-.020,.006,.058),.0066),((.018,.004,.030),(.030,.006,.050),.0055)): p.chain(A([T(*a),T(*b)]),[r,r*.92],k=.008,mat=EMBER)
    # the hands, cut off at a jewelled cuff, wrists together under it
    for x in (1,-1):
        W=T(x*.017,.002,-.092); n=5; F_=[(-1.15,.060,1.00),(-.45,.066,1.12),(.25,.067,1.10),(.95,.060,.98)]
        p.chain(A([T(x*.013,.002,-.122),W,T(x*.030,0,-.066)]),[.0150,.0140,.0175],k=.008,**G_)
        for i,(a,h,l) in enumerate(F_):                                    # fingers rise round the heart and close over it
            c,s_=np.cos(a),np.sin(a); R_=.047; q=[T(x*(.026+.012*c),s_*.020,-.066),T(x*R_*c,s_*R_*.92,-.034),T(x*R_*1.06*c,s_*R_*.98,-.004),T(x*R_*.98*c,s_*R_*.92,.026*l),T(x*R_*.62*c,s_*R_*.60,.050*l),T(x*R_*.26*c,s_*R_*.30,.062*l)]; Q=crv(q,14); t=np.linspace(0,1,14); r=np.interp(t,[0,.2,.38,.5,.62,.74,.86,1],[.0072,.0062,.0078,.0058,.0070,.0050,.0058,.0026]); p.chain(Q,r,k=.004,**G_)
        q=[T(x*.030,-.022,-.066),T(x*.030,-.044,-.036),T(x*.018,-.050,-.010),T(x*.007,-.046,.012)]; p.chain(crv(q,9),np.interp(np.linspace(0,1,9),[0,.3,.5,.75,1],[.0080,.0066,.0078,.0056,.0028]),k=.004,**G_)      # thumbs crossed before it
    for z,r,q in ((-.126,.0052,.0290),(-.108,.0046,.0275)): p.chain(A([T(np.cos(a)*q*1.18,np.sin(a)*q*.72,z) for a in np.linspace(0,2*np.pi,18)]),np.full(18,r),k=.002,**G_)
    p.chain(A([T(0,0,-.120),T(0,0,-.140),T(0,0,-.166)]),[.0250,.0130,.0020],k=.006,**G_)
    for x in (1,-1):                                                       # hung from his collarbones on chain, and stayed with old sinew
        a,b=T(x*.036,.0,-.100),A((x*.082,-.070,1.478)); q=crv([a,T(x*.074,.006,-.030),b],15)
        for i in range(14): d=q[i+1]-q[i]; s1=np.cross(nrm(d),(0,1.,0)); p.chain(A([q[i],q[i+1]]),[.0032 if i%2 else .0046]*2,k=.0015,**G_)
        p.chain(crv([T(x*.044,.010,.0),T(x*.080,.030,.012),A((x*.112,.000,C[2]+.030))],7),np.array([.0040,.0030,.0026,.0026,.0028,.0036,.0050]),k=.004,mat=SINEW)
    return p
HO=J['Head']+A((0,.004,.004)); MC=HO+A((0,.014,.124))                                          # the ring of the mitre
def face():
    p=LP(); head(p,1.,nose=.18,mouth=.45,lips=.18,brow=1.35,ears=.65,eye=.0,seed=11); rng=np.random.default_rng(4); T=lambda *q:HO+A(q,float); p.cur='Head'
    for x in (1,-1):
        p.ell(T(x*.0312,-.082,.0420),(.0200,.0300,.0165),k=.008,op=1,mat=SINEW); p.ell(T(x*.0310,-.057,.0415),(.0062,)*3,k=.002,mat=EMBER)      # an ember far back
        p.ell(T(x*.066,-.050,.004),(.018,.030,.030),k=.018,op=1,mat=SKIN)
        for k in range(3): p.chain(crv([T(x*(.050+.004*k),-.072+.012*k,.020),T(x*(.047+.005*k),-.074+.016*k,-.010),T(x*(.040+.006*k),-.070+.018*k,-.040)],6),np.array([.0014,.0024,.0024,.0022,.002,.0014]),k=.004,mat=SKIN)      # cords of the cheek
    return p
HAIR=[]                                                                                       # (points, radii, bones a..b along it, texture lane)
def hair():
    HAIR.clear(); rng=np.random.default_rng(6); T=lambda *q:HO+A(q,float)
    def lock(b,e,out,n,r,sp,w0,w1,wav=.006,lane=0.):                               # a lock: n strands that leave together and part
        for i in range(n):
            o=rng.normal(0,sp,3)*[1,.6,.3]; bb=b+rng.normal(0,.0035,3); ee=e+o+A((0,0,rng.uniform(-.02,.045))); m1=lerp(bb,ee,.30)+out*rng.uniform(.6,1.1); m2=lerp(bb,ee,.65)+out*rng.uniform(.3,.7)+rng.normal(0,wav,3); HAIR.append((crv([bb,m1,m2,ee],6),r*rng.uniform(.7,1.25)*np.array([.8,1.,1.,.85,.55,.10]),w0,w1,lane+rng.random()*.5))
    for x in (1,-1):                                                               # the beard, parted for the light, bound at the ends
        for i in range(8): a=x*(.12+.16*i); s_,c=np.sin(a),np.cos(a); L=(.225 if x>0 else .185)-.012*i; b=T(.046*s_,-.036-.052*c,-.046-.014*c+.006*i); e=A((x*(.056+.003*i),-.150+.006*i,b[2]-L)); lock(b,e,A((x*.012,-.016,0)),5 if i%2 else 4,.0027,.0062,'Jaw','UpperChest',lane=.0)
        for i in range(3): b=T(x*(.012+.010*i),-.098+.006*i,-.006); lock(b,b+A((x*(.018+.010*i),-.006,-.070-.02*i)),A((x*.006,-.008,0)),3,.0020,.004,'Head','Jaw',lane=.0)      # moustache
        for i in range(8): q=.10+.068*i; b=T(x*.079,.000+q*.13,.100-.02*q); e=b+A((x*rng.uniform(.004,.040),rng.uniform(-.02,.05),-rng.uniform(.16,.30))); lock(b,e,A((x*.016,.004,0)),3,.0023,.010,'Head','UpperChest',wav=.012,lane=.5)      # what hangs from under the mitre
def blade(p,s,H,W,lean,R0,seed):                                                                # one face of the mitre: two shoulder blades, lashed together up the middle
    rng=np.random.default_rng(seed); f=lambda x,z:MC+A((x,s*(R0*np.sqrt(max(1-(x/.118)**2,.05))-lean*(max(z,0)/H)**1.2*R0),z))
    for x in (1,-1):
        h=H*(1.,.90)[int((x>0)==(s>0))]; w_=W*(1.,1.07)[int((x>0)==(s<0))]; ou=lambda u:np.interp(u,[0,.10,.26,.44,.60,.74,.88,1.],[.70,.74,.90,1.05,.98,.74,.40,.10])*w_; inn=lambda u:np.interp(u,[0,.55,.80,1.],[.0015,.0015,.0060,.013])       # outer border, seam
        dish=lambda u,q:-.0085*np.sin(np.pi*np.clip(q,0,1))*np.sin(np.pi*min(u*1.15,1))                                           # the hollow of the blade
        for u in np.linspace(0.,.985,38):
            q=np.linspace(0,1,7); xs=lerp(inn(u),ou(u),q); rr=np.interp(q,[0,.15,.75,1],[.0074,.0052,.0048,.0066]); 
            if (x,s)==(1,-1) and .60<u<.665: xs=xs[:5]; rr=rr[:5]*np.array([1,1,1,.9,.6])                                              # a piece out of the edge
            p.chain(A([f(x*c,u*h)+A((0,s*dish(u,g),0)) for c,g in zip(xs,q)]),rr*(1+.10*np.sin(u*47+x)),k=.014,**B0)
        u=np.linspace(0,1,18); p.chain(A([f(x*ou(g),g*h) for g in u]),.0112*np.interp(u,[0,.45,.8,1],[1.,1.05,.85,.55])*(1+.10*np.sin(u*23+seed)),k=.007,**B0); p.chain(A([f(x*(inn(g)+.004),g*h) for g in u]),np.full(18,.0062),k=.005,**B0)
        q=[(x*.014,.030),(x*w_*.38,h*.22),(x*w_*.84,h*.40),(x*w_*1.26,h*.52),(x*w_*1.52,h*.66)]; p.chain(crv([f(c,d)+A((0,s*(.004+.016*(k>1)),0)) for k,(c,d) in enumerate(q)],12),np.array([.0046,.0060,.0076,.0086,.0088,.0082,.0076,.0078,.0092,.0108,.0088,.0040]),k=.009,**B0)      # its spine, running out past the edge as a horn
        if s<0: p.ell(tuple(f(x*w_*.46,h*.70)),(.0100,.030,.0150),k=.005,op=1,mat=SINEW)                                               # worn through
    for z in np.linspace(.12,.52,5):                                                                                              # lashed through the seam
        p.chain(A([f(-.013,z*H-.004)+A((0,s*.0075,0)),f(0,z*H)+A((0,s*.0115,0)),f(.013,z*H+.004)+A((0,s*.0075,0))]),[.0030,.0036,.0030],k=.002,mat=GOLD)
def mitre():
    p=LP(); p.cur='Head'; rng=np.random.default_rng(3); blade(p,-1,.325,.098,.62,.106,3); blade(p,1,.300,.094,.45,.100,5); a=np.linspace(0,2*np.pi,30); E=lambda a,g,z:MC+A((np.cos(a)*.088*g,np.sin(a)*.106*g,z))
    for z,r,g in ((-.014,.0092,1.03),(.004,.0125,1.045),(.022,.0085,1.045)): p.chain(A([E(q,g,z+.003*np.sin(q*3+z*90)) for q in a]),np.full(30,r),k=.004,mat=GOLD)
    for i in range(14): q=i/14*2*np.pi+.1; p.ell(tuple(E(q,1.085,.002)),(.0072,)*3,k=.002,mat=GOLD if i%3 else EMBER) if i%3 else p.chain([E(q,1.05,.002),E(q,1.12,.002)],[.0075,.0055],k=.003,**B0)
    for x in (1,-1):                                                                            # ribs driven in under the ring: the crown of it
        for i,(az,L,o) in enumerate(((66,.215,.085),(84,.255,.105),(101,.235,.115),(118,.190,.105),(136,.150,.090))):
            q=np.radians(az); dr=A((x*np.sin(q),-np.cos(q),0)); b=MC+A((dr[0]*.090,dr[1]*.106,-.004)); L*=rng.uniform(.93,1.06); br=(x,i)==(-1,1)
            c=crv([b-dr*.012,b+dr*o*.45+A((0,0,L*.16)),b+dr*o*.95+A((0,0,L*.52)),b+dr*o*.80+A((0,.006,L*.86)),b+dr*o*.52+A((0,.012,L*1.06))],12); r=np.interp(np.linspace(0,1,12),[0,.2,.75,1],[.0105,.0098,.0062,.0012])
            if br: c=c[:8]; r=r[:8]*np.r_[np.ones(6),.85,.5]
            p.chain(c,r,k=.006,**B0)
    return p
def arm_(side):
    def f():
        rng=np.random.default_rng(31 if side=='Left' else 32); p=LP(); arm(p,side,1.,.50 if side=='Left' else .58,claws=.034,curl=-.05 if side=='Left' else .30,fingers=1.25,rng=rng); return p
    return f
def feet():                                                            # only what a step shows under the hem
    p=LP()
    for sd in ('Left','Right'):
        q=LP(); leg(q,sd,1.,.6,nails=.012); [(p.p.append(r),p.lab.append(l)) for r,l in zip(q.p,q.lab) if l.endswith(('Foot','Toes'))]; c=J[sd+'Foot']; p.cur=sd+'Foot'; p.chain(A([c+A((0,.004,-.012)),c+A((0,.003,.040)),c+A((0,.0,.105)),c+A((0,0,.130))]),[.026,.0215,.0190,.006],k=.012,mat=SKIN)
    return p
def belt():
    rng=np.random.default_rng(7); p=LP(); p.cur='Hips'; a=np.linspace(0,2*np.pi,44); ring=lambda g,z:np.stack([np.sin(a)*(.150+g),-.018-np.cos(a)*(.112+g),1.058+z-.022*np.cos(a)**2+.006*np.sin(3*a)],1)
    p.chain(ring(0,0),np.full(44,.0098),k=.003,mat=SINEW); p.chain(ring(.004,-.019)+rng.normal(0,.0012,(44,3)),np.full(44,.0088),k=.003,mat=SINEW)
    # five tally bones on their cords, and a bundle of the full ones
    for (x,y,z,k,n) in ((.076,-.150,1.030,0,3),(-.200,-.050,1.030,2,2),(.196,-.052,1.030,1,5)):
        for i in range(n):
            o=A(((i-(n-1)/2)*(.020 if k!=1 else .017),-.010*(i%2)-.004,0)); t=A((x,y,z))+o; L=rng.uniform(.115,.165); d=nrm(A((.05*(i-1),-.05,-1.))); p.cur='Cloth_belt_%d_0'%k; p.chain(crv([t+A((0,.006,.030)),t+A((0,-.004,.0)),t+d*.055],6),np.full(6,.0026),k=.002,mat=SINEW); p.cur='Cloth_belt_%d_1'%k if k!=2 else 'Cloth_belt_2_1'; p.bone(t+d*.050,t+d*(.055+L),.0068,1.45,1.35,k=.004)
    return p
# ---------------------------------------------------------------------------------------- Brother Lisle, the crozier
CP=J['Prop_crozier']; CH=nrm((.55,-.563,.617)); CX=A((.185,-.638,-.748)); CX=nrm(CX-CH*np.dot(CX,CH)); CY=np.cross(CX,CH)            # up the staff, the side the crook opens, across
def cz(t,x=0.,y=0.): return CP+CH*t+CX*x+CY*y
def spinepath():
    q=[(-.40,.0),(-.25,-.010),(-.10,-.004),(.05,.003),(.20,-.004),(.36,-.018),(.50,-.022),(.62,-.006),(.715,.045),(.755,.125),(.735,.205),(.675,.258),(.610,.276)]; return crv([(t,x,0) for t,x in q],240)
def crozier():                                                                                  # what is not vertebrae: ferrule, thigh bone, sacrum, the grip, ribs left on him, his skull
    p=LP(); p.cur='Prop_crozier'; rng=np.random.default_rng(12); p.chain(A([cz(-.965),cz(-.86),cz(-.80),cz(-.775)]),[.0022,.0125,.0155,.0185],k=.004,mat=GOLD); p.tor(tuple(cz(-.792)),CH,.0175,.0055,k=.003,mat=GOLD); p.tor(tuple(cz(-.835)),CH,.0140,.0045,k=.003,mat=GOLD)
    p.bone(cz(-.800),cz(-.470),.0150,1.25,1.75,k=.012,bow=CX*.010); [p.ell(tuple(cz(-.462,x*.017)),(.021,.021,.021),k=.008,**B0) for x in (1,-1)]
    for t in (-.52,-.505,-.49): p.tor(tuple(cz(t)),CH,.0215,.0050,k=.003,mat=SINEW)
    p.chain(A([cz(-.452),cz(-.425),cz(-.395)]),[.016,.030,.034],k=.010,**B0)
    for x in (1,-1): p.chain(A([cz(-.395,0,x*.022),cz(-.420,.004,x*.052),cz(-.450,.0,x*.060)]),[.020,.016,.008],k=.014,**B0)
    P=spinepath(); P3=A([cz(*q) for q in P]); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P3,axis=0),axis=1))]
    g=(P[:,0]>-.075)&(P[:,0]<.085); q=P3[g]; tt=np.linspace(0,1,len(q)); p.chain(q[::4],(.0285+.0022*np.sin(tt*60))[::4],k=.004,mat=SINEW)
    for k in range(4):
        ph=k*1.57+.5; ii=np.arange(6 if k%2 else 30,232 if k<2 else 200,5); th=ph+ii*.012*(1 if k%2 else -1.3); rr=np.interp(ii,[0,120,239],[.034,.026,.019]); nx=np.gradient(P3,axis=0)[ii]; nx/=np.linalg.norm(nx,axis=1,keepdims=True); q=P3[ii]+(CY[None]*np.cos(th)[:,None]+np.cross(nx,CY)*np.sin(th)[:,None])*(rr*(1+.10*np.sin(ii*1.3+k)))[:,None]; p.chain(q,(.0040+.0018*np.sin(ii*.31+k*2)),k=.006,mat=SINEW)
    # ribs left on the upper back: broken short, longest under the crook
    for i,t in enumerate(np.linspace(.20,.60,9)):
        k=np.argmin(np.abs(P[:140,0]-t)); c=P3[k]
        for x in (1,-1):
            L=(.045+.075*np.sin(np.pi*(i+1.5)/10.5))*rng.uniform(.62,1.12); q=crv([c+CY*x*.016-CX*.010,c+CY*x*(.030+L*.45)-CX*.018-CH*.004,c+CY*x*(.028+L*.72)+CX*L*.42-CH*(.012+L*.15)],8); p.chain(q,np.interp(np.linspace(0,1,8),[0,.3,.85,1],[.0070,.0064,.0048,.0030]),k=.004,**B0)
    # the head of him, bowed over the light
    e=P3[-1]; R=rot(nrm(CX*.80-CH*.60),nrm(CH*.80+CX*.60)); sc=.86; O=e-R@A((0,.030,.020))*sc; M=R
    q=LP(); q.cur='Prop_crozier'; skullprims(q,A((0,0,0.)),sc,eyes=False); jawprims(q,A((0,.002,-.004))*sc,sc,op=-.020)
    for r,l in zip(q.p,q.lab):
        a=M@A(r[4:7])+O; r=list(r); 
        if r[0]==0: b=M@A(r[7:10])+O; r[4:7]=a; r[7:10]=b; p.p.append(r); p.lab.append(l)
        else: r[4:7]=a; p.p.append(r); p.lab.append(l); ELR[id(r)]=M
    ELM.append((len(p.p)-len(q.p),len(p.p),M)); return p
ELR={}; ELM=[]
def skull_mesh(): pass
def lantern():
    p=LP(); L0,L1=J['Cloth_lantern_0'],J['Cloth_lantern_1']; dn=-CH; a=np.cross(dn,CX); T=lambda x,y,z:L1+CX*x+a*y+dn*z; I_=dict(mat=GOLD); p.cur='Cloth_lantern_0'
    for i in range(3): c=lerp(L0,L1,(i+.4)/3); p.tor(tuple(c),(CX if i%2 else a),.0085,.0028,k=.001,**I_)
    p.cur='Cloth_lantern_1'; p.tor(tuple(T(0,0,.004)),a,.0115,.0032,k=.001,**I_); p.chain(A([T(0,0,.014),T(0,0,.026),T(0,0,.044),T(0,0,.062)]),[.0045,.0120,.0300,.0440],k=.004,**I_)
    for z,R_,r in ((.064,.0445,.0048),(.150,.0430,.0050),(.158,.0380,.0060)): p.tor(tuple(T(0,0,z)),dn,R_,r,k=.002,**I_)
    for i in range(6): q=i/6*2*np.pi; c,s=np.cos(q),np.sin(q); p.chain([T(c*.043,s*.043,.062),T(c*.0475,s*.0475,.106),T(c*.042,s*.042,.152)],[.0034,.0034,.0034],k=.002,**I_)
    p.ell(tuple(T(0,0,.158)),(.034,.034,.034),k=.004,mat=GOLD); p.ell(tuple(T(0,0,.110)),(.0265,.0265,.0330),k=.004,mat=EMBER); p.chain([T(0,0,.186),T(0,0,.206)],[.008,.0014],k=.004,**I_); return p
def vertebrae():
    P=spinepath(); P3=A([cz(*q) for q in P]); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P3,axis=0),axis=1))]; x=.012; rng=np.random.default_rng(77)
    while x<s[-1]-.010:
        u=x/s[-1]; sc=np.interp(u,[0,.35,.75,1],[1.50,1.28,1.02,.80]); c=A([np.interp(x,s,P3[:,i]) for i in range(3)]); c2=A([np.interp(x+.01,s,P3[:,i]) for i in range(3)]); T=nrm(c2-c); t=(c-CP)@CH; back=nrm(np.cross(T,CY)); back=back if np.dot(back,CX)<0 or t>.70 and np.dot(back,CH)>0 else -back
        if t>.6: k=np.array([.64,.115]); o=c-cz(k[0],k[1]); back=nrm(o-T*np.dot(o,T))
        if not -.075<t<.085 or u>.6: put('vert',c,rot(-back+CY*rng.normal(0,.13),T+CY*rng.normal(0,.05)+back*rng.normal(0,.05)),sc*rng.uniform(.93,1.08),{'Prop_crozier':1.})
        x+=.0335*sc
PARTS=dict(breast=(breast,(-.24,-.24,1.00),(.24,.17,1.70),.0028,4400),reliquary=(reliquary,(-.14,-.21,1.20),(.14,.0,1.50),.0016,2800),face=(face,(-.13,-.18,1.54),(.13,.14,1.86),.0018,3800),  mitre=(mitre,(-.30,-.22,1.72),(.30,.30,2.17),.0022,5000),arm_l=(arm_('Left'),(.10,-.50,.82),(.66,.10,1.53),.0024,2000),arm_r=(arm_('Right'),(-.66,-.50,.82),(-.10,.10,1.53),.0024,2000),feet=(feet,(-.26,-.24,-.01),(.26,.10,.24),.0026,900),
  belt=(belt,(-.26,-.24,.78),(.27,.13,1.10),.0022,1600),crozier=(crozier,(-1.10,-1.0,.40),(.02,.36,1.72),.0028,2800),lantern=(lantern,(-.40,-.76,.90),(-.12,-.44,1.24),.0018,1300))
WBLEND=dict(breast=.020,face=.006,arm_l=.010,arm_r=.010,beard=.03); WSMOOTH=dict(breast=6,face=4,arm_l=5,arm_r=5,beard=3,feet=3)
# ------------------------------------------------------------------------------------------------------- the cloth
SHEETS=[]
def hem(u,seed,deep=.14,fine=.035):                                      # 0..1 how much is torn off the edge, by geometry
    r=np.random.default_rng(seed); x=np.linspace(0,1,2049); y=np.zeros(2049)
    for f,a in ((9,.5),(23,.35),(61,.22)): k=r.uniform(0,1,f+2); y+=a*np.interp(x*f,np.arange(f+2),k)
    for _ in range(9): c,w,d=r.uniform(0,1),r.uniform(.004,.020),r.uniform(.4,1.1); y+=d*np.clip(1-np.abs(x-c)/w,0,1)
    return np.interp(u,x,y*deep/1.4)+fine*np.interp(u*173,np.arange(400),r.uniform(0,1,400))
def sheet2(name,P,W,uv,th=.006,seam=False,inner=0): SHEETS.append(dict(name=name,P=P,W=W,uv=uv,th=th,seam=seam,inner=inner))       # inner: the row the inside starts at
def G2(r,c,u0=0.,u1=1.): return np.meshgrid(np.linspace(u0,u1,c),np.linspace(0,1,r))
def cloth():
    SHEETS.clear()
    U,T=G2(13,125); phi=U*360-180; e=hem(U,5,.09,.03); t=T*(1-e*ss(.3,1.,T)); z=np.interp(t,[0,1],[1.075,.002]); x,y=robe_r(phi,z); a=np.radians(phi); f=pipes(phi,1-z/1.075,41,15,.078,w=(.080,.150))*0+robe_f(phi,z)
    P=np.stack([x+np.sin(a)*f,y-np.cos(a)*f,z+.010*np.sin(a*3)*(T<.05)],-1); sheet2('robe',P,robe_w(phi,z),(.004,.430),seam=True,inner=9)
    U,T=G2(16,77); op=np.interp(T,KT,OP); phi=op+(360-2*op)*U; e=hem(U,9,.15,.035); t=T*(1-e*ss(.45,1.,T)); P=cope(phi,t); N_=P-A((0,.018,0)); N_[...,2]=0; N_/=np.linalg.norm(N_,axis=-1,keepdims=True)+1e-9
    f=pipes(phi,t,77,12,.060,top=(.42,.66),w=(.08,.15)); P=P+N_*(f-.010)[...,None]; sheet2('cope',P,cope_w(phi,t),(.434,.742),th=.008,inner=0)
    # the tunic, torn open from the throat to the belt
    U,T=G2(9,49); z=1.512-T*.452; op=np.interp(T,[0,.2,.45,.75,1],[46,60,66,42,14])+5*np.sin(T*17); phi=op+(360-2*op)*U; a=np.radians(phi); rx=np.interp(T,[0,.12,.4,.75,1],[.110,.158,.156,.142,.146]); ry=np.interp(T,[0,.12,.4,.75,1],[.070,.108,.122,.112,.108]); yc=np.interp(T,[0,.5,1],[.010,.030,-.012])
    f=.007*np.sin(phi*.16+T*5)+.005*np.sin(phi*.37-T*9); P=np.stack([np.sin(a)*(rx+f),yc-np.cos(a)*(ry+f),z],-1); W=dict(UpperChest=ss(1.27,1.37,z),Chest=ss(1.14,1.25,z)*(1-ss(1.27,1.37,z)),Spine=ss(1.05,1.12,z)*(1-ss(1.14,1.25,z)),Hips=1-ss(1.05,1.12,z)); sheet2('tunic',P,W,(.746,.850),inner=0)
    # sleeves: wide, hanging, the mouth torn back
    for s,x in (('Left',1),('Right',-1)):
        a_,b,c=J[s+'UpperArm'],J[s+'LowerArm'],J[s+'Hand']; U,T=G2(11,37); e=hem(U,20+x,.09,.03)*ss(.6,1.,T); T_=T*(1-e); path=crv([lerp(a_,b,.12),lerp(a_,b,.6),b,lerp(b,c,.5),lerp(b,c,1.02)],60); i=T_*59; i0=np.clip(i.astype(int),0,58); q=path[i0]+(path[i0+1]-path[i0])*(i-i0)[...,None]
        D=nrm(c-b); up=nrm(A((0,0,1.))-D*D[2]); sd=np.cross(D,up); al=U*2*np.pi+np.pi/2; r=np.interp(T_,[0,.3,.5,.75,1],[.050,.054,.064,.094,.122]); dn=np.clip(-np.sin(al),0,1); ex=np.interp(T_,[0,.4,.7,1],[0,.014,.062,.130])*dn**1.1; f=.022*T_*np.sin(al*5+x)+.012*T_*np.sin(al*9+2)
        P=q+sd*(np.cos(al)*(r*.82+f))[...,None]+up*(np.sin(al)*(r+f))[...,None]-A((0,0,1.))*ex[...,None]; W={}; g=ss(.44,.66,T_); W[s+'UpperArm']=1-ss(.34,.56,T_); W[s+'LowerArm']=ss(.34,.56,T_)*(1-g); n='Cloth_sleeve'+s[0]; d=[]
        for k in range(4): r0,r1=J['%s_%d_0'%(n,k)],J['%s_%d_2'%(n,k)]; v_=r1-r0; h=np.clip(((P-r0)@v_)/(v_@v_),0,1.3); d.append((np.linalg.norm(P-r0-h[...,None]*v_,axis=-1),h))
        iv=np.stack([1/(q_[0]+.012)**3 for q_ in d]); iv/=iv.sum(0)
        for k in range(4):
            h=d[k][1]*2-.5
            for m in range(3): z_=np.clip(1-np.abs(h-m),0,1); z_=np.where((m==0)&(h<0),1,z_); z_=np.where((m==2)&(h>2),1,z_); W['%s_%d_%d'%(n,k,m)]=g*iv[k]*z_
        sheet2('sleeve_'+s[0].lower(),P,W,(.854,.910),seam=True,inner=0)
    # the stole: bleached linen, the count stitched down it
    for x in (1,-1):
        U,T=G2(17,8); e=hem(U,60+x,.05,.012)*ss(.8,1,T)+.10*(x>0); T_=T*(1-e); zz=[1.560,1.520,1.440,1.330,1.200,1.080,.950,.868,.585,.330]; tt=np.linspace(0,1,10); z=np.interp(T_,tt,zz); X=np.interp(T_,tt,[.074,.098,.132,.160,.146,.112,.104,.108,.128,.150]); wd=np.interp(T_,[0,.15,.5,1],[.026,.034,.040,.052]); u=(U-.5)*2; px=x*X+u*wd
        ph=np.degrees(np.arcsin(np.clip(px/np.interp(-z,-A(RT),RX),-.95,.95))); fm=np.max([robe_f(ph+q,z) for q in (-7,-3,0,3,7)],0); fm=.5*fm+.5*fm.mean(1,keepdims=True); aa=np.radians(ph); rob=robe_r(ph,z)[1]-np.cos(aa)*(fm+.026); px=px+np.sin(aa)*(fm+.020)*ss(1.05,.9,z)
        Y=np.interp(T_,tt,[.020,-.040,-.084,-.110,-.128,-.146,0,0,0,0]); Y=np.where(z<1.07,rob,np.where(z<1.2,lerp(rob,Y,ss(1.07,1.2,z)),Y))-.004*np.cos(u*2.6)*(1+T_)
        k=1 if x>0 else 7; g=ss(.93,.76,z); W=dict(Neck=.35*(1-ss(0,.12,T_)),UpperChest=ss(1.27,1.37,z)*(1-.35*(1-ss(0,.12,T_))),Chest=ss(1.14,1.25,z)*(1-ss(1.27,1.37,z)),Spine=ss(1.05,1.12,z)*(1-ss(1.14,1.25,z)),Hips=(1-ss(1.05,1.12,z))*(1-g)); RW=robe_w(ph,z); [W.__setitem__(n_,W.get(n_,0)+q_*(g if n_!='Hips' else 0)) for n_,q_ in RW.items()]; sheet2('stole',np.stack([px,Y,z],-1),W,(.954,.996),th=.005,inner=-1)
INST.clear(); wall(); vertebrae(); cloth(); hair()

# ----------------------------------------------------------------------------------------------------- the surfaces
DS=2.3
KS={**{'skull%d'%i:.45 for i in range(5)},'femur0':.62,'femur1':.62,'cage':.56,'upper':.5,'arm0':.68,'arm1':.62}      # how large a library piece is worn: its grain is drawn to that size
DENS=dict(face=2.0,reliquary=1.7,mitre=1.35,breast=.85,crozier=.85,lantern=1.2,arm_l=1.15,arm_r=1.15,feet=.6,belt=.9,**{'skull%d'%i:1.15 for i in range(5)},knob=1.6,vert=1.7,femur0=.62,femur1=.62,upper=.5,cage=.55,arm0=.95,arm1=.85,candle0=1.1,candle1=1.1,candle2=1.2,candle3=1.)
col=lambda *c:np.array(c,F)[None]; mix=lambda a,b,t:a*(1-t)+b*t
def hsh(a,b,s=0.): q=np.sin(a*127.1+b*311.7+s*74.7)*43758.5453; return q-np.floor(q)
def tally(a,b,cw,ch,seed=0.,keep=.86,wob=None):
    """the count: strokes in fives. a along, b up, metres. -> mask 0..1, a number per group"""
    x,y=a/cw,b/ch; ia,ib=np.floor(x),np.floor(y); fx,fy=x-ia,y-ib; h=hsh(ia,ib,seed); h2=hsh(ia,ib,seed+3.); n=np.where(h2<.80,5,np.floor(1+h2*25%4)); o=np.zeros_like(x); wob=0 if wob is None else wob; top=.90-.10*h; bot=.10+.10*h2
    for k in range(4): c=.17+.165*k+.05*(hsh(ia+k*7.,ib,seed+1)-.5)+(fy-.5)*.10*(hsh(ia,ib+k*5.,seed+2)-.5)+wob; o=np.maximum(o,ss(.050,.022,np.abs(fx-c))*ss(bot-.04,bot+.04,fy)*ss(top+.04,top-.04,fy)*(k<n))
    o=np.maximum(o,ss(.085,.035,np.abs(fy-(.24+.62*fx)-wob))*ss(.02,.07,fx)*ss(.90,.84,fx)*(n>=5)); return (o*(h<keep)).astype(F),h
ZB=[.040]
while ZB[-1]<.285: ZB.append(ZB[-1]+.0135+.0165*((ZB[-1]-.04)/.245)**.8)
ZB=A(ZB)
def tally_rows(a,z,zb,seed=0.,keep=.86,wob=0.,ar=1.12):
    ib=np.clip(np.searchsorted(zb,z)-1,0,len(zb)-2); h_=(zb[ib+1]-zb[ib]); fy=(z-zb[ib])/h_; x=a/(h_*ar)+hsh(ib*3.,ib*1.,seed)*3.; return tally(x,ib+np.clip(fy,.001,.999),1.,1.,seed,keep,wob)
def marks(name,p,gn):                                                    # where the count is cut
    z=np.zeros(len(p),F); wob=(noise(p,260,3.,2)-.5)*.07
    if name=='mitre':
        q=p-MC.astype(F); s=np.sign(q[:,1]); dz=(noise(q*np.array([1,0,0],F)+s[:,None].astype(F),22,2.,2)-.5)*.020; t,h=tally_rows(q[:,0]+.2,q[:,2]+dz,ZB,1.,.84,wob); t=t*ss(.40,.47,noise(q,15,7.,2)); return t*ss(.55,.8,gn[:,1]*s)*ss(.040,.046,q[:,2])*ss(.285,.265,q[:,2]),h
    if name=='face': q=p-HO.astype(F); t,h=tally(q[:,0]+.0500,q[:,2]-.0815,.0200,.0165,5.,.95,wob); return t*(q[:,1]<-.03)*(q[:,2]>.0815)*(q[:,2]<.1145)*(np.abs(q[:,0])<.050),h
    if name[:5]=='skull' and name!='skull4': t,h=tally(p[:,0]+.030,p[:,2]-.098,.060,.042,float(name[5])+1.,2.,wob); return t*(p[:,1]<-.03)*(np.abs(p[:,0])<.030)*(p[:,2]>.098)*(p[:,2]<.140),h
    if name=='crozier': q=p-CP.astype(F); t=q@CH.astype(F); a=np.arctan2(q@CY.astype(F),q@CX.astype(F))*.016; k,h=tally(a+.05,-t,.021,.018,2.,.92,wob); return k*(t<-.545)*(t>-.735),h
    if name=='belt': return (ss(.35,.75,np.sin(p[:,2]*820.+3*np.sin(p[:,0]*70)))*(p[:,2]<.955)).astype(F),z
    return z,z
def height(name,pc,p,w,gn):
    """relief in metres and the masks the paint reads. slots: 0 skin or wax, 1 sinew and hide, 2 bone, 3 ember, 4 gold"""
    s=KS.get(name,1.); q=(p*s).astype(F); a=(lic(p,pc.vol,60*DS*s,3.1,.0060/DS/s,11)-.5)/.105; fib=(lic(p,pc.vol,150*DS*s,9.2,.0024/DS/s,9)-.5)/.105; lump=noise(q,30*DS,5.5,3)-.5; fur=ss(.02,.5,np.abs(a))
    ck=np.abs(noise(q,9*DS,8.8,4)-.5); ck=(1-ss(.002,.011,ck))*ss(.47,.60,noise(q,6*DS,3.9,2)); pit=1-ss(.12,.42,worley(q,95*DS,2.2)[0]); pit=pit*ss(.45,.62,noise(q,14*DS,4.4,2)); wr=np.abs(noise(q,26*DS,2.7,3)-.5); wr=1-ss(.0,.07,wr)
    if name[:5]=='skull':                                                 # the sutures
        wx=(noise(p,95,1.,2)-.5)*.022; su=np.maximum(ss(.0022,.0006,np.abs(p[:,1]+.012+wx))*(p[:,2]>.10),ss(.0022,.0006,np.abs(p[:,0]+wx))*(p[:,1]>-.012)*(p[:,2]>.10)); su=np.maximum(su,ss(.0022,.0006,np.abs(p[:,1]-.062-.5*np.abs(p[:,0])+wx))*(p[:,2]>.06)); ck=np.maximum(ck,su*.9)
    tl,tn=marks(name,p,gn); wax=name[:6]=='candle' or name=='skull4'
    hs=(.0009*lump+.00012*fib) if wax else (.0010*lump+.00045*fib-.0008*wr*ss(.40,.60,noise(q,5*DS,4.4,3))+.0007*(fur-1)*.6); hr=.0007*fib+.0016*lump+.0011*(fur-1); hb=-.0010*ck-.0006*pit+.0016*lump+.00022*fib; hg=.0007*lump-.0005*pit+.0003*np.abs(noise(q,60*DS,6.,2)-.5)
    h=w[:,0]*hs+w[:,1]*hr+w[:,2]*hb+w[:,3]*.0022*lump+w[:,4]*hg-.0015*tl*(w[:,2]+w[:,0]); return h/s,dict(fur=fur,fib=fib,lump=lump,crack=ck,pit=pit,tally=tl,tn=tn,wrinkle=wr)
TINT={'skull0':(1.06,1.06,1.05,.32),'skull1':(.50,.385,.28,.85),'skull2':(.74,.78,.78,.50),'skull3':(.84,.62,.36,.65),'skull4':(.8,.74,.62,.6),'vert':(.97,.95,.90,.5),'cage':(1.02,.96,.86,.45),'knob':(.92,.84,.70,.75),'mitre':(1.16,1.17,1.18,.20),'arm0':(1.,.92,.80,.5),'arm1':(.62,.52,.42,.8)}      # colour of the bone, how stained
EM,HOT=col(1.,.46,.085),col(1.,.74,.30); EYE=[HO+A((x*.0310,-.057,.0415)) for x in (1,-1)]
def castlight(p,gn,r=.055,k=.30):                                         # the heart's light on what stands round it
    d=RELIQ.astype(F)-p; l=np.linalg.norm(d,axis=1); f=np.clip((d/(l[:,None]+1e-6)*gn).sum(1)*.75+.25,0,1); return k*np.exp(-(np.maximum(l-.045,0)/r)**1.5)*f
def paint(name,p,m,w,gn,av):
    s=KS.get(name,1.); q=(p*s).astype(F); fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; n1=noise(q,9,1.1,4)[:,None]; n2=noise(q,55,6.1,3)[:,None]; n3=noise(q,16,2.4,4)[:,None]; W_=[w[:,i:i+1] for i in range(5)]; ck,pt,tl=m['crack'][:,None],m['pit'][:,None],m['tally'][:,None]; T_=TINT.get(name,(1.,.97,.92,.5)); e=np.zeros((len(p),3),F)
    bone=mix(col(.42,.335,.220),col(.76,.68,.535),ss(.30,.66,n1))*col(*T_[:3])*(.82+.26*fib); bone=mix(bone,col(.150,.084,.043),ss(.47,.66,n3)*T_[3]); bone=mix(bone,bone*col(.74,.86,.72),ss(.58,.72,noise(q,12,8.4,3))[:,None]*.45); bone=mix(bone,col(.075,.040,.022),(ck*.9+pt*.5).clip(0,1)*.88); bone=mix(bone,col(.020,.012,.009),tl*.92)
    if name[:5]=='skull': d=ss(.02,.085,p[:,1])[:,None]; bone=bone*(1-.62*d); lo=ss(.055,-.01,p[:,2])[:,None]; bone=mix(bone,bone*col(.62,.48,.36),lo*.7)      # packed in the wall: its back and foot are dark with earth
    if name=='knob': bone=bone*mix(.42,1.,ss(.022,-.018,p[:,1])[:,None])
    if name=='cage': bone=bone*mix(.55,1.,ss(.03,.0,p[:,1])[:,None]*.0+ss(-.55,-.25,p[:,2])[:,None])
    if name[:3]=='arm' and name[3] in '01': bone=mix(bone,col(.050,.031,.024),ss(-.24,-.38,p[:,2])[:,None]*.55)
    if name=='mitre': u=(p[:,2]-MC[2])[:,None]; bone=mix(bone,bone*col(.52,.40,.30),ss(.07,.0,u)*.75); bone=mix(bone,col(.060,.040,.030),ss(.52,.70,noise(p*np.array([1,1,.22],F),42,3.,3))[:,None]*ss(.26,.06,u)*.40)      # old smoke run down it
    if name=='crozier': t=((p-CP.astype(F))@CH.astype(F))[:,None]; bone=mix(bone,col(.060,.040,.028),ss(-.62,-.80,t)*.7)
    hide=mix(col(.032,.015,.011),col(.150,.070,.045),ss(.15,1.,fib)*.7+.3*n2)*(.7+.6*n1)*(.42+.58*m['fur'][:,None])
    gold=mix(col(.23,.125,.030),col(.80,.52,.165),ss(.30,.62,n1*.55+n2*.45)); gold=mix(gold,col(.050,.040,.026),(pt*.6+ss(.56,.70,n3)*.55).clip(0,1)); rg=.34+.30*n2+.25*ss(.56,.70,n3)
    if name in('mitre','reliquary'): gold=mix(gold,col(.90,.60,.20),.45*ss(.35,.75,n2)); rg=rg*.85
    if name in ('face','arm_l','arm_r','feet','breast'):                  # parchment: skin gone to leather on the bone
        sk=mix(col(.185,.140,.100),col(.500,.405,.295),ss(.30,.68,n1))*(.80+.36*n2); sk=mix(sk,col(.145,.062,.045),ss(.50,.68,n3)*.55); sk=mix(sk,col(.055,.032,.024),(m['wrinkle'][:,None]*.45+tl*.9).clip(0,1)); sk=mix(sk,bone*.92,ss(.60,.68,noise(q,13,7.3,3))[:,None]*.75*(name!='arm_l'))
        if name[:3]=='arm': sk=mix(sk,col(.034,.023,.019)*(.7+.9*n2),ss(.44,.60,np.linalg.norm(p-J['LeftUpperArm' if name=='arm_l' else 'RightUpperArm'].astype(F),axis=1))[:,None]*.80)      # the counting fingers black with ink
        if name=='feet': sk=sk*.35
        rs=.70+.14*n2
    elif name[:6]=='candle' or name=='skull4': sk=mix(col(.47,.375,.215),col(.83,.75,.55),ss(.25,.7,n1))*(.88+.2*n2); sk=mix(sk,col(.16,.11,.06),ss(.62,.74,n3)*.35); rs=.36+.15*n2
    else: sk=hide; rs=.8+0*n2
    ember=mix(col(.10,.045,.015),col(.60,.36,.13),n2) if name in('reliquary','lantern') or name[:6]=='candle' else col(.010,.007,.006)*np.ones((len(p),1),F); dark=gold if name[:6]!='candle' and name[:5]!='skull' else col(.012,.010,.009)
    a=W_[0]*sk+W_[1]*hide+W_[2]*bone+W_[3]*ember+W_[4]*dark; r=W_[0]*rs+W_[1]*(.74-.14*fib)+W_[2]*(.60+.18*n2+.12*ck)+W_[3]*.6+W_[4]*(rg if dark is gold else .8); me=(W_[4]*.80*(1-.6*ss(.56,.70,n3)) if dark is gold else 0*W_[4])
    cav=ss(.20,.80,av)[:,None]; a=a*(.24+.76*cav); a=mix(a,a*col(.88,.68,.54),(1-cav)*.6)
    if name=='face': de=np.min([np.linalg.norm(p-c.astype(F),axis=1) for c in EYE],0); k=ss(.0082,.0052,de)*.95*W_[3][:,0]; e+=mix(EM,HOT,ss(.4,1.,k)[:,None])*k[:,None]; g=.10*np.exp(-(np.maximum(de-.006,0)/.0085)**2)*(1-W_[3][:,0]); e+=EM*g[:,None]
    if name=='reliquary': k=W_[3][:,0]*(.20+.62*ss(.45,.85,noise(p,64,2.,3)*1.25)); e+=mix(EM,HOT,ss(.40,.95,k)[:,None])*k[:,None]
    if name=='lantern': k=W_[3][:,0]*(.50+.6*ss(.40,.80,noise(p,60,2.,3)*1.2)); e+=mix(EM,HOT,ss(.45,1.,k)[:,None])*k[:,None]; c=J['Cloth_lantern_1']-CH*.110; d=c.astype(F)-p; l=np.linalg.norm(d,axis=1); g=.16*np.clip((d/(l[:,None]+1e-6)*gn).sum(1),0,1)*(1-W_[3][:,0]); e+=EM*g[:,None]
    if name[:6]=='candle':
        H=(.21,.14,.085,.27)[int(name[6])]; k=W_[3][:,0]*mix(.75,1.,ss(H+.055,H+.020,p[:,2])); e+=mix(EM,HOT,ss(.5,.95,k)[:,None])*k[:,None]; g=.17*np.exp(-np.maximum(H+.004-p[:,2],0)/.013)*W_[0][:,0]; e+=EM*col(1.,1.05,1.3)*g[:,None]
    if name in('breast','reliquary'): g=castlight(p,gn,k=.34 if name=='breast' else .30)*(1-W_[3][:,0]); e+=EM*(a*1.7+.02)*g[:,None]*2.2
    if name=='mitre': g=m['tally']*(m['tn']>.70)*ss(.13,.20,p[:,2]-MC[2])*W_[2][:,0]; e+=EM*(g*.42)[:,None]                 # the latest of the count still burns
    return a,r.ravel(),me.ravel(),e
# ---- cloth: painted at its place on him; U across the piece, V down it
def fold_of(name,U,V):                                                    # how deep in a fold: 0 valley .. 1 ridge
    if name=='robe': ph=U*360-180; z=1.075*(1-V); f=robe_f(ph,np.clip(z,0,1.075)); return ss(-.012,.075,f)
    if name=='cope': op=np.interp(V,KT,OP); f=pipes(op+(360-2*op)*U,V,77,12,.060,top=(.42,.66),w=(.08,.15)); return ss(-.004,.050,f)*ss(.3,.6,V)+.5*ss(.6,.3,V)
    return .5+0*U
def cloth_h(name,p,U,V):
    f1=noise(p*np.array([1,1,.30],F),13,1.6,3)-.5; f2=1-ss(0,.05,np.abs(noise(p*np.array([1,1,.55],F),9,6.6,3)-.5)); fine=noise(p,330,5.,2)-.5; pil=noise(p,120,2.,3)-.5; we=np.sin(p[:,2]*2500)*np.sin((p[:,0]+p[:,1])*2500); sag=np.sin((V*1.0+.10*np.sin(U*41))*95+6*noise(p,5,1.,2))*ss(.52,.66,noise(p,6,8.,2))
    k=dict(stole=.5,cope=1.1).get(name,1.); tl=np.zeros(len(p),F)
    if name=='robe': tl=((np.abs(V-.795)<.0035)|(np.abs(V-.845)<.0035)|((np.abs(V-.82)<.019)&(np.abs(np.sin(U*2.3/.050*np.pi)*.018-(V-.82))<.0042))|((np.abs(V-.82)<.019)&(np.abs(np.sin(U*2.3/.050*np.pi)*.018+(V-.82))<.0042))).astype(F)*ss(.57,.45,noise(p,9,4.,3)+.10*(noise(p,60,1.,2)-.5))
    if name=='stole': tl,_=tally(U*.092+.0015,V*1.28+.01*np.sin(U*4),.0465,.040,4.,.92,(noise(p,160,3.,2)-.5)*.08); tl*=ss(.03,.07,U)*ss(.97,.93,U)*(V>.14)*(V<.92)*ss(.66,.55,noise(p,12,4.,3))
    return .0050*k*f1+.0022*k*f2+.0011*k*sag+.0006*pil+.0005*fine+.00020*we+.0009*tl,dict(f1=f1,crease=f2,fine=fine,pil=pil,we=we,tally=tl,fold=fold_of(name,U,V).astype(F))
def cloth_paint(name,p,U,V,m,gn,av):
    n1=noise(p,4.5,1.1,4)[:,None]; n2=noise(p,48,6.1,3)[:,None]; n3=noise(p,10,2.4,4)[:,None]; th=(1.+.14*m['we']+.40*m['fine']+.30*m['pil'])[:,None]; cr=m['crease'][:,None]; fo=m['fold'][:,None]; met=np.zeros((len(p),1),F); V_=V[:,None]; U_=U[:,None]; tl=m['tally'][:,None]; r=.93+0*n1
    if name=='cope':
        a=mix(col(.050,.007,.011),col(.250,.030,.036),(ss(.25,.75,n1)*.45+fo*.55)); b=np.maximum(ss(.034,.029,U_),ss(.966,.971,U_)); di=np.abs(np.sin(U_*230+V_*88))*np.abs(np.sin(U_*230-V_*88)); wo=ss(.64,.42,n3+.25*n2); g=mix(col(.085,.045,.014),col(.50,.31,.095),ss(.2,.7,di)); a=mix(a,g,b*wo*.92); met=b*wo*.45*ss(.3,.7,di); r=mix(r,.55,b*wo); a=mix(a,col(.110,.078,.055),ss(.62,1.03,V_+.40*(n1-.5))*.60); a=mix(a,col(.045,.030,.024),ss(.50,.20,V_)*.65)
    elif name=='stole':
        a=mix(col(.270,.210,.135),col(.60,.515,.380),ss(.25,.72,n1)*.8+.2*n2); a=mix(a,col(.095,.010,.014),tl*.90); b=ss(.925,.931,V_); a=mix(a,mix(col(.085,.045,.014),col(.48,.30,.09),n2),b*.9); a=mix(a,col(.120,.076,.045),ss(.54,.72,n3)*.55); a=mix(a,col(.075,.050,.034),ss(.70,1.05,V_+.3*(n1-.5))*.55); ed=ss(.10,.04,U_)+ss(.90,.96,U_); a=mix(a,a*.45,ed*.6)
    else:
        a=mix(col(.013,.010,.012),col(.066,.047,.050),(ss(.25,.75,n1)*.45+fo*.55)); a=mix(a,col(.34,.235,.105),tl*.60)
        if name=='robe': a=mix(a,col(.150,.108,.072)*(.7+.6*n2),ss(.84,1.03,V_+.18*(n1-.5))*.72); a=mix(a,col(.060,.066,.046),ss(.60,.74,n3)*ss(.55,.9,V_)*.45); a=mix(a,col(.115,.090,.070),ss(.60,.95,fo)*ss(.45,.65,n3)*.30)      # worn pale on the ridges
        if name[:6]=='sleeve': a=mix(a,col(.120,.086,.056),ss(.84,1.,V_+.14*(n1-.5))*.5)
    a=a*th*(1-.22*cr*(1-fo)); cav=ss(.12,.85,av)[:,None]; a=a*(.26+.74*cav); e=np.zeros((len(p),3),F)
    if name in('tunic','stole'): e+=EM*(a*1.7+.01)*castlight(p,gn,.05,.30)[:,None]*2.
    return a,r.ravel(),met.ravel(),e
