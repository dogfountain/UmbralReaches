"""The Burrower: a mole that carried off the grave it was digging in. The mound, the headstone, the coffin's boards and the arm of the one who lay there ride on its back, so when it goes under all you see is one more grave; it has no eyes, and the star of its nose is a ring of dead men's fingers round a hole with a coal in it."""
from beast import *
import flesh
NAME='burrower'; EXTERNAL=True; CLAY=[(.20,.17,.19),(.52,.33,.28),(.66,.57,.42),(1.,.55,.12),(.16,.11,.08)]
BARE=SINEW; FACE=V(0,.80,.26)
def bristle(p,b,d,L,r,mat=SKIN,k=.008): b,d=V(*b),V(*d); d=d/np.linalg.norm(d); p.chain(crv([b-d*r,b+d*L*.5+V(0,0,.004),b+d*L-V(0,0,L*.12)],4),r*np.array([1.,.85,.5,.1]),k=k,mat=mat)
def arm(p,t,rng):
    s=side(t); h,n,q=leg_j(t); O=V(s,0,0); U=V(0,0,1); Y=V(0,1,0); p.cur='body'
    p.ell(h+V(-s*.050,-.010,.030),(.095,.145,.120),k=.040,mat=SKIN); mus(p,[(s*.030,.240,.440),(s*.140,.330,.440),h+V(s*.080,0,.040)],.050,k=.050,mat=SKIN)
    p.cur=f'leg_{t}_hip'; e=n+V(0,-.012,-.006); p.chain(crv([h+V(-s*.02,0,.0),h+(e-h)*.45+V(0,0,-.012),e],7),[.088,.090,.086,.079,.071,.063,.058],k=.030,mat=SKIN); mus(p,[h+V(s*.02,.052,.030),h+(e-h)*.55+V(0,.050,.020),e+V(0,.030,.0)],.044,k=.012,mat=SKIN,b=.4); mus(p,[h+V(s*.01,-.060,.030),h+(e-h)*.55+V(0,-.056,.016),e+V(-s*.004,-.030,.010)],.044,k=.012,mat=SKIN,b=.4); mus(p,[h+V(s*.02,0,.075),h+(e-h)*.6+V(0,0,.050),e+V(0,0,.030)],.036,k=.012,mat=SKIN,b=.35)
    for i in range(3): u=.16+.17*i; c=h+(e-h)*u; r_=.094-.008*i; th=np.linspace(-1.9,1.9,9); p.chain([c+Y*np.sin(a)*r_+U*np.cos(a)*r_-V(s*.010*np.cos(a),0,0) for a in th],.0085,k=.013,mat=SKIN)      # rolls of loose hide
    p.ell(e+V(s*.016,-.022,.030),(.026,.034,.030),k=.016,mat=SKIN)
    p.cur=f'leg_{t}_knee'; w=q+V(-s*.010,.004,.105); p.chain(crv([e,e+(w-e)*.35+V(s*.012,0,0),e+(w-e)*.7+V(s*.006,0,0),w],8),[.056,.064,.063,.054,.045,.038,.034,.037],k=.022,mat=SKIN)
    for d_,r in((Y*.036+O*.018,.036),(-Y*.036+O*.014,.036),(O*.042,.030),(-O*.034,.028),(Y*.040-O*.016,.026)): mus(p,[e+d_*.8,e+(w-e)*.33+d_*1.22,w+d_*.50],r,k=.008,mat=SKIN,b=.24,peak=.36)
    for i in range(16): u=rng.random(); a=rng.uniform(1.9,4.4); c=e+(w-e)*u*.75; r_=np.interp(u,[0,.35,1],[.058,.070,.050]); bristle(p,c+V(s*np.cos(a)*r_*.9 if rng.random()<.5 else -s*np.cos(a)*r_*.6,np.sin(a)*r_,.0),(s*.15,-.9,-.9),rng.uniform(.045,.080),.0110)
    for i in range(9): a=rng.uniform(-2.8,2.8); bristle(p,w+V(s*np.cos(a)*.034,np.sin(a)*.036,.012+.03*rng.random()),(s*np.cos(a)*.5,np.sin(a)*.5,-1.),rng.uniform(.035,.055),.0085)
    # the spade
    p.cur=f'leg_{t}_foot'; c=q+V(s*.004,.026,.050); p.chain([w,w-U*.030+Y*.008],[.040,.044],k=.016,mat=BARE); p.ell(c,(.092,.088,.034),k=.020,mat=BARE,pitch=-.16); p.ell(c+V(s*.010,.050,.000),(.094,.046,.028),k=.020,mat=BARE,pitch=-.20)
    for j,(an,L,cl) in enumerate(((-.50,.048,.115),(-.16,.066,.150),(.16,.072,.165),(.50,.066,.150),(.92,.048,.120))):
        u=V(s*np.sin(an),np.cos(an),0); b=c+V(s*(-.052+.030*j),.050-.004*j*j,-.002); k_=b+u*L*.55+U*.016; f=b+u*L+U*.004; p.chain(crv([b-u*.03,k_,f],6),[.022,.0225,.0230,.0245,.0225,.0190],k=.008,mat=BARE); m_=f+u*cl*.40-U*.010; p.chain([b-u*.02+U*.020,k_+U*.018],[.0050,.0060],k=.005,mat=BARE)
        jt=rng.uniform(.90,1.05); p.ell(m_,(.0205,cl*.52*jt,.0125),k=.004,mat=BONE,yaw=-s*an,pitch=-.17); p.chain(crv([f-U*.002,m_+U*.005,f+u*cl*.94*jt-U*.030],6),[.0150,.0165,.0150,.0115,.0070,.0020],k=.006,mat=BONE)
    p.chain(crv([c+V(-s*.060,-.010,.0),c+V(-s*.105,.030,.002),c+V(-s*.118,.085,-.020)],6),[.020,.019,.017,.014,.009,.002],k=.008,mat=BARE); [bristle(p,c+V(s*(-.07+.028*i),-.060+.006*abs(i-2),.010),(s*(-.3+.15*i),-1,-.1),.045,.0075,mat=BARE,k=.005) for i in range(5)]
