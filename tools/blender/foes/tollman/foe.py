"""The Tollman: the ringer gave his bell his own tongue, and has been hauled out of shape by its weight ever since.
All the weight of it HANGS: a great cracked bell on a shackle in the right fist, the broken bell-wheel and its headstock roped to his back, the rope wound down the arm that will not let go.
The man between them is starved. His mouth is sewn with bell-cord; what speaks, glows and can be struck is the clapper."""
from anatomy import *
import flesh
NAME='tollman'; FOOT=.26; MATERIALS=('Flesh','Gown'); NODES={'Bell':'bell'}; MESH_NODE='G_Body'                       # Bell is the first mesh node of the shipped glb: without MESH_NODE the body would take its place
CLAY=[(.42,.34,.30),(.24,.10,.08),(.55,.44,.30),(1.,.60,.15),(.15,.115,.12)]
CLAYCLOTH=(.15,.115,.12)
# the head hangs forward and low of its joint, off the line of the back
HEAD0=J['Head'].copy(); O=HEAD0+V(-.012,-.034,-.044); N=J['Neck']; UA,LA,HA=J['RightUpperArm'],J['RightLowerArm'],J['RightHand']; FIST=J['Prop_hand_r']
WOOD,ROPE,IRON=0,1,4                                       # slots of the gear pieces
unit=lambda v:V(*v)/np.linalg.norm(v)
def rope(p,pts,R,mat=ROPE,pitch=6.2,n=0,bones=None,k=.0025):
    """three strands laid round a path; bones: a list of (upto 0..1, bone)"""
    pts=A(pts,float); L=np.linalg.norm(np.diff(pts,axis=0),axis=1).sum(); q=crv(pts,max(60,int(L/.004))); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]; m=max(8,int(s[-1]/(R*1.05))); u=np.linspace(0,s[-1],m); C=np.stack([np.interp(u,s,q[:,i]) for i in range(3)],1); T=np.gradient(C,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)
    a=np.cross(T[0],(0,0,1.) if abs(T[0][2])<.8 else (1.,0,0)); a/=np.linalg.norm(a); FR=[]
    for t in T: a=a-t*np.dot(a,t); a/=np.linalg.norm(a); FR.append((a.copy(),np.cross(t,a)))
    keep=p.cur
    for j in range(3):
        ph=2*np.pi*(u/(pitch*R)+j/3); S=C+np.stack([f[0]*np.cos(h)+f[1]*np.sin(h) for f,h in zip(FR,ph)])*R*.50
        if not bones: p.chain(S,np.full(m,R*.56),k=k,mat=mat); continue
        Prims.G+=1; g=Prims.G
        for i in range(m-1): f=i/(m-1); p.cur=next(b for e,b in bones if f<=e); p.cone(S[i],S[i+1],R*.56,R*.56,k=k,mat=mat,gid=g)
    p.cur=keep
def coil(p,a,b,r0,r1,turns,R,ph=0.,wob=.0,bone=None,mat=ROPE,sq=1.):
    d=unit(b-a); f=unit(V(0,-1,0)-d*np.dot((0,-1,0),d)); o=np.cross(d,f); t=np.linspace(0,1,int(18*turns)+2); h=ph+2*np.pi*turns*t; r=lerp(r0,r1,t); P=a+(b-a)*(t+wob*np.sin(5*h*.37+ph))[:,None]+f*(np.cos(h)*r)[:,None]+o*(np.sin(h)*r*sq)[:,None]
    if bone: p.cur=bone
    rope(p,P,R,mat); return P
def bellform(p,top,ax,R,H,mat=0,wall=.13,k=.004,sub=True):
    """a cast bell: crown at top, mouth along ax, mouth radius R, height H"""
    ax=unit(ax); prof=[(0,.30),(.045,.46),(.10,.535),(.20,.56),(.38,.585),(.56,.635),(.70,.71),(.82,.81),(.91,.91),(.965,.985),(1.,1.)]
    for (t0,r0),(t1,r1) in zip(prof[:-1],prof[1:]): p.cyl(top+ax*H*t0,top+ax*H*(t1+.006),R*r0,R*r1,r=.0015,k=k,mat=mat)
    if sub:
        for (t0,r0),(t1,r1) in zip(prof[2:-1],prof[3:]): p.cyl(top+ax*H*(t0+.03),top+ax*H*(t1+.036),R*(r0-wall*(.8+.35*t0)),R*(r1-wall*(.8+.35*t1)),r=.001,k=.002,mat=4,op=1)
    return lambda t,rr=1.:(top+ax*H*t,np.interp(t,[q[0] for q in prof],[q[1] for q in prof])*R*rr)
