"""The Cinder Caster: a founder from the Pits, still carrying the bell that burst on them. It sits upside down on the back, fused to the shoulders by its own slag and still molten; the ladle dips over the shoulder and throws."""
from anatomy import *
col=lambda *c:np.array(c,np.float32)[None]; mix=lambda a,b,t:a*(1-t)+b*t
NAME='cinder_caster'; FOOT=.22; MATERIALS=('Flesh','Leather')
def CLAYFN(k,v,m,c):                                       # clay colours per piece (slots mean other things in the cup and the gear)
    T=dict(body=[(.30,.20,.17),(.12,.10,.09),(.60,.52,.40),(1.,.45,.08),(.09,.085,.09)],head=[(.34,.19,.16),(.16,.05,.04),(.62,.53,.40),(1.,.45,.08),(.09,.085,.09)],sac=[(1,.45,.08)]*5,cup=[(.09,.085,.09),(.16,.15,.15),(.34,.24,.12),(1.,.45,.08),(.13,.09,.07)],gear=[(.09,.085,.09),(.20,.19,.19),(.25,.17,.11),(1.,.45,.08),(.14,.095,.07)])[k]; return m@np.array(T,np.float32)
CLAYCLOTH=(.15,.10,.075)
N,HD,UC,S0,HI=J['Neck'],J['Head'],J['UpperChest'],J['Spine'],J['Hips']; O=HD+V(0,.004,.004); PR=J['Prop_hand_r']
nrm=lambda v:np.asarray(v,float)/np.linalg.norm(v)
AX=nrm((.24,.27,1.)); CM=V(.070,.375,1.800); E1=nrm(np.cross(AX,V(0,1.,0))); E1=E1 if E1[0]>0 else -E1; E2=np.cross(AX,E1); E2=E2 if E2[1]>0 else -E2     # the bell: its axis, the middle of its mouth, across, back
PT=np.array([0,.012,.030,.055,.090,.14,.20,.28,.36,.405,.435,.452]); PRr=np.array([.292,.300,.290,.264,.236,.212,.196,.184,.174,.158,.122,.060])       # its profile from the lip down to the crown
rad=lambda t:np.interp(t,PT,PRr); cup_=lambda a,t,r=0.:CM-AX*t+(E1*np.cos(a)+E2*np.sin(a))*(rad(t)+r)
def disc(p,c,u,r,h,**k): u=nrm(u); p.ell(c,(r,r,h),pitch=np.arccos(np.clip(u[2],-1,1)),yaw=np.arctan2(u[0],-u[1]),**k)
def strap(p,pts,side,wd,th,k=.006,mat=DARK,n=13,cur=None):                    # a flat band: three cords side by side, melted together
    q=crv(pts,n) if n else A(pts); T=np.gradient(q,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True); s=side if np.ndim(side)==2 else np.tile(side,(len(q),1)); s=s-T*(s*T).sum(1,keepdims=True); s/=np.linalg.norm(s,axis=1,keepdims=True)
    for o in (-1,-.33,.33,1):
        for i in range(len(q)-1):
            if cur: p.cur=cur(q[i])
            p.cone(q[i]+s[i]*o*wd*.5,q[i+1]+s[i+1]*o*wd*.5,th*(.9 if abs(o)==1 else 1.),th*(.9 if abs(o)==1 else 1.),k=k,mat=mat)
def run(p,pts,r0,rng,mat=DARK,k=.014,n=12,drop=1.35,cur=None):                # a tongue of slag: swollen where it stopped
    q=crv(pts,n); t=np.linspace(0,1,n); r=r0*(1.05-.35*np.sin(t*np.pi*.9)+(drop-.95)*np.exp(-((t-.94)/.10)**2))*(1+rng.normal(0,.07,n))
    for i in range(n-1):
        if cur: p.cur=cur(q[i])
        p.cone(q[i],q[i+1],r[i],r[i+1],k=k,mat=mat)