def hind(p,t,rng):
    s=side(t); h,n,q=leg_j(t); O=V(s,0,0); U=V(0,0,1); Y=V(0,1,0); p.cur='body'; p.ell(h+V(-s*.050,0,.010),(.085,.120,.105),k=.040,mat=SKIN)
    p.cur=f'leg_{t}_hip'; e=n+V(0,.008,-.012); p.chain(crv([h,h+(e-h)*.5+V(0,0,-.006),e],6),[.070,.068,.060,.051,.043,.040],k=.028,mat=SKIN); mus(p,[h+V(s*.02,.048,.010),h+(e-h)*.55+V(0,.046,.010),e+V(0,.018,0)],.034,k=.012,mat=SKIN,b=.35); mus(p,[h+V(s*.02,-.052,.010),h+(e-h)*.5+V(0,-.052,.004),e+V(0,-.020,0)],.036,k=.012,mat=SKIN,b=.35); p.ell(e+V(s*.010,.010,.018),(.024,.026,.022),k=.014,mat=SKIN)
    p.cur=f'leg_{t}_knee'; w=q+V(-s*.006,-.010,.070); p.chain(crv([e,e+(w-e)*.4+V(s*.012,-.006,0),w],8),[.040,.042,.040,.035,.030,.0255,.0235,.0245],k=.018,mat=SKIN); mus(p,[e+V(s*.012,-.022,0),e+(w-e)*.34+V(s*.016,-.030,0),w+V(0,-.018,.02)],.026,k=.010,mat=SKIN,b=.3); mus(p,[e+V(s*.012,.020,0),e+(w-e)*.34+V(s*.018,.022,0),w+V(0,.012,.02)],.021,k=.010,mat=SKIN,b=.3)
    p.cur=f'leg_{t}_foot'; c=q+V(s*.004,.010,.028); p.chain([w,c+V(0,-.022,.004)],[.0240,.0260],k=.014,mat=BARE); p.ell(c+V(0,.012,0),(.036,.052,.022),k=.014,mat=BARE); digits(p,t,c+V(0,.030,-.004),[(s*np.sin(a),np.cos(a)) for a in(-.45,-.12,.18,.50,.95)],[.062,.074,.076,.068,.054],r=.0125,arch=.022,claw=.046,mat=BARE,flat=.004)