# ------------------------------------------------ the bell
BA=unit((-.36,.74,-.57)); BT=FIST+BA*.092; BR,BH=.166,.312    # hangs down behind the fist as he stands (the fist turns the rest's +y back and down)
def bell():
    rng=np.random.default_rng(3); p=LP(); p.cur='Prop_hand_r'; e1=unit(np.cross(BA,(0,0,1.))); e2=np.cross(BA,e1); at=bellform(p,BT,BA,BR,BH)
    for t,r,g in ((.115,.0042,1.02),(.145,.0030,1.02),(.60,.0040,1.01),(.635,.0026,1.01),(.655,.0040,1.01),(.905,.0052,1.0),(.935,.0036,1.0)): c,R=at(t,g); p.tor(c,BA,R,r,k=.003,mat=0)                         # the moulding wires
    for i in range(15):                                    # a frieze of open mouths round the waist
        a=i/15*2*np.pi; c,R=at(.40,1.); u=e1*np.cos(a)+e2*np.sin(a); q=c+u*R; p.ell(q,(.0125,.0125,.0150),k=.006,mat=0); p.ell(q+u*.010,(.0062,.0062,.0080),k=.003,mat=4,op=1)
    a=.55; c,R=at(1.,1.); u=e1*np.cos(a)+e2*np.sin(a); w_=np.cross(BA,u); z=[c+u*R*1.02+BA*.02]                                                                                                                                                                   # the crack that spoiled its note, and the bite out of the lip
    for i,(t,s) in enumerate(((.93,.006),(.84,-.010),(.76,.004),(.66,-.006),(.58,.010),(.50,.006))): c_,R_=at(t); z.append(c_+u*R_+w_*s)
    p.chain(z,[.0120,.0062,.0046,.0040,.0034,.0026,.0010],k=.002,mat=4,op=1); p.chain([q-u*.012 for q in z],[.0120,.0060,.0044,.0038,.0030,.0022,.0010],k=.002,mat=4,op=1); b=c-u*R*0+e1*np.cos(a+2.1)*R+e2*np.sin(a+2.1)*R; p.ell(b+BA*.006,(.021,.021,.021),k=.004,mat=4,op=1); p.ell(b+e1*.018+BA*.004,(.014,.014,.014),k=.004,mat=4,op=1)
    for i in range(6): a_=i/6*2*np.pi; v=e1*np.cos(a_)+e2*np.sin(a_); p.chain(crv([BT+v*.044-BA*-.004,BT+v*.047-BA*.026,BT+v*.018-BA*.043],7),np.full(7,.0088),k=.005,mat=4)                                                                                     # canons: the loops of the crown
    p.cyl(BT+BA*.004,BT-BA*.020,.020,.017,k=.006,mat=4)
    # the shackle, and the grip the fist is roped to
    g0,g1=FIST+V(0,-.070,.0),FIST+V(0,.082,0); p.cyl(g0,g1,.0150,.0150,r=.004,k=.002,mat=2); sh=unit(np.cross(BA,(0,1.,0)))
    for y in (-.066,.078): p.tor(FIST+V(0,y,0),(0,1.,0),.0150,.0055,k=.002,mat=4)
    for s in (1,-1): p.chain(crv([FIST+V(0,.072 if s>0 else -.060,0),FIST+BA*.030+V(0,.062 if s>0 else -.054,0),BT-BA*.034+e1*s*.004+V(0,.010*s,0)],9),np.full(9,.0078),k=.004,mat=4)
    # the tongue: his own, grown round the clapper
    c0=BT+BA*BH*.16; c1=BT+BA*BH*.98+e1*.020; p.cur='Prop_hand_r'; p.chain(crv([c0,lerp(c0,c1,.45)-e1*.004,lerp(c0,c1,.80)],7),np.linspace(.0085,.0120,7),k=.004,mat=1); m=lerp(c0,c1,.86); p.chain(crv([m-BA*.052,m-BA*.010,m+BA*.030+e2*.004,m+BA*.066+e2*.018],9),np.array([.013,.020,.029,.0345,.036,.034,.029,.020,.0085]),k=.008,mat=EMBER)
    p.tor(m-BA*.044,BA,.0150,.0050,k=.003,mat=1)
    return p
# ------------------------------------------------ what he carries on his back
WC,WR=V(.150,.232,1.585),.365; WN=unit((-.16,1.,.16)); WU=unit(V(0,0,1)-WN*np.dot((0,0,1),WN)); WX=np.cross(WU,WN)*-1; WX=WX if WX[0]>0 else -WX
rimp=lambda a,r=WR:WC+(WX*np.cos(a)+WU*np.sin(a))*r
def smallbell(p,top,hook,r,rng,R=.0036,bone='UpperChest'):
    p.cur=bone; rope(p,[hook,lerp(hook,top,.5)+V(rng.uniform(-.006,.006),rng.uniform(-.004,.004),0),top],R); ax=unit((rng.uniform(-.12,.12),rng.uniform(-.1,.1),-1.)); at=bellform(p,top+ax*r*.35,ax,r,r*1.65,mat=IRON,wall=.20,k=.002); p.tor(top+ax*r*.10,(1,0,0),r*.26,r*.10,k=.002,mat=IRON); c,_=at(.86); p.ell(c,(r*.26,)*3,k=.001,mat=IRON); q,rr=at(.80,1.01); p.tor(q,ax,rr,r*.05,k=.002,mat=IRON)