def body():
    rng=np.random.default_rng(31); p=LP(); torso(p,.50,1.30,ribs=8,rng=rng); neck(p,.40,1.55); arm(p,'Left',.45,1.10,claws=.010,curl=.35,rng=rng); arm(p,'Right',.38,1.42,claws=.008,rng=rng)
    for s in('Left','Right'): leg(p,s,.40,1.20,toes=0,rng=rng)
    # the yoke of muscle a life of carrying makes: the head has sunk between the shoulders
    for x,sd in((1,'Left'),(-1,'Right')):
        SH=J[sd+'UpperArm']; p.cur='UpperChest'; p.ell(V(x*.095,.045,1.555),(.100,.075,.062),k=.050,mat=SKIN); mus(p,[(x*.045,N[1]+.055,N[2]+.060),(x*.120,.045,1.600),(SH[0]+x*.004,SH[1]+.012,SH[2]+.046)],.044,k=.034,a=.75,b=.6); p.ell(V(x*.10,.115,1.40),(.095,.055,.130),k=.050,mat=SKIN)
        p.cur=sd+'UpperArm'; p.ell(SH+V(x*.018,0,-.004),(.060,.064,.062),k=.045,mat=SKIN); p.cur='UpperChest'; mus(p,[(x*.085,-.055,1.485),(x*.140,-.052,1.500),(SH[0]+x*.020,SH[1]-.026,SH[2]-.030)],.028,k=.040,a=.6,b=.6)
    p.cur='Spine'; p.ell(V(0,.010,1.150),(.150,.100,.110),k=.050,mat=SKIN)
    # skin gone over the lower ribs on the right
    p.cur='UpperChest'; C=V(-.088,-.100,1.292); p.ell(C,(.050,.028,.062),k=.014,mat=SINEW,op=1)
    for i in range(4): p.chain(crv([C+V(-.054,.028,.052-.030*i),C+V(-.006,-.008,.038-.030*i),C+V(.050,-.004,.026-.030*i)],7),np.array([.0060,.0072,.0074,.0070,.0070,.0072,.0060])*(1 if i!=2 else .85),k=.004,mat=BONE)
    def br(p,s):                                            # breeches: heavy cloth, bagged at the knee, into the boots
        x=1 if s=='Left' else -1; a,b,c=J[s+'UpperLeg'],J[s+'LowerLeg'],J[s+'Foot']; p.cur=s+'UpperLeg'; q=crv([a+V(-x*.020,.014,-.030),lerp(a,b,.45)+V(x*.010,.004,0),b+V(x*.006,.006,.045)],8); p.chain(q,np.array([.092,.096,.093,.088,.083,.079,.078,.081]),k=.030,mat=SINEW)
        p.cur=s+'LowerLeg'; q2=crv([b+V(0,.010,.02),lerp(b,c,.22)+V(0,.016,0),lerp(b,c,.44)+V(0,.010,0)],6); p.chain(q2,np.array([.080,.086,.088,.082,.070,.058]),k=.022,mat=SINEW)
        for i in range(9):
            t=rng.uniform(0,2*np.pi); w_=rng.uniform(.6,1.5)*rng.choice((-1,1)); zc=b[2]+rng.uniform(-.17,.07); p.cur=s+('LowerLeg' if zc<b[2] else 'UpperLeg'); cc=lerp(b,c,(b[2]-zc)/.46) if zc<b[2] else lerp(b,a,(zc-b[2])/.47); tt=np.linspace(0,1,6); q=np.stack([cc[0]+np.cos(t+w_*tt)*.082,cc[1]+.010+np.sin(t+w_*tt)*.085,zc+.030*np.sin(tt*np.pi)*rng.choice((-1,1))+.025*tt],1); p.chain(q,np.array([.004,.008,.0105,.010,.008,.004]),k=.012,mat=SINEW)
    br(p,'Left'); br(p,'Right'); p.cur='Hips'; p.ell(HI+V(0,.010,-.010),(.168,.122,.085),k=.040,mat=SINEW)
    # slag: it came over the lip, across the shoulders and down the left arm, and set
    ua,la,ha=J['LeftUpperArm'],J['LeftLowerArm'],J['LeftHand']; d1=nrm(la-ua); d2=nrm(ha-la); up1=np.cross(d1,V(0,1.,0)); up1*=-1 if up1[2]<0 else 1; f=V(0,1.,0); cur=lambda q:'LeftUpperArm' if q[0]>.225 and np.dot(q-la,d1)<0 else 'LeftLowerArm' if q[0]>.30 else 'LeftShoulder' if q[0]>.13 else 'UpperChest'
    M=dict(mat=DARK)
    p.cur='UpperChest'; p.ell(V(.055,.135,1.575),(.120,.075,.075),k=.040,**M); p.ell(V(.130,.085,1.590),(.085,.080,.050),k=.035,**M); p.ell(V(-.085,.150,1.545),(.095,.060,.060),k=.035,**M); p.ell(V(.02,.175,1.42),(.130,.050,.130),k=.040,**M); p.cur='LeftShoulder'; p.ell(V(.185,.030,1.575),(.070,.085,.038),k=.030,**M)
    p.cur='LeftUpperArm'; p.ell(ua+up1*.030+d1*.030,(.068,.076,.052),k=.028,**M); p.ell(ua+up1*.026+d1*.105+f*.010,(.056,.066,.058),k=.024,**M); p.ell(ua+up1*.014+d1*.185-f*.012,(.044,.054,.048),k=.022,**M)
    p.cur='LeftLowerArm'; [p.ell(la+d2*t+up1*a+f*b,(r,r*1.05,r),k=.020,**M) for t,a,b,r in((-.010,.018,.022,.042),(.045,.012,.004,.054),(.105,.004,-.010,.062),(.165,.000,.008,.066),(.225,-.004,-.006,.062),(.270,-.002,.004,.054))]
    p.cur='LeftHand'; [p.ell(ha+q,(r,r*1.15,r),k=.018,**M) for q,r in((d2*.012,.054),(d2*.050+V(.004,-.014,.010),.049),(d2*.082+V(.006,.016,.012),.038))]
    def clinker(o,ax,L,R,n,bone):                           # it cooled in plates and broke at every joint: slabs lying over each other like scales of bark
        g=nrm(np.cross(ax,f)); 
        for _ in range(n):
            t=rng.uniform(0,L); a=rng.uniform(0,2*np.pi); u=f*np.cos(a)+g*np.sin(a); r_=R(t); c=o+ax*t+u*(r_-.004); s_=rng.uniform(.018,.034); p.cur=bone(t); disc(p,c,nrm(u+ax*rng.uniform(-.35,.05)+rng.normal(0,.12,3)),s_,rng.uniform(.009,.014),k=.0045,mat=DARK)
    clinker(la,d2,.285,lambda t:np.interp(t,[0,.05,.16,.28],[.050,.056,.066,.054]),34,lambda t:'LeftLowerArm'); clinker(ha,d2,.090,lambda t:.050,9,lambda t:'LeftHand')
    for _ in range(34): a=rng.uniform(-1.6,1.6); L=rng.uniform(-.02,.20); off=up1*np.cos(a)+f*np.sin(a); p.cur='LeftUpperArm' if L>.01 else 'LeftShoulder'; disc(p,ua+d1*L+off*(.078-.09*max(L,0)),nrm(off-d1*.25+rng.normal(0,.12,3)),rng.uniform(.022,.040),rng.uniform(.013,.021),k=.0045,mat=DARK)
    for _ in range(22): x=rng.uniform(-.13,.17); y=rng.uniform(.02,.17); p.cur='UpperChest'; z_=1.632-1.2*max(0,y-.09)-.35*max(0,abs(x-.05)-.07); disc(p,V(x,y,z_),nrm((x*1.2,(y-.06)*5,1.)+rng.normal(0,.15,3)),rng.uniform(.024,.044),rng.uniform(.012,.020),k=.005,mat=DARK)
    for i in range(9):                                      # its edge: tongues, each stopped somewhere else
        a=(-1.45,-1.15,-.62,-.40,.05,.52,.78,1.20,1.46)[i]; off=up1*np.cos(a)+f*np.sin(a); L=(.19,.25,.17,.235,.26,.18,.255,.22,.16)[i]; run(p,[ua+d1*.03+off*.066,ua+d1*L*.6+off*.066,ua+d1*L+off*(.052-.05*max(0,L-.2))],(.022,.015,.024,.014,.020,.016,.023,.015,.020)[i],rng,k=.026,n=8,drop=1.2,cur=cur)
    for x,L,r in((.052,.16,.024),(.088,.06,.017),(.128,.21,.026),(.172,.10,.020)): run(p,[V(x+.01,.010,1.600),V(x+.004,-.078,1.540),V(x-.004,-.118+.012*(x>.1),1.480-L)],r,rng,k=.026,drop=1.2,cur=lambda q:'UpperChest')     # over the collarbone, down the breast
    p.cur='UpperChest'; p.ell(V(.01,.165,1.34),(.115,.045,.120),k=.035,mat=DARK)
    for x,z1,r in((-.112,1.20,.030),(-.062,1.27,.022),(-.018,1.13,.034),(.050,1.19,.026),(.105,1.10,.032)): run(p,[V(x*.8,.185,1.42),V(x*.95,.166,1.32),V(x*1.03,.120,z1)],r,rng,k=.032,drop=1.2,cur=lambda q:'UpperChest' if q[2]>1.20 else 'Spine')
    for y,z1,r in((-.045,1.45,.020),(.008,1.36,.026),(.058,1.42,.021)): run(p,[V(-.075,.110,1.600),V(-.150,y*.8+.02,1.600),V(-.236,y,z1)],r,rng,k=.026,drop=1.2,cur=lambda q:'RightUpperArm' if q[0]<-.215 else 'RightShoulder' if q[0]<-.12 else 'UpperChest')
    # the throat torn open round the sac: burnt skin drawn back from it, cords left across
    p.cur='UpperChest'; TC=V(0,-.090,1.530); p.ell(TC,(.074,.055,.064),k=.014,mat=RAW_,op=1); a=np.linspace(0,2*np.pi,25); r=1+.08*np.sin(3*a+1)+.06*np.sin(7*a)+rng.normal(0,.03,25); r[-1]=r[0]; p.chain(np.stack([np.cos(a)*.082*r,-.098+.030*np.abs(np.cos(a))-.012*np.minimum(np.sin(a),0),1.530+np.sin(a)*.070*r],1),.0085+.003*np.sin(5*a+2),k=.010,mat=SKIN)
    for x0,x1 in((-.052,-.030),(.040,.058),(.006,-.010)): p.cur='UpperChest'; p.chain(crv([V(x0,-.070,1.610),V((x0+x1)/2,-.148,1.535),V(x1,-.116,1.455)],8),np.array([.0070,.0046,.0036,.0032,.0032,.0036,.0046,.0070])*(1 if abs(x0)>.02 else .8),k=.006,mat=SKIN)
    return p