def body():
    rng=np.random.default_rng(6); p=BP(); p.cur='body'
    p.ell((0,.200,.310),(.215,.250,.180),k=.06,mat=SKIN); p.ell((0,-.110,.300),(.240,.300,.185),k=.06,mat=SKIN); p.ell((0,-.350,.300),(.190,.190,.160),k=.06,mat=SKIN); p.ell((0,.270,.400),(.190,.180,.115),k=.07,mat=SKIN); p.cur='front'; p.ell((0,.420,.335),(.160,.150,.145),k=.06,mat=SKIN); p.cur='body'
    for i in range(5):                                       # hide too big for it, in rolls along the flanks
        for x in(1,-1): y=.15-.12*i; p.chain(crv([(x*.150,y+.030,.150),(x*(.226+.006*(i%2)),y+.012,.235),(x*(.236-.010*(i==4)),y-.012,.330)],8),[.006,.011,.0145,.016,.0155,.013,.010,.006],k=.034,mat=SKIN)
    for x in(1,-1): p.cur='front'; [p.chain(crv([(x*.050,.470+.034*i,.205+.004*i),(x*(.128-.010*i),.462+.034*i,.300),(x*(.105-.010*i),.455+.034*i,.420)],7),.0125,k=.016,mat=SKIN) for i in range(2)]
    for i in range(70): a=rng.uniform(-2.7,-.45); y=rng.uniform(-.44,.30); p.cur='body'; c=V(np.cos(a)*.222,y,.300+np.sin(a)*.172); bristle(p,c,(np.cos(a)*.30,-1.,-.55),rng.uniform(.045,.080),rng.uniform(.0085,.012))       # clumped belly fur, wet with earth
    p.cur='tail'; TP=crv([(0,-.500,.345),(.020,-.610,.340),(.060,-.720,.270),(.085,-.820,.165),(.060,-.905,.110)],20); p.chain(TP,np.linspace(.036,.007,20),k=.020,mat=BARE); [p.ell(c,(r,)*3,k=.004,mat=BARE) for c,r in zip(TP[3:18:1],np.linspace(.0325,.0125,15))]; [bristle(p,TP[i],(rng.normal(0,.7),-1,rng.normal(0,.5)),.050,.0060,k=.004) for i in range(4,19,2)]
    snout(p,np.random.default_rng(11))
    for t in LEGS: (arm if t[0]=='f' else hind)(p,t,rng)
    return p
def finger(p,b,d0,d1,L,r,rng):
    d0,d1=[V(*q)/np.linalg.norm(q) for q in(d0,d1)]; a=b+d0*L*.42; m=lerp(d0,d1,.55); m/=np.linalg.norm(m); c=a+m*L*.32; e=c+d1*L*.26; q=crv([b,a,c,e],13); p.chain(q,r*np.array([1.10,.98,.92,.95,1.14,1.12,.92,.86,.98,.98,.84,.76,.60]),k=.005,mat=BARE); o=d0-d1*np.dot(d0,d1); o/=np.linalg.norm(o)+1e-9; p.chain([e-d1*.010+o*r*.45,e+d1*.002+o*r*.42,e+d1*.012+o*r*.05],[r*.52,r*.56,r*.18],k=.0012,mat=BONE)
def snout(p,rng):
    p.cur='front'; c0=crv([(0,.440,.340),(0,.560,.335),(0,.665,.310),(0,.760,.275),(0,.835,.248)],11); R=np.interp(np.linspace(0,1,11),[0,.3,.55,.8,1],[.140,.112,.080,.052,.043])
    for i in range(10): p.cur='front' if i<4 else 'head'; p.cone(c0[i],c0[i+1],R[i],R[i+1],k=.03,mat=SKIN)
    p.cur='head'
    for x in(1,-1):
        mus(p,[(x*.075,.545,.395),(x*.074,.625,.350),(x*.044,.720,.292)],.036,k=.018,mat=SKIN); mus(p,[(x*.090,.560,.300),(x*.070,.650,.262),(x*.036,.740,.236)],.028,k=.016,mat=SKIN); p.chain(crv([(x*.0750,.640,.352),(x*.0700,.662,.349),(x*.0610,.684,.338)],5),[.0035,.0062,.0070,.0062,.0035],k=.004,mat=SKIN); p.ell((x*.0745,.664,.344),(.006,.017,.0030),k=.003,mat=BARE,op=1,pitch=-.25)      # where the eyes were, grown shut
        for i in range(3): p.chain(crv([(x*.012,.705+.034*i,.336-.018*i),(x*.034,.700+.034*i,.322-.018*i),(x*(.050-.005*i),.694+.034*i,.290-.014*i)],6),[.004,.0062,.0066,.0064,.0055,.003],k=.007,mat=SKIN)       # wrinkles of the snout
    p.ell((0,.838,.2465),(.0310,.072,.0310),k=.003,mat=BARE,op=1,pitch=-.347)          # hollow behind the star
    # the mouth under it: chisels
    p.ell((0,.735,.212),(.024,.062,.020),k=.010,mat=BARE,op=1); p.chain(crv([(0,.580,.232),(0,.660,.200),(0,.735,.184),(0,.775,.182)],7),[.052,.046,.038,.030,.0235,.0190,.0165],k=.014,mat=SKIN); p.ell((0,.735,.202),(.014,.045,.010),k=.006,mat=BARE,op=1)
    for x in(1,-1): p.chain(crv([(x*.0088,.776,.236),(x*.0092,.792,.208),(x*.0088,.788,.176)],6),[.0088,.0092,.0090,.0082,.0066,.0036],k=.002,mat=BONE); p.chain(crv([(x*.0072,.758,.186),(x*.0076,.778,.203),(x*.0076,.784,.222)],5),[.0072,.0076,.0070,.0056,.0028],k=.002,mat=BONE); [p.cone((x*(.018+.003*i),.752-.020*i,.224),(x*(.018+.003*i),.753-.020*i,.206),.0050,.0016,k=.001,mat=BONE) for i in range(3)]
    for i in range(16): a=rng.uniform(.2,2.9); p.cur='front'; c=V(np.cos(a)*.112,.500+.03*rng.random(),.335+np.sin(a)*.105); bristle(p,c,(np.cos(a)*.5,-1.,np.sin(a)*.4),rng.uniform(.045,.07),.0105)