def gear():
    rng=np.random.default_rng(17); p=LP(); p.cur='UpperChest'
    yw=np.arctan2(-WN[0],WN[1])
    A0,A1=np.radians(-112),np.radians(143); n=30                                                                       # the rim: felloes pegged end to end, a rope groove, a third of it gone
    for i in range(n):
        a=lerp(A0,A1,(i+.5)/n); c=rimp(a+rng.normal(0,.002)); h=.5*WR*(A1-A0)/n*1.06; gap=i%5==4; T=-WX*np.sin(a)+WU*np.cos(a); U_=WX*np.cos(a)+WU*np.sin(a); s=[c-T*h,c+T*(h*(.86 if gap else 1.))]; w=.0235*(1+.06*rng.normal())
        for y in (-.0135,0,.0135):
            for v in (-.010,.011): p.cone(s[0]+WN*y+U_*v,s[1]+WN*y+U_*v,.0125,.0125,k=.0020,mat=WOOD)
    p.chain([rimp(a,WR+.027) for a in np.linspace(A0-.02,A1+.02,40)],np.full(40,.0105),k=.004,mat=WOOD,op=1)
    for a,s in ((A1,1),(A0,-1)):                           # the breaks are splinters
        T=(-WX*np.sin(a)+WU*np.cos(a))*s
        for i in range(7): o_=WN*rng.uniform(-.02,.02)+(WX*np.cos(a)+WU*np.sin(a))*rng.uniform(-.018,.018); l=rng.uniform(.02,.075); p.cone(rimp(a)+o_-T*.02,rimp(a)+o_*1.15+T*l,.0085,.0012,k=.003,mat=WOOD)
    for i in range(8):                                     # spokes: five hold, three are stubs
        a=np.radians(-90+45*i+8); full=A0<((a+np.pi)%(2*np.pi)-np.pi)<A1; r1=WR-.012 if full else rng.uniform(.13,.21); U_=WX*np.cos(a)+WU*np.sin(a); T=-WX*np.sin(a)+WU*np.cos(a); e=WC+U_*r1+T*(0 if full else .012)
        for s in (1,-1): p.cone(WC+U_*.030+T*s*.007,e+T*s*.0055,.0125,.0095 if full else .0035,k=.004,mat=WOOD)
        if full: p.box(WC+U_*(WR-.036),(.0115,.0135,.016),r=.003,yaw=yw,roll=np.pi/2-a,mat=IRON,k=.002)
    p.cyl(WC-WN*.045,WC+WN*.040,.052,.046,r=.006,k=.006,mat=WOOD); p.tor(WC+WN*.030,WN,.0470,.0065,k=.002,mat=IRON); p.tor(WC-WN*.034,WN,.0520,.0065,k=.002,mat=IRON); p.cyl(WC+WN*.020,WC+WN*.088,.0170,.0140,r=.003,k=.003,mat=IRON); p.cyl(WC+WN*.038,WC+WN*.046,.030,.030,r=.002,k=.002,mat=IRON)
    # the headstock across the shoulders, dragged down to the bell's side
    bc=V(.045,.150,1.540); rl=np.arctan2(.150,.76); p.box(bc,(.385,.040,.043),r=.008,roll=-rl,yaw=-.05,mat=WOOD,k=.004); bx=V(np.cos(rl),-.05,np.sin(rl))
    for s in (-.35,-.20,.21,.345): p.box(bc+bx*s,(.0145,.0445,.0475),r=.003,roll=-rl,yaw=-.05,mat=IRON,k=.002); [p.ell(bc+bx*s+V(0,-.045,.022*q),(.006,.004,.006),k=.002,mat=IRON) for q in(1,-1)]
    for q in range(3): c=bc+bx*(.385-.03*q)+V(0,-.02+.02*q,.043); p.ell(c,(.030,.012,.010),k=.004,mat=WOOD,op=1)
    # lashings: wheel to beam, beam to man
    for t in np.linspace(-.5,.5,5): c=WC+WX*t*.05; rope(p,[c+WU*.075+WN*.030,c+WN*.056,c-WU*.085+WN*.030,c-WU*.085-WN*.12,c+V(0,-.10,0)+WU*.0,c+WU*.075-WN*.10,c+WU*.075+WN*.030],.0068)
    # the bell-rope: off the wheel's groove, over the left shoulder, across the breast and down round the ribs
    a_=np.linspace(np.radians(118),np.radians(-20),20); rope(p,[rimp(a,WR+.030)+WN*.002 for a in a_],.0105)
    yf=J['UpperChest'][1]-.012
    rope(p,[rimp(np.radians(-20),WR+.030),V(.420,.120,1.400),V(.250,.155,1.330),V(.110,.175,1.255),V(-.060,.170,1.190),V(-.170,.080,1.125)],.0105)
    for dz,ph,R in ((0,0,.0125),(.031,.3,.0115)):          # twice round the waist over the gown
        th=np.linspace(-.35+ph,2*np.pi-.6+ph,16); p.cur='Spine'; rope(p,np.stack([np.cos(th)*(.186+.005*np.sin(3*th)),.014+np.sin(th)*.146,1.090+dz+.022*np.cos(th+.4)+.005*np.sin(4*th+ph)],1),R); p.cur='UpperChest'
    rope(p,[V(.150,.140,1.600),V(.128,.045,1.618),V(.112,-.075,1.560),V(.050,-.160,1.450),V(-.050,-.170,1.330),V(-.140,-.128,1.210),V(-.186,-.020,1.120)],.0125)                                                                                                     # over the left shoulder, down across
    rope(p,[V(-.185,.150,1.505),V(-.130,.060,1.590),V(-.118,-.045,1.575),V(-.150,-.120,1.480),V(-.196,-.100,1.360),V(-.204,.020,1.310),V(-.176,.120,1.360)],.0115)
    # down the right arm: bitten in, the turns crowd at wrist and elbow
    p.cur='RightUpperArm'; d,f,o_,L=frame(UA,LA)
    rope(p,[V(-.150,.120,1.555),V(-.176,.052,1.585),V(-.215,-.020,1.560),V(-.232,-.066,1.510)],.0115,bones=[(.45,'RightShoulder'),(1.,'RightUpperArm')])
    coil(p,UA+d*.045,UA+d*.112,.056,.050,2.3,.0112,ph=.5,wob=.02,bone='RightUpperArm'); coil(p,UA+d*.140,UA+d*.215,.047,.044,1.6,.0100,ph=2.,wob=.03,bone='RightUpperArm')
    d2=unit(HA-LA); coil(p,LA+d2*.052,LA+d2*.235,.0440,.0285,5.6,.0098,ph=.2,wob=.012,bone='RightLowerArm')
    H=lambda n:J['Right'+n]; kn=lerp(H('IndexProximal'),H('LittleProximal'),.5); p.cur='RightHand'                                                                                                                                                                 # lashed shut round the grip
    for i,(q,s) in enumerate(((.25,.0),(.62,.012),(.92,-.006))):
        c=lerp(HA,kn,q)+V(0,s,0); hd=unit(kn-HA); sd=V(0,1.,0); nb=np.cross(hd,sd); th=np.linspace(0,2*np.pi,18); rope(p,[c+sd*np.cos(t)*(.036+.008*q)+nb*np.sin(t)*.0225+hd*.012*np.sin(t+i) for t in th],.0072)
    rope(p,[HA+V(.004,.030,-.004),HA+V(-.004,.052,-.030),FIST+V(.012,.066,.012),FIST+BA*.03+V(.020,.080,-.02),FIST+BA*.05+V(.034,.110,-.055),FIST+V(.030,.100,-.170)],.0085)                                                                                    # its tail
    # the small bells: dead weight on the headstock's ends
    e=bc+bx*.352; smallbell(p,e+V(.004,.030,-.170),e+V(0,.030,-.045),.046,rng); smallbell(p,e+V(-.010,-.028,-.105),e+V(0,-.028,-.045),.034,rng); e=bc+bx*.205; smallbell(p,e+V(.030,.072,-.235),e+V(.0,.046,-.043),.039,rng); e=bc-bx*.345; smallbell(p,e+V(-.010,.030,-.120),e+V(0,.030,-.045),.040,rng)
    a=np.radians(60); smallbell(p,rimp(a,WR-.028)+V(0,.012,-.105),rimp(a,WR-.030),.030,rng); a=np.radians(20); smallbell(p,rimp(a,WR-.030)+V(0,.012,-.075),rimp(a,WR-.030),.024,rng)
    return p