RAW_=SKIN
OF=V(0,-.034,-.030)                                        # the head carried low and forward
def head_():
    p=LP(); O0=J['Head'].copy(); J['Head']=O0+OF; head(p,1.0,nose=0.,mouth=1.05,lips=0.,brow=1.15,ears=.55,eye=1.,seed=8); J['Head']=O0; Q=O+OF; rng=np.random.default_rng(4); T=lambda x,y,z:Q+V(-x,y,z); X=lambda x,y,z:V(-x,y,z); M=dict(mat=DARK)
    p.cur='Head'; p.ell(T(-.0345,-.094,.030),(.0170,.0120,.0110),k=.010,mat=SINEW,op=1); [p.chain(crv([T(-.066,-.050+.004*i,.012-.009*i),T(-.054,-.070,-.010-.008*i),T(-.040,-.080,-.030-.006*i)],6),np.full(6,.0030),k=.004,mat=SINEW) for i in range(5)]     # the cheek burnt down to its strings
    # slag over the crown, down across the left eye and cheek: it set there like a helm
    p.cur='Head'; p.ell(T(.012,.030,.126),(.0880,.1010,.0860),k=.008,**M); p.ell(T(.024,-.040,.122),(.0650,.0690,.0560),k=.016,**M); p.ell(T(.046,-.058,.060),(.0430,.0450,.0500),k=.022,**M); p.ell(T(.056,-.036,.012),(.0330,.0500,.0520),k=.022,**M); p.ell(T(.046,.060,.060),(.0560,.0640,.0800),k=.030,**M); p.ell(T(-.030,.060,.080),(.0560,.0620,.0800),k=.030,**M)
    q=crv([T(-.082,.030,.020),T(-.080,-.004,.074),T(-.064,-.058,.096),T(-.034,-.094,.098),T(-.008,-.106,.080),T(.004,-.112,.052),T(.010,-.110,.020),T(.030,-.098,-.006),T(.050,-.074,-.040),T(.062,-.040,-.062)],30); p.chain(q,.0095+.0030*np.sin(np.arange(30)*1.1)+rng.normal(0,.0012,30),k=.012,**M)      # its edge, rolled where it stopped
    for q,r in(([(-.052,-.064,.110),(-.058,-.070,.076),(-.056,-.068,.052)],.0120),([(-.006,-.100,.090),(-.004,-.112,.050),(-.001,-.112,.012)],.0130),([(.046,-.082,.010),(.048,-.080,-.030),(.044,-.076,-.066)],.0140)): run(p,[T(*c) for c in q],r,rng,k=.016,n=8,drop=1.3,cur=lambda z:'Head')
    for _ in range(15): a=rng.uniform(-.6,3.6); h_=rng.uniform(.25,1.); e=V(np.cos(a)*np.sqrt(1-h_*h_*.9),np.sin(a)*np.sqrt(1-h_*h_*.9),h_); disc(p,T(.010,.026,.118)+e*A((.084,.098,.084)),nrm(e+rng.normal(0,.12,3)),rng.uniform(.018,.034),rng.uniform(.006,.010),k=.004,mat=DARK)
    c=T(.035,-.104,.0465); p.ell(c,(.0165,.0220,.0050),k=.004,mat=EMBER,op=1,yaw=-.35); p.chain([c+X(.012,.002,.001),c+X(.024,.016,.006),c+X(.036,.036,.002)],[.0036,.0026,.0014],k=.003,mat=EMBER,op=1); p.chain([c+X(.006,.0,.004),c+X(.010,.002,.020),c+X(.004,.012,.036)],[.0026,.0020,.0010],k=.003,mat=EMBER,op=1); p.chain([c+X(-.004,.0,-.003),c+X(.002,.002,-.020)],[.0024,.0012],k=.003,mat=EMBER,op=1)
    p.ell(c+V(0,.020,0),(.022,.011,.012),k=.002,mat=EMBER)      # where the eye was, it is still hot
    p.cur='Head'; p.ell(T(0,-.040,-.030),(.0230,.0240,.0230),k=.006,mat=EMBER)                                                                                                               # what it swallowed
    return p