def head():
    rng=np.random.default_rng(11); p=BP(); p.cur='head'
    # the star: fingers round a hole
    S=V(0,.848,.243); n=V(0,.94,-.34); n/=np.linalg.norm(n); e1=V(1,0,0); e2=np.cross(e1,n); p.tor(S+n*.002,n,.032,.0130,k=.010,mat=BARE); p.cone(S-n*.062,S,.040,.042,k=.010,mat=BARE); p.ell(S+n*.006,(.0225,.050,.0225),k=.006,mat=DARK,op=1,pitch=-.347); p.ell(S-n*.031,(.0190,.0130,.0190),k=.004,mat=EMBER,pitch=-.347); [p.chain(crv([S+(e1*np.cos(a)+e2*np.sin(a))*.024-n*.004,S+(e1*np.cos(a+.3)+e2*np.sin(a+.3))*.019-n*.018,S+(e1*np.cos(a+.5)+e2*np.sin(a+.5))*.012-n*.032],5),[.0050,.0046,.0040,.0034,.0030],k=.004,mat=BARE) for a in np.arange(9)*.698]
    N=13
    for i in range(N):
        a=2*np.pi*(i+.25)/N+rng.normal(0,.05); u=e1*np.cos(a)+e2*np.sin(a); L=(.120,.104,.112,.092,.128,.098,.060,.116,.104,.126,.094,.118,.108)[i]; tw=np.cross(n,u)*rng.normal(0,.28); f_=rng.uniform(.30,.62); g_=rng.uniform(.9,2.1); finger(p,S+u*.036+n*.002,u+n*f_+tw,u*.55+n*g_+tw*.5,L,rng.uniform(.0098,.0118),rng)
        t_=S+u*.0235+n*.006; p.cone(t_,t_-u*.011+n*.003,.0042,.0010,k=.001,mat=BONE)
    return p