# ------------------------------------------------ the man
def body():
    rng=np.random.default_rng(8); p=LP(); torso(p,.92,.80,ribs=8,rng=rng); J['Head'][:]=O+V(0,.010,.0); neck(p,.95,.9); J['Head'][:]=HEAD0; arm(p,'Right',.55,1.12,claws=.010,rng=rng); arm(p,'Left',.95,.70,claws=.020,curl=.35,fingers=1.15,rng=rng); leg(p,'Left',.90,.80,nails=.008,rng=rng); leg(p,'Right',.90,.80,nails=.008,rng=rng)
    p.cur='RightShoulder'                                  # the shoulder the bell has pulled out: the ball sits low, the strings of it stretched over the gap
    p.ell(UA+V(-.014,-.004,-.022),(.040,.042,.040),k=.022,mat=SKIN)
    for k in range(6): y=lerp(-.052,.040,k/5); p.chain(crv([V(-.085,y*.9+.01,1.555-.006*abs(k-2)),V(-.140,y*1.15,1.552),UA+V(-.020,y*1.0,.020-.012*abs(k-2.5))],8),rng.uniform(.0042,.0068)*np.array([.6,.9,1,1,1,1.1,1.1,.8]),k=.007,mat=SKIN)
    return p
def face():
    p=LP(); J['Head'][:]=O-V(0,.004,.004); head(p,.92,nose=1.15,mouth=0.,lips=.9,brow=1.25,ears=0,eye=.88,teeth=False,seed=3); rng=np.random.default_rng(4); p.cur='Head'
    for i in range(7):                                     # sewn shut with bell-cord
        x=lerp(-.0255,.0255,i/6); y=-.1035+.9*x*x*18; z=-.0245+.0015*rng.normal(); s=rng.uniform(.0085,.0125); p.chain(crv([O+V(x+.002,y+.004,z+s+.001),O+V(x+.0008,y-.0030,z+s*.4),O+V(x-.0008,y-.0032,z-s*.5),O+V(x-.002+.002*rng.normal(),y+.006,z-s-.002)],8),np.array([.0014,.0023,.0024,.0023,.0023,.0024,.0023,.0014]),k=.0012,mat=BONE); p.ell(O+V(x+.002,y+.004,z+s+.001),(.0030,.0030,.0030),k=.003,mat=SINEW,op=1)
    rope(p,[O+V(.026,-.090,-.026),O+V(.031,-.092,-.045),O+V(.030,-.094,-.075),O+V(.034,-.090,-.110)],.0027,mat=BONE); J['Head'][:]=HEAD0
    return p