def cup():
    rng=np.random.default_rng(12); p=LP(); p.cur='UpperChest'; TT=np.arange(0,.452,.0125)
    for t in TT: p.tor(CM-AX*t,AX,rad(t)-.004,.0190 if t<.03 else .0135,k=.016,mat=BONE)
    p.chain([CM-AX*t for t in(.30,.36,.40)],[rad(t)-.012 for t in(.30,.36,.42)],k=.010,mat=BONE); disc(p,CM-AX*.10,AX,.235,.050,k=.010,mat=EMBER)                                                                        # solid below the melt
    for t,r in((.062,.0055),(.078,.0040),(.092,.0055),(.205,.0044),(.219,.0056),(.340,.0056),(.356,.0040)): p.tor(CM-AX*t,AX,rad(t)+.011,r,k=.003,mat=BONE)                                 # moulding wires
    for i in range(6):                                      # the crown it hung by, now underneath
        a=i/6*2*np.pi+.2; e=E1*np.cos(a)+E2*np.sin(a); p.chain(crv([CM-AX*.430+e*.085,CM-AX*.500+e*.100,CM-AX*.530+e*.030],7),np.full(7,.0185),k=.008,mat=BONE)
    [p.tor(CM-AX*t,AX,rad(t)+.013,.0125,k=.005,mat=SINEW) for t in(.262,.281)]                                                                                                               # an iron hoop
    disc(p,CM-AX*.046,AX,.268,.018,k=.008,mat=EMBER)
    for i in range(22):                                     # clinker rafts on the melt
        a=rng.uniform(0,2*np.pi); r=.245*np.sqrt(rng.random()); disc(p,CM-AX*(.032+.008*rng.random())+(E1*np.cos(a)+E2*np.sin(a))*r,nrm(AX+rng.normal(0,.12,3)),rng.uniform(.030,.070),rng.uniform(.010,.018),k=.006,mat=SKIN)
    # broken: a bite out of the lip where the head is, another behind, the cracks that ran from them
    A0=np.arctan2(-1.,-.45)
    for da,t,r in((0,.0,.075),(.28,.012,.062),(-.26,.018,.066),(.08,.060,.050),(-.46,-.006,.042)): p.ell(cup_(A0+da,t,-.01),(r,r,r*.95),k=.004,mat=BONE,op=1)
    A1=1.15
    for da,t,r in((0,.0,.060),(.17,.008,.045),(-.14,.034,.036),(.05,.055,.030)): p.ell(cup_(A1+da,t),(r,r,r),k=.003,mat=BONE,op=1)
    for a0,t0,n,sg in((A1,.080,8,1),(A0+.36,.050,6,1),(2.7,-.01,10,-1),(-.45,-.01,5,1)):
        a,t=a0,t0; q=[cup_(a,t,.010)]
        for _ in range(n): a+=rng.uniform(-.13,.16)*sg; t+=rng.uniform(.018,.040); q.append(cup_(a,min(t,.38),.010))
        p.chain(q,np.linspace(.0120,.0040,len(q)),k=.003,mat=EMBER,op=1)
    for a,L,r in((A0-.12,.21,.034),(A0+.10,.30,.030),(A0+.34,.17,.032),(A1-.05,.25,.032),(A1+.16,.13,.026),(.30,.30,.030),(.48,.17,.026),(-.42,.26,.034),(-.62,.15,.026),(2.35,.33,.034),(2.56,.16,.026),(3.4,.22,.030)):       # it boils over, in sheets that end in tongues
        t=np.linspace(0,1,9); w_=rng.uniform(-.12,.12)
        for j in(-1,0,1):
            Lj=L*(1. if j==0 else rng.uniform(.35,.62)); q=[CM-AX*.036+(E1*np.cos(a)+E2*np.sin(a))*(.250)]+[cup_(a+w_*x+j*.085*(1-.45*x),-.016+Lj*x**1.15,.012-.004*x) for x in t]; rr=r*(1. if j==0 else .74)*np.r_[.50,.66,.72-.22*t[1:]**.6+.30*np.exp(-((t[1:]-.97)/.12)**2)]; p.chain(q,rr*(1+rng.normal(0,.05,10)),k=.022,mat=SKIN)
    return p
def links(p,pts,R=.0165,r=.0048,cur=None):
    q=crv(pts,60); d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]; n=int(d[-1]/(R*1.62)); 
    for i in range(n+1):
        c=np.array([np.interp(d[-1]*i/n,d,q[:,k]) for k in range(3)]); c2=np.array([np.interp(d[-1]*min(i/n+.02,1),d,q[:,k]) for k in range(3)]); T=nrm(c2-c+1e-6); s=nrm(np.cross(T,V(.2,-1.,.1))); ax=s if i%2 else nrm(np.cross(T,s)); 
        if cur: p.cur=cur(c)
        t=np.linspace(0,2*np.pi,11); b=np.cross(ax,T); p.chain([c+T*np.cos(k)*R+b*np.sin(k)*R*.66 for k in t],np.full(11,r),k=.0008,mat=SINEW)