MC=V(.035,-.085,.655); _y,_p,_r=.22,-.20,-.24
_cz,_sz,_cx,_sx,_cr,_sr=np.cos(_y),np.sin(_y),np.cos(_p),np.sin(_p),np.cos(_r),np.sin(_r); RM=A([[_cz,-_sz,0],[_sz,_cz,0],[0,0,1]])@A([[1,0,0],[0,_cx,-_sx],[0,_sx,_cx]])@A([[_cr,0,_sr],[0,1,0],[-_sr,0,_cr]]); SL=lambda x,y,z:MC+RM@V(x,y,z)
def stone():
    p=BP(); p.cur='body'; p.box(tuple(MC),(.108,.030,.130),.006,_r,k=.004,mat=DARK,yaw=_y,pitch=_p); a,b=SL(0,-.030,.105),SL(0,.030,.105); p.cyl(a,b,.108,.108,.006,k=.004,mat=DARK)
    for d in(-1,1): p.cyl(SL(0,d*.0245,.105),SL(0,d*.050,.105),.086,.086,.005,k=.007,mat=DARK,op=1); p.box(tuple(SL(0,d*.0372,.030)),(.086,.0127,.095),.005,_r,k=.007,mat=DARK,op=1,yaw=_y,pitch=_p)      # a sunk panel, its edge left standing
    for d in(-1,1): p.chain(crv([SL(-.012,d*.0235,.075),SL(-.026,d*.0245,.108),SL(-.006,d*.0245,.140),SL(.004,d*.0235,.178)],7),[.006,.014,.0165,.0150,.0115,.0070,.0015],k=.006,mat=DARK); p.chain(crv([SL(.010,d*.0235,.075),SL(.026,d*.0245,.105),SL(.010,d*.0235,.142)],5),[.006,.012,.0125,.008,.0015],k=.006,mat=DARK)       # the Kindlers' flame
    p.rbox(tuple(SL(.115,.0,.190)),(.060,.09,.050),.004,.020,k=.003,mat=DARK,op=1,yaw=_y+.2,pitch=_p,roll=_r+.55); p.rbox(tuple(SL(-.118,.02,.020)),(.020,.05,.030),.004,.014,k=.003,mat=DARK,op=1,yaw=_y,pitch=_p,roll=.3)
    return p