def hood():
    rng=np.random.default_rng(12); p=LP(); p.cur='Head'; D=dict(mat=DARK); e=lambda c,r,k=.03,op=0,**q:p.ell(O+V(*c),r,k=k,op=op,mat=DARK,**q)
    e((-.004,.026,.100),(.099,.116,.106)); e((-.004,-.050,.116),(.086,.082,.074),.05); e((-.012,-.118,.098),(.056,.040,.026),.045)                       # wet wool sagging over the brow
    p.chain(crv([O+V(.004,.010,.185),O+V(-.016,.075,.206),O+V(-.050,.132,.180),O+V(-.078,.150,.110),O+V(-.092,.140,.020)],10),np.array([.060,.056,.050,.043,.036,.031,.027,.024,.021,.017]),k=.045,**D)      # the peak has fallen over to the bell's side
    for x in (1,-1): e((x*.074,-.056,.020),(.026,.066,.086),.04)
    # creases: from the fallen peak round to the brow, and the slack at the jaw
    for i in range(11):
        t=rng.uniform(-1.2,1.2); s0=O+V(-.030+.02*t,.085,.196); p.chain(crv([s0,O+V(.052*t,.035-.02*abs(t),.205-.030*t*t),O+V(.088*np.sign(t)*min(1,abs(t)+.15),-.045,.135-.05*abs(t)),O+V(.080*np.sign(t)*min(1,abs(t)+.1),-.100,.055-.04*abs(t))],9),np.array([.004,.008,.011,.012,.011,.010,.010,.008,.004])*rng.uniform(.30,.70),k=.020,**D)
    for i in range(9):
        x=1 if i%2 else -1; z=-.010-.022*(i//2)+rng.uniform(-.006,.006); p.chain(crv([O+V(x*.060,-.108+.012*(i//2),z+.035),O+V(x*.100,-.040,z+.012),O+V(x*.098,.050,z-.012),O+V(x*.050,.110,z-.004)],8),np.array([.005,.009,.012,.0125,.0125,.012,.010,.005])*rng.uniform(.35,.75),k=.020,**D)
    # the cowl on the shoulders: one heavy cloth from the hood to a torn hem, its folds pressed into it; short on the bell's side
    def path(t,sw=-.10,lift=0.,n=13):
        u=V(np.cos(t),np.sin(t),0); ri=max(0,-u[0]); bk=max(0,u[1]); le=max(0,u[0]); r1=.272*(1-.24*abs(u[1]))*(1-.34*ri**1.5); z1=N[2]-.175-.080*bk-.075*le+.125*ri**2+.012*np.sin(3*t+.6)+.007*np.sin(7*t); u2=V(np.cos(t+sw),np.sin(t+sw),0); l=lift
        return crv([O+V(u[0]*.080,.022+u[1]*.094,.080),O+V(u[0]*(.092+l),.026+u[1]*(.100+l),.000),V(u[0]*(.112+l),N[1]+.022+u[1]*(.100+l),N[2]+.012),V(u2[0]*(.55*r1+.078+l),N[1]+.030+u2[1]*(.55*r1+.050+l),N[2]-.048),V(u2[0]*(r1+l),N[1]+.040+u2[1]*(r1*.92+l),z1)],n),u
    def follow(j,u): return 'Head' if j<4 else 'Neck' if j<7 else 'UpperChest' if abs(u[0])<.72 or j<9 else ('LeftShoulder' if u[0]>0 else 'RightShoulder') if j<11 else ('LeftUpperArm' if u[0]>0 else 'RightShoulder')
    TH=np.linspace(-np.pi,np.pi,41); NR=44; Q=[]
    for t in TH:                                           # rows evenly spaced down the cloth
        c_,u=path(t+np.pi/2,n=241); l=np.r_[0,np.cumsum(np.linalg.norm(np.diff(c_,axis=0),axis=1))]; x=np.linspace(0,l[-1],NR); Q.append((np.stack([np.interp(x,l,c_[:,k]) for k in range(3)],1),u,np.interp(x,l,np.linspace(0,12,241))))
    Prims.G+=1; g=Prims.G
    for i in range(40):                                    # the cloth itself
        for j in range(3,NR): p.cur=follow(int(Q[i][2][j-1]),Q[i][1]); p.cone(Q[i][0][j],Q[i+1][0][j],*([.0200-.0055*(j/NR)**3]*2),k=.026,mat=DARK,gid=g)
    for i in range(12):                                    # gathered at the throat, opening toward the hem, no two of a weight
        t=(i/11-.5)*2*2.55+np.pi/2+rng.uniform(-.14,.14); c_,u=path(t,rng.uniform(-.34,.06),.006); big=rng.choice([.55,.8,1.05,1.3]); j1=rng.integers(9,13)
        for j in range(3,j1): p.cur=follow(j,u); p.cone(c_[j],c_[j+1],*(np.interp([(j-3)/(j1-3),(j-2)/(j1-3)],[0,.25,.70,1],[.004,.0125,.0185,.0070])*big),k=.030,mat=DARK)
    p.cur='Head'; e((-.002,-.020,.082),(.078,.112,.090),.012,1); e((-.002,-.150,.010),(.059,.130,.106),.016,1); e((0,-.090,-.090),(.054,.080,.070),.020,1)
    return p
def gown():
    rng=np.random.default_rng(6); p=LP(); D=dict(mat=DARK); H=J['Hips']; S0=J['Spine']; yc=J['UpperChest'][1]-.014
    p.cur='UpperChest'; p.ell(V(0,yc+.006,1.400),(.196,.146,.215),k=.02,**D); p.ell(V(.030,yc+.108,1.495),(.165,.105,.125),k=.06,**D); p.cur='Spine'; p.ell(V(0,S0[1]-.014,1.170),(.160,.118,.200),k=.07,**D); p.cur='Hips'; p.ell(V(0,.002,1.000),(.186,.134,.100),k=.07,**D)
    for i in range(17):                                    # cloth hauled toward the bell: long folds from the left shoulder to the right hip, each its own weight
        a=i/17*2*np.pi+rng.uniform(-.13,.13); tw=-.75+rng.uniform(-.2,.2); t0,t1=rng.uniform(0,.18),rng.uniform(.70,.76); P=[]
        for t in np.linspace(t0,t1,7): b=a+tw*t; z=lerp(1.520,.965,t); rx=np.interp(z,[.98,1.12,1.25,1.40,1.51],[.192,.166,.184,.200,.172]); ry=np.interp(z,[.98,1.12,1.25,1.40,1.51],[.140,.126,.142,.154,.130]); P.append(V(np.cos(b)*rx,yc-.028*t+np.sin(b)*ry,z))
        q=crv(P,12); g=rng.choice([.45,.7,1.,1.3],p=[.3,.3,.25,.15])
        for j in range(11): z=q[j][2]; p.cur='UpperChest' if z>1.27 else 'Spine' if z>1.08 else 'Hips'; p.cone(q[j],q[j+1],*(np.interp([j/11,(j+1)/11],[0,.3,.5,.75,1],[.003,.010,.007,.011,.003])*g),k=.036,**D)
    for i in range(3):                                     # swags where the ropes bite: the cloth bags over them
        a=rng.uniform(0,2*np.pi); w_=rng.uniform(.45,.8); z=rng.choice([1.305,1.200]); p.cur='UpperChest' if z>1.25 else 'Spine'; p.chain([V(np.cos(a+w_*t)*(.194 if z>1.25 else .178),yc+np.sin(a+w_*t)*(.150 if z>1.25 else .138),z-.024*(1-t*t)+.012*t) for t in np.linspace(-1,1,8)],np.array([.003,.007,.011,.013,.013,.011,.007,.003]),k=.028,**D)
    # the left sleeve, wide and wet; the right one is gone
    a,b,c=J['LeftUpperArm'],J['LeftLowerArm'],J['LeftHand']; d=unit(b-a); d2=unit(c-b); dn=V(0,0,-1.)
    p.cur='LeftUpperArm'; p.chain(crv([a+V(-.030,.004,.004),a+d*.10+dn*.006,b+dn*.012],7),np.array([.080,.078,.073,.068,.065,.064,.064]),k=.045,**D); p.cur='LeftLowerArm'; p.chain(crv([b+dn*.012,b+d2*.12+dn*.030,b+d2*.225+dn*.052],7),np.array([.063,.064,.066,.070,.075,.080,.084]),k=.030,**D); p.chain(crv([b+d2*.05+dn*.05,b+d2*.15+dn*.115,b+d2*.215+dn*.170],7),np.array([.046,.050,.052,.052,.050,.044,.036]),k=.045,**D)
    for i in range(9):
        h=i/9*2*np.pi+rng.uniform(-.2,.2); f_=V(0,-1.,0); o_=np.cross(d,f_); g=rng.uniform(.6,1.7); q=lambda B,dd,s,r:B+dd*s+(f_*np.cos(h+s*4.)+o_*np.sin(h+s*4.))*r; p.cur='LeftUpperArm'; p.chain([q(a,d,.03,.076),q(a,d,.12,.075),q(a,d,.21,.068)],np.array([.004,.011,.008])*g,k=.016,**D); p.cur='LeftLowerArm'; p.chain([q(b+dn*.012,d2,.04,.064),q(b+dn*.030,d2,.12,.070),q(b+dn*.060,d2,.215,.088)],np.array([.006,.011,.007])*g,k=.016,**D)
    p.cur='LeftLowerArm'; p.chain(crv([b+d2*.150+dn*.030,b+d2*.25+dn*.062,b+d2*.34+dn*.090],6),np.array([.034,.054,.066,.076,.082,.090]),k=.010,mat=DARK,op=1); p.chain(crv([b+d2*.16+dn*.09,b+d2*.23+dn*.150,b+d2*.29+dn*.190],6),np.array([.020,.032,.040,.042,.044,.046]),k=.012,mat=DARK,op=1)
    p.cur='UpperChest'; p.ell(UA+V(-.020,-.010,.012),(.125,.135,.150),k=.012,mat=DARK,op=1); p.ell(V(-.020,yc-.165,1.500),(.070,.090,.115),k=.016,mat=DARK,op=1); p.ell(V(0,yc-.004,1.500),(.128,.098,.120),k=.012,mat=DARK,op=1)
    return p
# ------------------------------------------------ the gown's skirts: heavy wool, dragged; folds() of the vertex is the shade of the map
def pleat(a,s,n=9):                                         # 0 valley .. 1 ridge: uneven, broad ridges and sharp valleys
    a=np.asarray(a,float)+.22*np.sin(2*a+s)+.13*np.sin(5*a+2.3*s); return (np.abs(np.sin(a*n/2+s))**.75)*(.62+.38*np.sin(3*a+s*1.7))
SK=[dict(z0=1.090,z1=.150,rx=.172,ry=.128,fx=.078,fy=.100,u=(.004,.470),s=.8,n=11,rows=14,cols=81,am=.062,a0=-1.80),dict(z0=1.100,z1=.540,rx=.182,ry=.138,fx=.080,fy=.094,u=(.476,.800),s=2.7,n=8,rows=9,cols=61,am=.046,a0=-1.10)]      # a0: where each is slit; the legs part it there
skang=lambda k,U:k['a0']-.16+U*(2*np.pi+.32)
def cloth():
    H=J['Hips']
    for k in SK:
        U,T=grid(k['rows'],k['cols']); a=skang(k,U); pl=pleat(a,k['s'],k['n']); g=T**.62; am=k['am']*(pl-.5)*T**.55+.010*(.5-U)*2; Z=k['z0']+(k['z1']-k['z0'])*T*(1+.10*np.sin(a+2.2))+.012*np.sin(2*a+k['s'])*(1-T)+.05*T*np.exp(-np.minimum(U,1-U)/.05); X=np.cos(a)*(k['rx']+k['fx']*g+am)-.020*T; Y=H[1]+.006+np.sin(a)*(k['ry']+k['fy']*g+am)+.020*T
        L=1-ss(.36,.62,U) if k['z1']<.3 else 1-ss(.26,.56,U)*(1-ss(.985,1.,U)*0); up=ss(.0,.40,T)*.90; lo=ss(.60,.25,Z)*.60; sheet(np.stack([X,Y,Z],-1),np.stack([k['u'][0]+U*(k['u'][1]-k['u'][0]),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-up,LeftUpperLeg=up*(1-lo)*L,RightUpperLeg=up*(1-lo)*(1-L),LeftLowerLeg=up*lo*L,RightLowerLeg=up*lo*(1-L)))
    # torn ends: of the cowl on the bell's side, and of the cut sleeve
    def rag(P0,dr,wd,l,u0,u1,seed,bones,out):
        U,T=grid(8,9); P=P0+(U-.5)[...,None]*wd*(1-.3*T[...,None])+T[...,None]*l*dr+(np.sin(4*T+seed)*.012*T+.010*np.cos(U*9+seed)*T)[...,None]*out; sheet(P,np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,**{b:np.ones_like(U)*w for b,w in bones.items()}))
    rag(V(-.150,.118,1.485),unit((-.15,.25,-1)),V(-.10,-.07,0),.24,.806,.870,1.,dict(UpperChest=.8,RightShoulder=.2),V(-.5,.8,0)); b=J['LeftLowerArm']; d2=unit(J['LeftHand']-b); rag(b+d2*.165+V(0,0,-.175),unit((.10,.05,-1)),d2*.13,.17,.934,.996,.4,dict(LeftLowerArm=1.),V(0,1.,0))
PARTS=dict(body=(body,(-.86,-.36,-.02),(.86,.34,1.80),.0040,11500),face=(face,(-.12,-.20,N[2]-.06),(.12,.12,O[2]+.22),.0019,4300),hood=(hood,(-.36,-.26,1.34),(.38,.32,2.00),.0030,5600),gown=(gown,(-.30,-.26,.86),(.76,.30,1.68),.0034,5000),gear=(gear,(-.72,-.26,.80),(.62,.38,2.02),.0026,10800),bell=(bell,(-.90,-.22,.60),(-.40,.50,1.16),.0022,4000))
_FL={}
def _in(fn,k,v):                                            # how far a point is from another piece: below 0 it is buried in it
    if k not in _FL: _FL[k]=Field(fn(),*PARTS[k][1:3])
    return _FL[k].pts(v)
KEEP=dict(body=lambda v:(_in(gown,'gown',v)>-.012)&(_in(hood,'hood',v)>-.012)&~((v[:,2]>.80)&(v[:,2]<1.06)&(np.abs(v[:,0])<.24)),gown=lambda v:_in(hood,'hood',v)>-.012); AGG=dict(hood=4,gown=6,gear=6)
DENS=dict(body=.80,face=1.9,hood=1.1,gown=.85,gear=1.0,bell=1.35); WBLEND=dict(body=.013,face=.006,hood=.020,gown=.026,gear=.0045); WSMOOTH=dict(body=10,face=4,hood=14,gown=14,gear=2)

# ------------------------------------------------ surfaces
CRACK=[]
def _crack():                                              # where the light gets out
    e1=unit(np.cross(BA,(0,0,1.))); e2=np.cross(BA,e1); a=.55; u=e1*np.cos(a)+e2*np.sin(a); w_=np.cross(BA,u); return [BT+BA*BH*t+u*np.interp(t,[.38,.56,.70,.82,.91,1.],[.585,.635,.71,.81,.91,1.])*BR+w_*s for t,s in ((1.,0),(.93,.006),(.84,-.010),(.76,.004),(.66,-.006),(.58,.010),(.50,.006))]
CR=_crack(); TG=BT+BA*BH*.86+unit(np.cross(BA,(0,0,1.)))*.016
def segd(p,pts):
    d=np.full(len(p),9.,F)
    for a,b in zip(pts[:-1],pts[1:]): a,b=a.astype(F),b.astype(F); ba=b-a; h=np.clip(((p-a)@ba)/(ba@ba),0,1); d=np.minimum(d,np.linalg.norm(p-a-h[:,None]*ba,axis=1))
    return d
def height(pc,p,w):
    if pc.name in('body','face'): return flesh.relief(pc,p,w,DS,2.2 if pc.name=='face' else 1.,veins=1.1,crease=1.3)
    lump=noise(p,24*DS,5.5,3)-.5; fine=noise(p,150*DS,2.5,2)-.5; m=dict(lump=lump,fine=fine)
    if pc.name in('hood','gown'):
        wr=(lic(p,pc.vol,9*DS,3.1,.0110,11)-.5)/.105; w2=(lic(p,pc.vol,26*DS,7.4,.0060,9)-.5)/.105; big=noise(p,5*DS,2.7,2)-.5; cr=1-ss(.0,.050,np.abs(noise(p,6.5*DS,6.6,3)-.5)); weave=np.sin(p[:,2]*2300)*np.sin((p[:,0]+p[:,1])*2300); hole=ss(.735,.755,noise(p,12*DS,4.1,3)); m.update(wr=wr,fold=cr,weave=weave,hole=hole)
        return .0019*np.tanh(wr)+.0012*np.tanh(w2)+.0014*big+.0006*lump+.00020*fine+.00016*weave,m
    gr=(lic(p,pc.vol,60*DS,3.1,.0070/DS,13)-.5)/.105; g2=(lic(p,pc.vol,16*DS,6.3,.0120/DS,13)-.5)/.105; split=ss(1.15,1.75,g2); W1,W2=worley(p,52*DS,4.2); worm=1-ss(.10,.17,W1); pit=ss(.50,.70,noise(p,38*DS,3.3,4)); dent=worley(p,15*DS,8.1)[0]; rust=ss(.44,.60,noise(p,9*DS,1.9,4)); fl=noise(p,70*DS,6.1,3)-.5; m.update(gr=gr,split=split,worm=worm,pit=pit,rust=rust,dent=dent)
    if pc.name=='bell': cast=noise(p,46*DS,8.3,3)-.5; hb=.0009*cast-.0009*pit*ss(.45,.6,noise(p,7*DS,2.2,2))+.0011*(dent-.5)*.6; return w[:,0]*hb+w[:,1]*.0010*gr+w[:,2]*(.0006*gr-.0016*split)+w[:,3]*(.0022*lump+.0009*gr)+w[:,4]*(hb+.0006*fl*rust),m
    return w[:,0]*(.00075*gr+.0020*lump-.0030*split-.0014*worm*ss(.5,.6,noise(p,6*DS,3.1,2)))+w[:,1]*(.0005*gr+.0005*fine+.0004*lump)+w[:,2]*.0006*gr+w[:,4]*(.0013*(dent-.5)-.0007*pit+.0010*fl*rust),m
WOOL=((.011,.0085,.0115),(.064,.049,.059)); HEMP=((.052,.038,.027),(.235,.180,.120))
def rusty(p,m,av): n=noise(p,30,4.4,4)[:,None]; r_=(m['rust']*(.55+.45*m['pit'])+.55*ss(.62,.30,av)).clip(0,1)[:,None]; return mix(col(.115,.112,.118)*(.7+.6*n),mix(col(.060,.022,.012),col(.230,.085,.032),n),r_),r_
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; e=np.zeros((len(p),3),F); EM=col(1.,.56,.13); HOT=col(1.,.82,.42); cav=ss(.18,.80,av)[:,None]; W_=[w[:,i:i+1] for i in range(5)]
    if pc.name in('body','face'):
        dirt=ss(.34,.0,z+.16*(n1[:,0]-.5))*.85 if pc.name=='body' else 0*z; a,r=flesh.dead(p,m,w,av,pale=(.370,.335,.315),deep=(.130,.105,.108),bruise=(.110,.040,.055),mould=(.135,.125,.105),dirt=dirt,bone=(HEMP if pc.name=='face' else ((.42,.34,.235),(.60,.50,.36))),blot=.62)
        if pc.name=='body':                                # the arm the rope has eaten: red raw between the turns, black in the hand
            x=-p[:,0]; bite=ss(.17,.24,x)*(.35+.65*ss(.42,.62,noise(p,22,5.1,3))); a=mix(a,a*col(1.05,.42,.38),bite[:,None]*.72); blk=ss(.44,.60,x+.08*(n1[:,0]-.5))[:,None]; a=mix(a,col(.040,.024,.026)*(.6+n2),blk*.72)
        else:
            q=np.min([np.linalg.norm((p-(O+V(x*.0312,-.0740,.0425)).astype(F)),axis=1) for x in(1,-1)],0); iris=np.min([np.linalg.norm(p-(O+V(x*.0312,-.0850,.0425)).astype(F),axis=1) for x in(1,-1)],0); k=(ss(.0070,.0038,iris)+.16*ss(.0135,.008,iris))*w[:,3]*(q<.02); e+=mix(EM,HOT,ss(.5,1.,k)[:,None])*k[:,None]*.95
            sk=ss(.030,.012,q)[:,None]*(1-W_[3]); a=mix(a,a*col(.42,.26,.30),sk*.85); mo=ss(.016,.002,np.abs(z-(O[2]-.0245)))*ss(.036,.026,np.abs(p[:,0]-O[0]))*(p[:,1]<O[1]-.055); a=mix(a,a*col(.55,.20,.20),(mo[:,None]*(1-W_[2]))*.8)
            tr=ss(.0045,.0015,np.abs(np.abs(p[:,0]-O[0])-.034-.004*np.sin(z*160)))*ss(O[2]+.034,O[2]+.020,z)*ss(O[2]-.045,O[2]-.010,z)*(p[:,1]<O[1]-.05); a=mix(a,col(.055,.028,.022),tr[:,None]*.65)          # rust has run from its eyes
        return a,r,e
    if pc.name in('hood','gown'):
        rid=np.clip(.5+.42*np.tanh(m['wr']),0,1)[:,None]; a=mix(col(*WOOL[0]),col(*WOOL[1]),(rid*.72+.28*ss(.25,.75,n1))*(.55+.45*cav))*(.80+.32*n2); a=mix(a,col(.110,.092,.090),(ss(.50,.78,n3)*rid*.50)*cav)      # worn thin on the ridges
        a=mix(a,col(.046,.048,.040),ss(.58,.76,noise(p,11,8.4,3))[:,None]*.30); st=ss(.55,.75,noise(p*A([1,1,.18],F),26,3.7,3))[:,None]*ss(1.30,1.48,z)[:,None]*ss(-.02,.10,p[:,1])[:,None]; a=mix(a,col(.120,.050,.024),st*.55)                                                                # rust and verdigris run down the back from the irons
        a*=(1-.35*m['fold']*0)[:,None]*(.90+.14*m['weave'])[:,None]; a*=(.28+.72*cav); return a,.93+0*z,e
    gr=np.clip(m['gr']*.5+.5,0,1)[:,None]; ir,ru=rusty(p,m,av)
    wood=mix(col(.055,.038,.028),col(.170,.143,.118),ss(.2,.9,gr)*.6+.4*n1)*(.75+.4*n2); wood=mix(wood,col(.120,.115,.110),ss(.45,.70,n3)*.55*cav); wood=mix(wood,col(.018,.012,.010),np.clip(m['split']+m['worm']*.8,0,1)[:,None]*.85); wood=mix(wood,col(.060,.070,.045),ss(.60,.74,noise(p,10,7.7,3))[:,None]*.45)
    hemp=mix(col(*HEMP[0]),col(*HEMP[1]),ss(.1,.95,gr)*.6+.4*n1)*(.65+.55*n2); blood=ss(.20,.30,-p[:,0])*ss(.40,.62,noise(p,14,6.6,3))*(z<1.53); hemp=mix(hemp,col(.075,.020,.016),blood[:,None]*.75); hemp=mix(hemp,col(.040,.030,.026),ss(.5,.72,n3)*.55)
    if pc.name=='gear': a=W_[0]*wood+W_[1]*hemp+W_[2]*wood+W_[4]*ir; r=(w[:,0]*(.80+.12*m['split'])+w[:,1]*.92+w[:,2]*.8+w[:,4]*(.46+.36*ru[:,0])); a*=(.24+.76*cav); return a,r,e
    # black bronze: green in the hollows, rubbed to the metal on the wires and the lip
    pat=(ss(.40,.62,noise(p,13,9.1,4))*.6+.75*ss(.74,.40,av)).clip(0,1)[:,None]; brz=mix(col(.050,.036,.030),col(.250,.165,.085),ss(.25,.85,n1)*.45+.55*ss(.72,.98,av)[:,None])*(.75+.4*n2); brz=mix(brz,mix(col(.030,.050,.044),col(.115,.175,.145),n2),pat*.72); drip=ss(.56,.70,noise(p*A([1,.35,.5],F),34,2.9,3))[:,None]; brz=mix(brz,col(.100,.150,.125),drip*.35)
    tong=mix(col(.090,.022,.014),col(.300,.085,.040),n2); a=W_[0]*brz+W_[1]*hemp*.7+W_[2]*wood+W_[3]*tong+W_[4]*mix(ir*.55,brz*.55,.4); r=w[:,0]*(.40+.38*pat[:,0]+.10*n2[:,0])+w[:,1]*.85+w[:,2]*.75+w[:,3]*.42+w[:,4]*(.62+.2*ru[:,0]); a*=(.26+.74*cav)
    dt=np.linalg.norm(p-TG.astype(F),axis=1); vein=ss(.40,.80,noise(p,85,2.,3)*1.25); k=w[:,3]*(.34+.72*vein); e+=mix(EM,HOT,ss(.5,1.05,k)[:,None])*k[:,None]*1.0
    ax=(p-BT.astype(F))@BA.astype(F); rr=np.linalg.norm((p-BT.astype(F))-ax[:,None]*BA.astype(F)[None],axis=1); inside=(ax>BH*.05)*(rr<np.interp(ax/BH,[0,.1,.38,.56,.70,.82,.91,1.],[.44,.50,.54,.58,.65,.745,.84,.96])*BR); g=inside*np.exp(-(dt/.105)**2)*(1-w[:,3]); e+=EM*(g*.62)[:,None]*(.35+.65*n1); dc=segd(p,CR); e+=EM*((1-w[:,3])*(.85*w[:,4]*ss(.012,.002,dc)+.20*np.exp(-(dc/.010)**2)*(ax<BH*.99)))[:,None]
    return a,r,e
def metal(pc,p,m,w):
    if pc.name=='gear': return w[:,4]*(.72-.50*m['rust'])
    if pc.name=='bell': return (w[:,0]*(.70-.45*ss(.42,.62,noise(p,13,9.1,4)))+w[:,4]*.45).clip(0,1)
    return 0*w[:,0]
RIPS=((.085,.030,.40),(.23,.016,.22),(.37,.040,.52),(.55,.020,.30),(.71,.034,.36),(.88,.018,.20))
def paint_cloth(X,Y,N_n):                                   # one heavy cloth to the ankle: worn thin on the ridges, soaked at the hem, ripped in a few places and frayed, never cut to ribbons
    n1=N_n(16,4,3.,4); st=N_n(300,3.,2.,3); s2=N_n(110,1.6,6.,3); mot=N_n(60,14,4.,3); fr=N_n(420,1.2,9.,2); a=mix(np.array(WOOL[0],F),np.array(WOOL[1],F)*1.1,(.45*ss(.25,.75,s2)+.35*ss(.3,.7,n1)+.2*st)[...,None])*(.80+.35*st)[...,None]; Hm=(s2*1.1+st*.5).astype(F); al=(Y<.86+.30*(N_n(46,.4,5.,3)-.5)+.12*(fr-.5)).astype(F)
    for k in SK:                                           # the folds the vertices make, shaded and frayed along their ridges
        q=(X>=k['u'][0]-.003)&(X<k['u'][1]+.003); U=(X-k['u'][0])/(k['u'][1]-k['u'][0]); pl=pleat(skang(k,U),k['s'],k['n']); sh=1-(1-ss(.0,.55,pl))*.66*ss(0,.25,Y); a[q]*=sh[q][:,None]; w_=(ss(.65,1.,pl)*ss(.40,.70,N_n(60,6,11.,3))*.42)[...,None]; a[q]=(a*(1-w_)+np.array([.110,.092,.090],F)*w_)[q]; Hm[q]+=(1.6*pl)[q]
        e=Y<.965+.10*(N_n(20,.0,5.,3)-.5)+.06*(fr-.5)-.05*ss(.6,.9,pl)
        for u_,w_r,d in RIPS: u_=(u_+.13*(k['n']==8))%1.; e&=~(np.abs(U-u_-.010*np.sin(Y*9+u_*40)-.006*(fr-.5))<w_r*np.clip((Y-(1-d))/d,0,1)**1.4)
        al[q]=e[q].astype(F)
    wet=ss(.45,1.05,Y+.35*(mot-.5))[...,None]; a=mix(a,np.array([.020,.015,.014],F),wet*.72); a=mix(a,np.array([.070,.060,.050],F),(ss(.55,.75,mot)*ss(.80,1.,Y)*.35)[...,None]); return a.astype(F),(.95-.25*wet[...,0]).astype(F),al,Hm