def gear():
    rng=np.random.default_rng(6); p=LP()
    # the ladle: a pouring ladle, its iron twisted, the grip bound in hide
    p.cur='Prop_hand_r'; S=lambda y,x=0.,z=0.:PR+V(x,y+.020,z); p.chain([S(-.170),S(-.10),S(.0),S(.12)],[.0125,.0132,.0135,.0128],k=.004,mat=DARK)
    for i in range(17): y=-.165+.0172*i; p.tor(S(y),nrm((.25*(1 if i%2 else -1),1.,.1)),.0115,.0042,k=.003,mat=DARK)
    p.tor(S(-.196),(1.,0,0),.0170,.0055,k=.003,mat=SINEW); p.chain(crv([S(.11),S(.24,0,.002),S(.36,0,.004),S(.425,-.004,-.006)],14),np.r_[.0110,np.full(12,.0100),.0125],k=.003,mat=SINEW)
    for s in(0,np.pi): t=np.linspace(0,1,22); p.chain(np.stack([PR[0]+np.cos(s+t*14)*.0064,PR[1]+.145+t*.235,PR[2]+.002+np.sin(s+t*14)*.0064],1),np.full(22,.0068),k=.002,mat=SINEW)
    u=nrm((.34,-.16,.92)); BC=S(.520,-.012,-.020); disc(p,BC-u*.012,u,.0920,.0780,k=.006,mat=SINEW); p.ell(BC+u*.070,(.115,.115,.115),k=.003,mat=SINEW,op=1); p.ell(BC-u*.004,(.0770,.0770,.0640),k=.004,mat=EMBER,op=1)
    a1=nrm(np.cross(u,(0,1.,0))); a2=np.cross(u,a1); lip=BC+u*.004; p.tor(lip-u*.004,u,.0865,.0085,k=.004,mat=SINEW); p.ell(lip-a1*.090+u*.004,(.024,.024,.014),k=.012,mat=SINEW); disc(p,lip-u*.012,u,.0800,.0110,k=.004,mat=EMBER)
    [disc(p,lip-u*.005+(a1*np.cos(t)+a2*np.sin(t))*.046*r,nrm(u+rng.normal(0,.1,3)),.027*s,.0070,k=.004,mat=SKIN) for t,r,s in((.4,1.,1.),(2.1,.9,1.2),(3.6,1.1,.8),(5.1,.7,1.))]
    for t,L in((2.6,.070),(3.3,.100),(3.9,.050),(.6,.045)): b=a1*np.cos(t)+a2*np.sin(t); run(p,[lip-u*.004+b*.070,lip+b*.091+u*.004,lip+b*.092-u*L*.5,lip+b*.072-u*L],.0120,rng,mat=SKIN,k=.007,n=8)
    p.chain(crv([S(.415,-.002,-.004),lip+V(0,-.088,0)-u*.030,lip+V(0,-.072,0)-u*.056],7),np.full(7,.0110),k=.008,mat=SINEW); [p.ell(lip+V(x,-.089,0)-u*.030,(.0060,)*3,k=.002,mat=SINEW) for x in(-.017,.017)]
    # right forearm: a guard of hide, two straps; boots like anvils
    b,c=J['RightLowerArm'],J['RightHand']; d,f,o,L=frame(b,c); p.cur='RightLowerArm'; p.chain(crv([b+d*.060,b+d*.13,b+d*.21,b+d*.262],8),np.array([.0545,.0560,.0550,.0520,.0475,.0425,.0385,.0375]),k=.006,mat=DARK)
    for t,r in((.068,.0530),(.262,.0365)): p.tor(b+d*t,d,r,.0070,k=.005,mat=DARK)
    for t,r in((.105,.0550),(.190,.0475)): p.tor(b+d*(t-.007),d,r,.0055,k=.003,mat=DARK); p.tor(b+d*(t+.007),d,r,.0055,k=.003,mat=DARK); q=b+d*t+f*(r+.004); p.tor(q,f,.0120,.0034,k=.001,mat=SINEW)
    for s in('Left','Right'):
        x=1 if s=='Left' else -1; b,c,t=J[s+'LowerLeg'],J[s+'Foot'],J[s+'Toes']; p.cur=s+'LowerLeg'; q=crv([lerp(b,c,.40)+V(0,.012,0),lerp(b,c,.66)+V(0,.012,0),lerp(b,c,.95)+V(0,.006,0)],8); p.chain(q,np.array([.069,.070,.068,.064,.060,.057,.055,.056]),k=.012,mat=DARK)
        for z_,r in((.425,.073),(.445,.071)): e=lerp(b,c,z_)+V(0,.012,0); p.tor(e,nrm(c-b),r-.004,.0085,k=.006,mat=DARK)
        for i in range(7): z_=rng.uniform(.50,.98); e=lerp(b,c,z_)+V(0,.010,0); p.tor(e,nrm(V(rng.uniform(-.35,.35),rng.uniform(-.4,.4),1.)),.0575+.008*(1-z_),.0065,k=.010,mat=DARK)
        for z_ in(.62,): e=lerp(b,c,z_)+V(0,.011,0); [p.tor(e+V(0,0,h),nrm(c-b),.0650,.0060,k=.003,mat=DARK) for h in(-.007,.007)]; p.tor(e+V(x*.058,-.030,0),nrm((x,-.5,0)),.0125,.0036,k=.001,mat=SINEW)
        p.cur=s+'Foot'; p.ell(V(c[0],c[1]+.022,.058),(.050,.060,.060),k=.024,mat=DARK); p.ell(V(c[0]+x*.002,c[1]-.040,.062),(.050,.075,.052),k=.026,mat=DARK); p.ell(V(c[0],c[1]-.020,.012),(.056,.100,.020),k=.008,mat=DARK)
        p.cur=s+'Toes'; p.ell(V(t[0]-x*.002,t[1]-.004,.040),(.054,.066,.044),k=.022,mat=DARK); p.ell(V(t[0]-x*.002,t[1]-.018,.040),(.0555,.0620,.0430),k=.006,mat=SINEW); p.ell(V(t[0],t[1]+.002,.012),(.060,.075,.018),k=.006,mat=DARK)
    # what holds the bell on: chains over both shoulders to the belt; the right one has parted
    ucur=lambda q:'UpperChest' if q[2]>1.20 else 'Spine' if q[2]>1.10 else 'Hips'
    links(p,[cup_(-1.05,.275,.034),V(.118,.105,1.660),V(.112,.0,1.660),V(.108,-.100,1.560),V(.100,-.160,1.42),V(.082,-.166,1.25),V(.060,-.172,1.085)],R=.020,r=.0060,cur=ucur)
    links(p,[cup_(-2.10,.275,.030),V(-.120,.120,1.640),V(-.126,.010,1.655),V(-.122,-.085,1.580),V(-.118,-.128,1.460),V(-.120,-.142,1.400)],R=.020,r=.0060,cur=ucur)
    a=np.linspace(0,2*np.pi,34); p.cur='Hips'
    for h in(-.016,-.005,.006,.017): p.chain(np.stack([np.cos(a)*.182,np.sin(a)*(.137+.020*(np.sin(a)<0))-.006,1.062+h+.012*np.sin(a+.8)],1),np.full(34,.0074),k=.005,mat=DARK)
    p.tor(V(.060,-.172,1.062),nrm((.1,-1.,0)),.0190,.0062,k=.002,mat=SINEW)
    for s in(1,-1): p.cur='Hips'; p.chain(crv([V(.182+.010*s,-.075,1.150),V(.192-.012*s,-.082,1.05),V(.196+.004*s,-.086,.93),V(.200+.020*s,-.090,.86),V(.200+.004*s,-.092,.800)],9),np.array([.0060,.0062,.0064,.0068,.0085,.0080,.0074,.0078,.0066]),k=.003,mat=SINEW)      # tongs through the belt
    p.ell(V(.196,-.086,.935),(.011,.013,.011),k=.003,mat=SINEW); return p
def sac():
    p=LP(); p.cur='UpperChest'; p.ell(V(0,-.061,1.534),(.085,.085,.075),k=.002,mat=EMBER); return p