WOOD=SKIN; ROOTS=SINEW; EARTH=DARK
def mound():
    rng=np.random.default_rng(8); p=BP(); p.cur='body'; E=lambda c,r,k=.03,**q:p.ell(c,r,k=k,mat=EARTH,**q)
    E((0,-.050,.430),(.292,.400,.150),.04); E((.030,.170,.482),(.205,.190,.100),.04); E((-.030,-.200,.505),(.205,.190,.105),.04); E((.035,-.085,.560),(.150,.110,.060),.03)
    for i in range(84): a=rng.uniform(0,6.28); q=np.sqrt(rng.uniform(.15,1.)); c=V(np.cos(a)*.275*q,-.04+np.sin(a)*.385*q,.428+.165*np.sqrt(max(1-q*q*.93,0))); r=rng.uniform(.016,.052); p.rbox(tuple(c),(r,r*rng.uniform(.7,1.1),r*rng.uniform(.5,.8)),r*.45,.012,k=.012,mat=EARTH,yaw=rng.uniform(0,3),pitch=rng.normal(0,.3),roll=rng.normal(0,.3))
    p.rbox((0,-.05,.240),(.50,.60,.118),.01,.050,k=.012,mat=EARTH,op=1)                                                     # torn off along a ragged edge
    n=30
    for i in range(n): a=2*np.pi*i/n+rng.normal(0,.05); c=V(np.cos(a)*(.276+.014*rng.normal()),-.05+np.sin(a)*(.385+.012*rng.normal()),.378+.012*rng.normal()); r=rng.uniform(.024,.044); p.rbox(tuple(c),(r*1.1,r*.8,r*.72),r*.4,.014,k=.014,mat=EARTH,yaw=a+np.pi/2+rng.normal(0,.3),pitch=rng.normal(0,.25),roll=rng.normal(0,.25))
    for i in range(26): a=rng.uniform(.15,2.99); x=np.cos(a)*rng.uniform(.10,.24); y=.30+.10*np.sin(a)*rng.random(); r=rng.uniform(.012,.030); p.rbox((x,y,.500-.35*x*x-.55*(y-.26)),(r,r*.9,r*.6),r*.45,.010,k=.010,mat=EARTH,yaw=rng.uniform(0,3),pitch=rng.normal(-.3,.3))      # what spilled down over the shoulders
    a=np.linspace(0,2*np.pi,57); ring=np.stack([np.cos(a)*.246,-.075+np.sin(a)*.322,.360+.006*np.sin(5*a)],1); p.chain(ring,.0125+.005*np.sin(7*a)*np.sin(3*a+1),k=.006,mat=EMBER)       # a light under the turf
    for i in range(30): a=rng.uniform(0,6.28); c=V(np.cos(a)*.262,-.07+np.sin(a)*.345,.372); L=rng.uniform(.07,.17); w=V(np.cos(a),np.sin(a),0); p.chain(crv([c-w*.02+V(0,0,.012),c+w*rng.uniform(.012,.030)+V(0,0,-L*.35),c+w*rng.uniform(.0,.035)+V(rng.normal(0,.02),rng.normal(0,.02),-L)],6),np.array([.0072,.0062,.0052,.0042,.0030,.0009])*rng.uniform(.8,1.25),k=.005,mat=ROOTS)      # roots hanging
    for g in range(11):                                      # dead grass still standing in it
        a=rng.uniform(0,6.28); q=rng.uniform(.45,.92); c=V(np.cos(a)*.27*q,-.07+np.sin(a)*.35*q,.430+.165*np.sqrt(1-q*q*.93)+.004)
        for _ in range(4): L=rng.uniform(.085,.160); d=V(rng.normal(0,.35),rng.normal(-.25,.35),1.); d/=np.linalg.norm(d); b=c+V(rng.normal(0,.010),rng.normal(0,.010),0); p.chain(crv([b-d*.012,b+d*L*.55,b+d*L+V(d[0]*.02,d[1]*.03-.010,-L*.18)],5),[.0062,.0056,.0046,.0032,.0008],k=.003,mat=ROOTS)
    # the coffin, broken through
    for i,(x,L,z,yw) in enumerate(((.085,.235,.012,.42),(.158,.300,.020,.47),(.232,.190,.002,.55))):
        c=V(x+.045,-.372-.012*i,.590+z); u=V(np.sin(yw)*np.cos(.64),-np.cos(yw)*np.cos(.64),np.sin(.64)); p.box(tuple(c),(.0335,L*.62,.0115),.0025,.14*(i-1),k=.002,mat=WOOD,yaw=yw,pitch=-.64-.05*i,dir=u); tp=c+u*L*.62
        for q in range(3): p.ell(tuple(tp+V(np.cos(yw),np.sin(yw),0)*(.024*(q-1))+u*rng.uniform(-.014,.010)),(.0125,.030+.018*rng.random(),.03),k=.003,mat=WOOD,op=1,yaw=yw+rng.normal(0,.2),pitch=-.64)
    p.box((.228,-.300,.560),(.118,.0170,.0090),.0025,-.10,k=.002,mat=WOOD,yaw=.47,pitch=.92,dir=(.89,.45,0))
    [p.ell((x_,y_,z_),(.0070,)*3,k=.001,mat=BONE) for x_,y_,z_ in ()]
    # and the one who lay in it
    s0,s1,s2=V(-.120,-.200,.545),V(-.285,-.330,.640),V(-.372,-.405,.455); p.bone(s0,s1,.0145,k=.005,h0=1.4,h1=1.7); d=(s2-s1)/np.linalg.norm(s2-s1); o=np.cross(d,V(0,1,0)); o/=np.linalg.norm(o); p.bone(s1+o*.011,s2+o*.010,.0098,k=.004,bow=tuple(o*.010)); p.bone(s1-o*.011,s2-o*.010,.0088,k=.004,bow=tuple(-o*.012)); p.ell(s1-d*.012,(.018,.018,.018),k=.006,mat=BONE)
    for j in range(5): p.ell(s2+d*.014+V((j%3-1)*.012,(j//3)*.012-.004,-.006*(j//3)),(.0088,)*3,k=.004,mat=BONE)
    for j in range(5):
        v=(j-2)*.0125; b=s2+d*.028+V(v*.55,v*.75,0); m=b+d*.052+V(v*.5,v*.8,0); L=(.060,.074,.080,.072,.050)[j]; hk=V(.018,.030,0); p.chain([b,b*.5+m*.5,m],[.0060,.0046,.0062],k=.003,mat=BONE); k1=m+d*L*.48+hk*.2; k2=k1+d*L*.30+hk*.55; k3=k2+d*L*.18+hk*.7; p.chain([m,lerp(m,k1,.5),k1,lerp(k1,k2,.5),k2,k3],[.0060,.0044,.0056,.0040,.0048,.0016],k=.002,mat=BONE)
    p.chain([s1+d*.01,s1+d*.04,s1+d*.09+V(0,0,-.02)],[.021,.019,.012],k=.006,mat=ROOTS)                                                                                                # a cuff of what it was buried in
    for i in range(4): x0=-.150-.012*i; y0=-.020-.055*i; p.chain(crv([(x0+.07,y0,.545),(x0-.030,y0+.006,.560+.016*(i%2)),(x0-.095,y0+.004,.475),(x0-.098+.012*i,y0+.006,.420)],10),[.0080,.0092,.0098,.0100,.0100,.0098,.0094,.0088,.0076,.0040],k=.005,mat=BONE)      # ribs, arching out of the earth
    return p
AGG=dict(body=6,mound=7); PARTS=dict(body=(body,(-.80,-.95,-.01),(.80,.90,.62),.0042,13600),mound=(mound,(-.50,-.64,.14),(.42,.46,.92),.0038,6600),stone=(stone,(-.16,-.24,.46),(.24,.08,.90),.0030,800),head=(head,(-.19,.74,.05),(.19,1.04,.44),.0022,4000))
DENS=dict(body=1.,mound=1.,stone=1.3,head=1.6); WBLEND=dict(body=.016,mound=.004,stone=.004,head=.014); WSMOOTH=dict(body=9,mound=0,stone=0,head=5); WFROM={}
def height(pc,p,w):
    h,m=flesh.relief(pc,p,w,DS,1.4,veins=.9,crease=.8)
    if pc.name in('body','head'): fine=(lic(p,pc.vol,210*DS,4.4,.0022/DS,9)-.5)/.105; m['fine']=fine; h=w[:,0]*(.00055*m['fib']+.0011*m['lump']+.00035*fine)+w[:,1]*(-.00030*m['pore']-.0011*m['crease']*ss(.35,.55,noise(p,6,4.4,3))+.0010*m['lump']+.0009*m['vein']+.00018*m['fib'])+w[:,2]*(.0006*m['fib']-.0010*m['crack']+.0008*m['lump'])+w[:,3]*.0018*m['lump']
    if pc.name=='mound': c1,c2=worley(p,52,3.1); gr=1-ss(0.,.14,c2-c1); f=noise(p,120,2.2,3)-.5; m['clod']=gr; h=w[:,4]*(.0050*(noise(p,34,5.1,3)-.5)-.0022*gr+.0018*f)+w[:,0]*(.0010*m['fib']-.0010*m['crack'])+w[:,1]*.0007*m['fib']+w[:,2]*(.0004*m['fib']-.0008*m['crack'])+w[:,3]*.002*m['lump']
    if pc.name=='stone':
        q=(p-MC.astype(F))@RM.astype(F); row=q[:,2]/.0300; ln=np.abs(row-np.floor(row)-.5); r_=np.floor(row); st=noise(np.stack([q[:,0]*105+r_*7.7,q[:,2]*22,0*r_],1).astype(F),1.,3.,1); m['word']=ss(.44,.60,st)*ss(.30,.17,ln)*ss(.074,.066,np.abs(q[:,0]))*ss(.058,.052,q[:,2])*ss(.40,.54,noise(p,9,4.,2)); sp=np.abs(noise(p,6.5,1.8,2)-.5); m['split']=(1-ss(.004,.022,sp))*ss(.50,.60,noise(p,5,6.6,2)); wv,_=worley(p,95,2.); m['pit']=1-ss(.05,.40,wv); h=.0016*(noise(p,30,7.7,4)-.5)-.0006*m['pit']*ss(.45,.6,noise(p,16,1.7,2))-.0013*m['word']-.0011*m['split']
    return h,m
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; n=noise(p,9,1.1,4); n2=noise(p,60,6.1,3); n3=noise(p,20,2.9,3); fib=np.clip(m['fib']*.5+.5,0,1); cav=ss(.20,.78,av)[:,None]; e=np.zeros((len(p),3),F); N1=lambda x:x[:,None]
    if pc.name in('body','head'):
        dirt=np.maximum(ss(.20,.02,z+.10*(n-.5))*.85,ss(.24,.40,z+.10*(n-.5))*ss(.52,.30,np.abs(p[:,0]))*.55*(pc.name=='body')); a,r=flesh.dead(p,m,w,av,pale=(.088,.074,.086),deep=(.034,.028,.036),bruise=(.048,.034,.046),mould=(.075,.060,.056),dirt=dirt,blot=.45,bone=((.24,.165,.085),(.52,.40,.24)),raw=((.05,.02,.02),(.2,.08,.07))); a=a*(1+w[:,0:1]*(.26*(N1(fib)-.5)+.16*N1(m['fine'])))
        s=mix(col(.185,.115,.108),col(.440,.345,.310),N1(ss(.28,.70,n))); s=mix(s,col(.115,.062,.078),N1(ss(.50,.68,n3)*.55)); s=mix(s,s*.45,N1(m['crease']*.55)); s=mix(s,col(.16,.055,.075),N1(m['vein']*.5)); s=mix(s,col(.035,.024,.019),N1(np.clip(dirt*1.1*ss(.25,.55,n2+.35*(1-av)),0,.9)))
        a=a*(1-w[:,1:2])+w[:,1:2]*s*(.34+.66*cav); r=r*(1-w[:,1])+w[:,1]*(.62+.14*n2)
        if pc.name=='head':
            c=V(0,.822,.252).astype(F); d=np.linalg.norm(p-c,axis=1); g=np.exp(-(np.maximum(d-.022,0)/.034)**2)*(1-w[:,3])*np.clip(((c-p)*gn).sum(1)/(d+1e-3)*.75+.25,0,1); k=w[:,3]*(.42+.85*ss(.45,.82,noise(p,95,2.,3)*1.3)); e=col(1.,.34,.06)*N1(k)+col(1.,.27,.07)*(a*1.5+.015)*N1(g)*2.4+col(1.,.30,.05)*N1(np.maximum(w[:,4],w[:,3]*.4)*np.exp(-(np.maximum(d-.012,0)/.026)**2))*.42
            blue=ss(.085,.145,d)*w[:,1]; a=mix(a,a*col(.62,.55,.66),N1(blue*.7))
    elif pc.name=='mound':
        ea=mix(col(.020,.014,.011),col(.098,.066,.046),N1(ss(.25,.75,n2)*.6+.4*n)); ea=mix(ea,col(.012,.009,.008),N1(m['clod']*.6)); tp=np.clip(gn[:,2],0,1)*ss(.44,.54,z); ea=mix(ea,mix(col(.030,.034,.020),col(.105,.108,.062),N1(n2)),N1(ss(.42,.60,n3)*tp*.85)); pb=ss(.78,.86,noise(p,75,9.,2)); ea=mix(ea,col(.20,.18,.165),N1(pb*.7))
        ro=mix(col(.055,.034,.022),col(.205,.140,.088),N1(fib*.6+.4*n)); ro=mix(ro,mix(col(.150,.125,.075),col(.330,.280,.175),N1(fib)),N1(ss(.50,.56,z)*(np.abs(p[:,0]+.31)>.11))); wd=mix(col(.052,.036,.028),col(.205,.155,.118),N1(ss(.2,.8,fib)*.7+.3*n)); wd=mix(wd,col(.030,.022,.018),N1(ss(.55,.70,n3)*.55+.4*m['crack']).clip(0,.9)); bo=mix(col(.300,.225,.140),col(.600,.500,.350),N1(ss(.3,.7,n))); bo=mix(bo,col(.040,.028,.020),N1(ss(.45,.68,n3+.25*(1-av))*.75))
        a=(w[:,4:5]*ea+w[:,1:2]*ro+w[:,0:1]*wd+w[:,2:3]*bo+w[:,3:4]*col(.02,.012,.01))*(.30+.70*cav); r=w[:,4]*.96+w[:,1]*.88+w[:,0]*.86+w[:,2]*.58+w[:,3]*.6; k=w[:,3]*(.10+1.05*ss(.42,.72,noise(p,34,2.,3)*1.25)); gl=ss(.415,.375,z)*(1-w[:,3])*np.clip(1-ss(.0,.085,np.abs(np.hypot(p[:,0]/.246,(p[:,1]+.075)/.322)-1)*.28),0,1)*np.clip(.35-gn[:,2],0,1); ck=m['clod']*w[:,4]*ss(.150,.085,np.linalg.norm(p[:,:2]-MC[:2].astype(F),axis=1))*ss(.56,.60,z+.02*n)*ss(.45,.60,n3)
        e=col(1.,.42,.10)*N1(k)+col(1.,.27,.06)*(a*1.6+.012)*N1(gl)*1.8+col(1.,.34,.07)*N1(ck)*.38
    else:
        q=(p-MC.astype(F))@RM.astype(F); s=mix(col(.105,.100,.110),col(.255,.243,.246),N1(ss(.25,.75,n)*.6+.4*n2)); s=mix(s,col(.080,.074,.080),N1(ss(.50,.75,noise(np.stack([p[:,0]*34,p[:,1]*34,z*4],1).astype(F),1.,2.,3))*.50)); s=mix(s,col(.300,.290,.190),N1(ss(.60,.68,noise(p,26,8.1,3))*.55)); s=mix(s,col(.050,.056,.034),N1(ss(-.02,-.10,q[:,2]+.05*(n2-.5))*.8)); s=mix(s,s*.45,N1(np.clip(m['word']+m['split']*.8,0,1))); a=s*(.32+.68*cav); r=.90-.06*n2
    return a,r,e