PREVIEW=dict(sac=(sac,(-.12,-.2,1.4),(.12,.1,1.65),.005,900))
# ------------------------------------------------ the apron: one hide from the breast to the shins, burnt through, and a flap behind
def cloth():
    G=globals()
    def body_y(z): return np.interp(z,[.95,1.05,1.15,1.28,1.38],[-.150,-.152,-.134,-.140,-.138])
    def hide(z0,z1,w0,wW,w1,u0,u1,ph,back=False,rows=22,cols=33,off=.010):
        U,T=grid(rows,cols); s=(U-.5)*2; z=z0+(z1-z0)*T; tw=np.clip((z-1.06)/(z0-1.06+1e-6),0,1) if z0>1.08 else 0*z; tb=np.clip((1.06-z)/(1.06-z1),0,1); half=np.where(z>1.06,wW+(w0-wW)*tw**1.3,wW+(w1-wW)*tb**.8)      # half width as an angle round the body
        fo=(.62*np.sin(4.1*s+ph+.5*T)+.38*np.sin(7.3*s-1.7*ph+.8*T))*tb**.8*(.6+.6*np.abs(s)); R=.180+.062*tb+.020*fo; Ry=(.152+.050*tb+.030*fo); a=s*half; X=np.sin(a)*R; Y=np.where(z>1.06,body_y(np.clip(z,.95,1.38))+ (1-np.cos(a))*.130,-.006-np.cos(a)*(Ry+.004)); k=ss(1.02,1.12,z); Y0=-.006-np.cos(a)*(Ry+.004); Y1=body_y(np.clip(z,.95,1.38))+(1-np.cos(a))*.130; Y=Y0*(1-k)+Y1*k-off
        z=z+.020*np.sin(3*a+ph)*T-.045*(1-np.cos(a*1.2))*tb; edge=ss(.90,1.,np.abs(s)); Y=Y+edge*.012*(1 if not back else 1)
        if back: Y=-Y+.004; X=-X
        L=ss(-.12,.12,X); lg=np.clip((.99-z)/.10,0,1)*.90; kn=np.clip((.56-z)/.14,0,1); up=ss(1.10,1.24,z); sp=ss(1.02,1.12,z)*(1-up); hp=np.clip(1-up-sp,0,1)
        sheet(np.stack([X,Y,z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,UpperChest=up,Spine=sp,Hips=hp*(1-lg),LeftUpperLeg=hp*lg*L*(1-kn*.8),RightUpperLeg=hp*lg*(1-L)*(1-kn*.8),LeftLowerLeg=hp*lg*L*kn*.8,RightLowerLeg=hp*lg*(1-L)*kn*.8))
    hide(1.385,.36,.62,1.55,1.75,.004,.560,.7); hide(1.075,.50,1.2,1.35,1.45,.566,.900,2.6,back=True,rows=14,cols=27)
PARTS=dict(body=(body,(-.86,-.32,-.02),(.86,.34,1.80),.0042,18200),head=(head_,(-.15,-.26,1.46),(.15,.18,1.96),.0020,7500),cup=(cup,(-.36,-.06,1.10),(.50,.82,2.02),.0034,7800),gear=(gear,(-.80,-.30,-.02),(.32,.70,1.76),.0026,9200))
DENS=dict(body=.95,head=1.9,cup=1.0,gear=1.0); WBLEND=dict(body=.013,head=.006); WSMOOTH=dict(body=9,head=4)
TXT=None
def letters():                                             # the founder's line round the waist of the bell, cast in relief
    global TXT
    if TXT is None:
        import cv2
        im=np.zeros((160,3300),np.uint8); x=10
        for ch in '+ WHO HEARS ME LAST COME HOME ':
            (w_,_),_=cv2.getTextSize(ch,cv2.FONT_HERSHEY_TRIPLEX,4.2,9); cv2.putText(im,ch,(x,128),cv2.FONT_HERSHEY_TRIPLEX,4.2,255,9,cv2.LINE_AA); x+=w_+16
        TXT=cv2.GaussianBlur(im[:,:x],(0,0),2.2).astype(F)/255
    return TXT
def cupco(p): q=p-CM.astype(F); t=-(q@AX.astype(F)); return t,np.arctan2(q@E2.astype(F),q@E1.astype(F)),np.linalg.norm(q+t[:,None]*AX.astype(F),axis=1)
SG=np.sign(np.dot(np.cross(-AX,E1),E2))
def slag(pc,p,k=1.):                                        # clinker: gas pits, skins wrinkled where they were pushed, fractures that start and stop
    big=noise(p,13*k,3.3,4)-.5; w1,w2=worley(p,150*k,1.7); pit=(1-ss(.10,.42,w1))*ss(.42,.62,noise(p,22*k,9.1,3)); fl=(lic(p,pc.vol,70*k,5.1,.0045,9)-.5)/.105; wr=np.stack([noise(p,24*k,2.+7*i,3)-.5 for i in range(3)],1)*.055/k+np.stack([noise(p,85*k,3.+5*i,2)-.5 for i in range(3)],1)*.012/k; c1,c2=worley((p+wr).astype(F),19*k,4.4); wd=.015+.16*ss(.45,.75,noise(p,12*k,16.6,3)); cr=1-ss(wd*.12,wd,c2-c1); cr=cr*ss(.47,.58,noise(p,8*k,6.6,3)); fine=noise(p,190*k,8.,2)-.5
    w3,_=worley(p,70*k,6.7); pit=np.maximum(pit*.55,(1-ss(.16,.40,w3))*ss(.50,.60,noise(p,15*k,4.1,3))); ph=p[:,2]*(400*k)+(p[:,0]+p[:,1])*90*k+13*noise(p,11*k,3.7,2)+5*noise(p,34*k,7.7,2); rope=(1-np.abs(np.sin(ph*.5)))**1.6*ss(.46,.62,noise(p,7*k,14.3,2)); terr=noise(p,17*k,31.,3)*7; terr=np.floor(terr)+ss(.0,.22,terr-np.floor(terr)); chip=noise(p,75*k,12.,2)-.5      # ropes where it wrinkled, shelves where a skin broke and rode over the next
    return .0070*big*.6-.0034*pit+.0004*fl-.0030*cr+.0013*fine+.0021*(rope-.3)+.0016*terr-.0056+.0024*chip,dict(big=big,pit=pit,fl=fl,cr=cr,fine=fine,rope=rope)
def height(pc,p,w):
    hd=pc.name=='head'; ks=1.35 if hd else 1.; hs_,m=slag(pc,p,ks); kk=2.0 if hd else 1.
    n1=noise(p,6,2.2,4); fib=(lic(p,pc.vol,150,9.2,.0022,9)-.5)/.105; lump=noise(p,60*kk,5.5,3)-.5; m.update(n1=n1,fib=fib,lump=lump)
    if pc.name in('body','head'):
        sl=w[:,4]; c1,c2=worley(p+.004*(noise(p,60,3.,2)-.5)[:,None],78*kk**.6,7.7); ck=1-ss(.02,.13,c2-c1); char=ss(.50,.60,n1+.34*(noise(p,26,4.,4)-.5)+(.10*ss(1.25,1.56,p[:,2])+.05 if not hd else -.02)); bl=ss(.50,.70,noise(p,34*kk**.5,1.4,3)); m.update(ck=ck,char=char,bl=bl)
        skin=.0012*lump+.00035*fib+.0014*bl*(1-char)-char*(.0016*ck-.0007)-.0003*(1-ss(.05,.35,worley(p,330*kk**.5,2.2)[0]))
        cloth_=.0052*(noise(p*A((1.,1.,.40)).astype(F),24,2.7,3)-.5)+.0016*(noise(p*A((1.,1.,.6)).astype(F),90,4.7,2)-.5)+.0007*(noise(p,420,1.7,1)-.5); raw=np.where(p[:,2]<1.12,cloth_,.0009*fib+.0014*lump) if not hd else .0009*fib
        h=w[:,0]*skin+w[:,1]*raw+w[:,2]*(.0004*fib+.0008*lump)+w[:,3]*.0012*lump+sl*hs_
    elif pc.name=='cup':
        t,a,r=cupco(p); im=letters(); nrep=1; H,Wd=im.shape; X=((SG*a/(2*np.pi))%1.)*Wd; yy=(t-.118)/.066; Y=(1-yy)*H; ok=(yy>0)&(yy<1)&(r>rad(t)-.004); tx=np.zeros(len(p),F); xi=np.clip(X.astype(int),0,Wd-1); yi=np.clip(Y.astype(int),0,H-1); tx[ok]=im[yi[ok],xi[ok]]; m['tx']=tx; m['t']=t
        dent=noise(p,9,8.,2)-.5+.5*ss(.09,.0,t)*(noise(p,38,2.,3)-.5); grit=1-ss(.05,.40,worley(p,210,3.1)[0]); grit*=ss(.48,.66,noise(p,17,1.,3)); br=.0034*dent+.0019*tx-.0007*grit+.0004*lump; m['grit']=grit
        raft=ss(.47,.53,noise(p,15,21.,3)); h=w[:,0]*hs_+w[:,1]*(.0016*lump-.0007*grit)+w[:,2]*br+w[:,3]*(.0035*raft+.0010*lump); m['raft']=raft
    else:
        c1,c2=worley(p,95,6.1); ck=1-ss(.01,.08,c2-c1); ck*=ss(.45,.62,noise(p,14,5.,3)); grit=1-ss(.05,.40,worley(p,240,3.1)[0]); grit*=ss(.45,.62,noise(p,21,1.,3)); raft=ss(.47,.53,noise(p,40,21.,3)); m.update(ck=ck,grit=grit,raft=raft)
        h=w[:,0]*hs_*.6+w[:,1]*(.0015*lump-.0007*grit)+w[:,2]*0+w[:,3]*(.0016*raft)+w[:,4]*(.0014*lump-.0008*ck+.0003*fib)
    return h,m
Q_=O+OF; EYE=Q_+V(.0312,-.0740,.0425); HOLE=Q_+V(-.035,-.100,.0465); SACC=V(0,-.061,1.534); LIP=None
def paint(pc,p,m,w,gn,av):
    EM=col(1.,.34,.05); HOT=col(1.,.56,.14); W_=[w[:,i:i+1] for i in range(5)]; f1=lambda k:m[k][:,None]; n1=f1('n1'); n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; cav=ss(.20,.80,av)[:,None]; upf=np.clip(gn[:,2:3],0,1); e=np.zeros((len(p),3),F); dust=ss(.35,.85,upf*.8+.35*(n3-.5))
    sl=mix(col(.010,.009,.010),col(.034,.030,.031),ss(.30,.70,n1)*.6+.4*n2); sl=mix(sl,col(.070,.028,.016),ss(.58,.74,n3)*.35); sl=mix(sl,col(.120,.112,.110),dust*ss(.52,.72,n2)*.55); sl=mix(sl,col(.115,.108,.108)*(.7+.6*n2),f1('rope')*.30*ss(.35,.6,n1)); sl=sl*(1-.7*f1('pit')); rs=.40+.34*dust[:,0]+.22*n2[:,0]
    iron=mix(col(.042,.040,.043),col(.095,.090,.090),n2); rust=ss(.50,.66,noise(p,24,4.8,4))[:,None]; iron=mix(iron,col(.150,.062,.028)*(.6+.8*n2),rust*.8); ri=.50+.28*rust[:,0]
    lea=mix(col(.040,.024,.017),col(.135,.078,.045),ss(.30,.72,n1)*.55+.45*n2)*(.80+.35*fib); lea=mix(lea,col(.21,.135,.085),ss(.86,1.,av)[:,None]*.45); lea=mix(lea,col(.016,.012,.011),ss(.54,.72,n3)*.65)
    if pc.name in('body','head'):
        ch,ck,bl=f1('char'),f1('ck'),f1('bl'); s=mix(col(.120,.056,.044),col(.250,.138,.104),ss(.30,.70,n2*.6+.4*n3)); s=mix(s,col(.185,.040,.030),bl*.70); s=mix(s,col(.300,.205,.160),ss(.58,.72,noise(p,16,12.,3))[:,None]*.55); coal=mix(col(.022,.016,.015),col(.060,.046,.043),n2); coal=mix(coal,col(.190,.040,.024),ck*.85); s=mix(s,coal,ch*.93); s=mix(s,col(.026,.021,.020),ss(.5,.72,n3)*.45)
        cl=mix(col(.020,.018,.021),col(.050,.044,.050),ss(.3,.7,n1)*.5+.5*n2); cl=mix(cl,col(.060,.036,.022),ss(.56,.70,n3)*.5); cl=mix(cl,col(.020,.016,.015),ss(.70,.45,p[:,2:3])*.35); raw=mix(col(.060,.012,.010),col(.230,.045,.032),n2)*(.6+.6*fib); s1=np.where((p[:,2:3]<1.12)&(pc.name=='body'),cl,raw); r1=np.where((p[:,2]<1.12)&(pc.name=='body'),.95,.40)
        bone=mix(col(.30,.21,.13),col(.56,.45,.31),ss(.3,.66,n1)); bone=mix(bone,col(.05,.03,.02),ss(.45,.65,n3)*.6)
        a=W_[0]*s+W_[1]*s1+W_[2]*bone+W_[3]*col(.03,.012,.008)+W_[4]*sl; r=W_[0][:,0]*(.60+.16*n2[:,0]+.16*ch[:,0]-.14*bl[:,0]*(1-ch[:,0]))+w[:,1]*r1+w[:,2]*.42+w[:,3]*.5+w[:,4]*rs
        hot=np.exp(-((np.linalg.norm((p-V(.06,.14,1.60).astype(F))*A((1.,1.,1.)).astype(F),axis=1))/.17)**2)          # by the bell it still glows between the plates
        arm_=ss(.21,.30,p[:,0])*(p[:,2]>1.05 if pc.name=='body' else 0.)*(.25+.75*ss(.44,.60,noise(p,7,23.,2)))                       # the arm it ran down never went out
        k=m['cr']**1.5*w[:,4]*np.maximum(hot*.95+.30*ss(.60,.72,noise(p,5,17.,2))*(pc.name=='body'),arm_*.90); e+=mix(col(.85,.13,.015),EM,ss(.25,.8,k)[:,None])*(k*.75)[:,None]
        if pc.name=='body': d=np.linalg.norm(p-SACC.astype(F),axis=1); g=.55*np.exp(-(np.maximum(d-.088,0)/.030)**2); e+=EM*(a*2.4+.012)*g[:,None]*1.5
        else:
            de=np.linalg.norm(p-EYE.astype(F),axis=1); ir=np.linalg.norm(p-(EYE+V(-.001,-.0122,-.001)).astype(F),axis=1); on=w[:,3]*(de<.018); a=mix(a,col(.46,.36,.25)*(1-.6*ss(.5,.7,n2)),(on*ss(.0070,.0080,ir))[:,None]); a=mix(a,col(.20,.02,.01),(on*ss(.010,.0145,ir)*.6)[:,None]); e+=mix(EM,HOT,ss(.0052,.0020,ir)[:,None])*(on*(ss(.0066,.0050,ir)*.95))[:,None]
            dh=np.linalg.norm(p-HOLE.astype(F),axis=1); e+=mix(EM,HOT,ss(.022,.006,dh)[:,None])*(w[:,3]*(dh<.075)*(.35+.6*np.exp(-(dh/.026)**2)))[:,None]; mo=np.linalg.norm(p-(Q_+V(0,-.052,-.030)).astype(F),axis=1); e+=EM*(w[:,3]*(mo<.045)*(.45+.5*n2[:,0])+(1-w[:,3])*.30*np.exp(-(mo/.030)**2))[:,None]
            bk=np.clip((p[:,1]-Q_[1])/.10,0,1)*np.clip((p[:,2]-Q_[2]+.02)/.12,0,1); e+=EM*(a*2.+.01)*(bk*.8*np.clip(gn[:,1]*.8+gn[:,2]*.3,0,1))[:,None]             # the melt lights the back of its skull
    elif pc.name=='cup':
        t=m['t']; gr=ss(.50,.66,noise(p*A((1,1,.35)).astype(F),12,5.7,4))[:,None]; br=mix(col(.120,.066,.030),col(.250,.150,.070),n2*.6+.4*n1); br=mix(br,col(.330,.215,.105),(ss(.84,1.,av)*.7+m['tx']*.5)[:,None].clip(0,1)); br=mix(br,mix(col(.060,.092,.074),col(.130,.200,.160),n2),(gr*.62+(1-cav)*.45).clip(0,1)*ss(.10,.20,t)[:,None]); br=mix(br,col(.026,.020,.021),ss(.16,.03,t+.05*(n3[:,0]-.5))[:,None]*.82); br=mix(br,br*.4,f1('grit')*.6)
        ra=f1('raft'); a=W_[0]*sl+W_[1]*iron+W_[2]*br+W_[3]*mix(col(.30,.09,.02),col(.035,.024,.020),ra)+W_[4]*lea; r=w[:,0]*rs+w[:,1]*ri+w[:,2]*(.44+.20*n2[:,0]+.24*gr[:,0])+w[:,3]*.6+w[:,4]*.72
        c1,c2=worley((p+np.stack([noise(p,40,2.+7*i,3)-.5 for i in range(3)],1)*.05).astype(F),20,31.); vein=1-ss(.01,.02+.12*n2[:,0],c2-c1); k=w[:,3]*((1-ra[:,0])*(.55+.45*n2[:,0])+ra[:,0]*(.75*vein+.05)); near=np.exp(-np.maximum(t-.03,0)/.085); q=p-CM.astype(F); rr=np.linalg.norm(q+t[:,None]*AX.astype(F),axis=1); ins=ss(rad(t)+.012,rad(t)-.004,rr); e+=mix(EM,HOT,ss(.45,1.,k)[:,None])*k[:,None]; k=w[:,0]*m['cr']**1.5*near*ss(.40,.62,n3[:,0]); e+=mix(col(.85,.13,.015),EM,ss(.2,.7,k)[:,None])*(k*.85)[:,None]
        tw=np.clip(-(gn*q).sum(1)/(np.linalg.norm(q,axis=1)+1e-6),0,1); g=(ins*ss(-.012,.050,t)*(.30+.70*tw)*(.35+.9*n3[:,0])+.10*near*np.clip((gn@AX.astype(F)),0,1))*(1-w[:,3]); e+=EM*(a*2.2+.010)*g[:,None]
    else:
        ra=f1('raft'); a=W_[0]*sl+W_[1]*iron+W_[2]*iron+W_[3]*mix(col(.30,.09,.02),col(.035,.024,.020),ra)+W_[4]*mix(lea,lea*.45,f1('ck')*.8); r=w[:,0]*rs+(w[:,1]+w[:,2])*ri+w[:,3]*.6+w[:,4]*(.66+.12*n2[:,0]); k=w[:,3]*((1-ra[:,0])*(.65+.35*n2[:,0])+.07*ra[:,0]); dl=np.linalg.norm(p-(PR+V(-.012,.540,-.020)).astype(F),axis=1); k+=w[:,0]*m['cr']*.8*(dl<.12); e+=mix(EM,HOT,ss(.5,1.,k)[:,None])*k[:,None]; e+=EM*(a*2.4+.02)*(.5*np.exp(-(dl/.075)**2)*(1-w[:,3])*np.clip(gn@nrm((.34,-.16,.92)).astype(F)+.2,0,1))[:,None]
        a=mix(a,col(.085,.070,.060)*(.7+.6*n2),(ss(.22,.0,p[:,2]+.08*(n1[:,0]-.5))*.65)[:,None])                                   # ash to the ankles
    a=a*(.28+.72*cav); return a,r.ravel().astype(F),e
def metal(pc,p,m,w):
    if pc.name=='cup': gr=ss(.50,.66,noise(p*A((1,1,.35)).astype(F),12,5.7,4)); return w[:,2]*(.80-.65*gr)*ss(.06,.18,m['t'])+w[:,1]*.55
    return w[:,1]*(.65-.55*ss(.50,.66,noise(p,24,4.8,4)))*(pc.name=='gear')
def paint_cloth(X,Y,N_n):                                   # the hide: greased, cracked, burnt through where it was spattered
    H,S=X.shape; big=N_n(12,7.2,3.,4); mot=N_n(44,27,4.,4); fine=N_n(300,180,2.,3); cr=np.abs(N_n(50,30,8.,4)-.5); cr=(1-ss(.004,.026,cr))*ss(.42,.60,N_n(18,11,6.,3)); crs=np.abs(N_n(9,16,18.,3)-.5); crs=(1-ss(.0,.030,crs)); mx=lambda a,b,t:a*(1-t[...,None])+b*t[...,None]; c3=lambda *c:np.array(c,F)
    a=mx(c3(.026,.016,.012),c3(.092,.052,.031),ss(.28,.72,big)*.55+.45*mot); a=mx(a,c3(.150,.094,.058),(ss(.58,.74,N_n(26,16,9.,3))*.40+crs*.35).clip(0,1)); a=a*(.75+.5*fine)[...,None]; a=mx(a,a*.35,cr*.85); a=mx(a,c3(.014,.011,.011),ss(.35,1.,Y+.40*(mot-.5))*.70)
    ed=.925+.10*(N_n(9,0.,5.,3)-.5)+.05*(N_n(60,1.2,6.,3)-.5); hole=N_n(15,9,7.,3)+.10*(N_n(90,54,3.,2)-.5); d=np.minimum((ed-Y)*1.4,(.715-hole)*.9+ss(.34,.12,Y)*.2); al=(d>0).astype(F); a=mx(a,c3(.012,.009,.009),ss(.075,.0,d)); a=mx(a,c3(.15,.050,.020),ss(.012,.0,d)*.55)
    sp=ss(.68,.71,N_n(80,48,12.,2)); a=mx(a,c3(.075,.068,.066),sp*.8); return a,(.70+.16*mot+.1*cr).astype(F),al,(big*2.2+mot*1.1-cr*1.3+crs*.9+fine*.3+sp*1.6-ss(.05,.0,d)*.8).astype(F)
