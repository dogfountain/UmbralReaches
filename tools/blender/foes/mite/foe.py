"""The Mite: a tick that hatched in a dead man's head and never moved out. It wears the skull like a hermit crab, its own pincers working where the jaw was, its legs out through the holes; the sac has burst the back of the bone open, and what it carries for the Brood Mother can be seen curled up in the light."""
from beast import *
import flesh
NAME='mite'; EXTERNAL=True; CLAY=[(.40,.33,.36),(.20,.13,.17),(.66,.58,.45),(.30,.95,.80),(.12,.09,.11)]
SO=V(0,.085,.334); SC=1.70; SP=.17; FACE=V(0,.30,.36)
def leg(p,t,k,rng):
    s=side(t); h,n,q=leg_j(t); fy=1. if t[0]=='f' else -1.; O=V(s,0,0); U=V(0,0,1); Y=V(0,1,0)
    a,b,c=(h+V(-s*.040,-fy*.050,-.040),n+V(0,fy*.045,.0),q+V(0,fy*.075,.0)) if k==0 else (h+V(-s*.040,-fy*.120,-.040),n+V(-s*.030,-fy*.085,-.030),q+V(-s*.035,-fy*.105,.0)); f=1. if k==0 else .82
    p.cur=f'leg_{t}_hip'; p.ell(a+O*.012,(.034*f,.032*f,.032*f),k=.014,mat=SKIN); m=lerp(a,b,.52)+U*.012; p.chain([a,m,b],f*np.array([.0215,.0265,.0165]),k=.010,mat=SKIN); p.ell(b+U*.003,(.0205*f,.0200*f,.0205*f),k=.006,mat=SINEW); d=b+U*.034+O*.010; p.cone(b+U*.010,d,.0095*f,.0012,k=.006,mat=BONE)
    p.cur=f'leg_{t}_knee'; m1=lerp(b,c,.44)+O*.020; p.chain([b,lerp(b,m1,.45)+O*.004,m1],f*np.array([.0165,.0215,.0130]),k=.008,mat=SKIN); p.ell(m1,(.0150*f,.0145*f,.0150*f),k=.005,mat=SINEW); w=c+U*.030; [p.cone(lerp(b,m1,v_),lerp(b,m1,v_)+O*.026*f+Y*fy*.010-U*.012,.0062*f,.0008,k=.004,mat=BONE) for v_ in(.40,.78)]; p.chain([m1,lerp(m1,w,.5)+O*.003,w],f*np.array([.0125,.0130,.0075]),k=.006,mat=SKIN)
    p.cur=f'leg_{t}_foot'; p.chain([w,lerp(w,c,.6)-O*.004,c+U*.003-O*.010],[.0078*f,.0056*f,.0014],k=.004,mat=BONE)
def body():
    rng=np.random.default_rng(2); p=BP(); p.cur='body'; p.ell((0,.020,.272),(.104,.180,.058),k=.03,mat=SKIN); p.ell((0,-.110,.285),(.092,.120,.062),k=.03,mat=SKIN); p.ell((0,.030,.340),(.070,.115,.060),k=.04,mat=SKIN)
    p.cur='front'; p.ell((0,.225,.262),(.080,.110,.046),k=.03,mat=SKIN); p.cur='head'; p.ell((0,.368,.258),(.060,.082,.042),k=.022,mat=SKIN)
    for x in(1,-1):                                          # pincers, feelers
        p.chain(crv([(x*.026,.415,.258),(x*.050,.475,.252),(x*.046,.535,.232),(x*.014,.565,.206)],8),[.0190,.0215,.0215,.0195,.0165,.0130,.0085,.0016],k=.006,mat=BONE); [p.cone(V(x*(.040-.006*i),.490+.026*i,.240-.008*i),V(x*(.020-.006*i),.500+.024*i,.226-.008*i),.0065,.0010,k=.002,mat=BONE) for i in range(2)]
        p.chain(crv([(x*.044,.390,.268),(x*.088,.440,.292),(x*.098,.500,.250),(x*.084,.540,.196)],7),[.0125,.0130,.0125,.0115,.0100,.0080,.0022],k=.006,mat=SKIN)
        for i,(y,z,r_) in enumerate(((.420,.286,.0125),(.392,.296,.0090))): p.ell((x*(.020+.017*i),y,z),(r_,)*3,k=.0012,mat=EMBER)
    for t in LEGS:
        for k in(0,1): leg(p,t,k,rng)
    return p
def shell():
    rng=np.random.default_rng(3); p=BP(); p.cur='body'; skullprims(p,SO,SC,yaw=np.pi,pitch=-SP,eyes=False)
    for r in p.p:
        if r[1]==1 and r[3]==EMBER: r[3]=DARK
    C=lambda c,r,k=.004,**q:p.ell((c[0],c[1]+.010,c[2]+.049),r,k=k,mat=DARK,op=1,**q); C((0,.070,.392),(.103,.130,.104),k=.006); C((0,.088,.255),(.075,.078,.072),k=.008)            # hollow
    C((.010,-.165,.440),(.150,.115,.150))                                                                                                                      # burst open behind
    for i in range(9): a=-1.05+i*.30+rng.normal(0,.07); C((np.sin(a)*.118,-.060+.045*rng.random(),.440+np.cos(a)*.128),(.018+.014*rng.random(),.055+.045*rng.random(),.026),yaw=rng.normal(0,.35),pitch=rng.normal(.2,.2))      # in points, between the cracks
    C((-.070,.105,.555),(.034,.028,.050),yaw=.5); C((-.052,.140,.560),(.014,.040,.040),yaw=-.5)                                                                # and where something hit it, long ago
    for x in(1,-1): C((x*.115,.060,.335),(.045,.075,.035),k=.008)                                                                                             # legs pass here
    return p
def sac():
    p=BP(); p.cur='body'; p.ell((0,.110,.462),(.082,.105,.080),k=.04,mat=EMBER); p.ell((0,-.030,.460),(.100,.120,.100),k=.05,mat=EMBER); p.cur='tail'; p.ell((.008,-.178,.446),(.150,.165,.142),k=.05,mat=EMBER,pitch=.20); p.ell((-.014,-.285,.400),(.108,.108,.100),k=.05,mat=EMBER); p.ell((.012,-.392,.360),(.026,.036,.022),k=.030,mat=SINEW)
    f=Field(p,(-.25,-.5,.15),(.25,.25,.7))
    for a0 in(-1.45,-.80,-.22,.42,1.02,1.6):                 # straps of skin that hold it, drawn to the spinneret
        q=[]
        for u in np.linspace(0,1,10): y=.005-.385*u; c=V(.004,y,.452-.092*u**1.6); a_=a0+.16*np.sin(3*u+a0*5); d=V(np.sin(a_),0,np.cos(a_)); s=np.linspace(.005,.25,120); q.append(c+d*(s[np.argmax(f.pts((c+s[:,None]*d).astype(F))>0)]-.0010))
        p.chain(q,[.0115,.0098,.0080,.0066,.0060,.0062,.0070,.0080,.0092,.0100],k=.009,mat=SINEW)
    return p
PARTS=dict(body=(body,(-.56,-.48,-.01),(.56,.62,.52),.0046,2950),shell=(shell,(-.18,-.12,.22),(.18,.38,.72),.0040,1950),sac=(sac,(-.22,-.48,.20),(.22,.26,.66),.0045,1050))
AGG=dict(body=6,shell=6,sac=4); DENS=dict(body=1.,shell=1.15,sac=1.2); WBLEND=dict(body=.010,shell=.004,sac=.05); WSMOOTH=dict(body=3,shell=0,sac=3); WFROM={}
def curled(p):                                               # the next one, asleep in the light: a curled back, a head, legs drawn in (seen from either side); 0..1
    y,z=(p[:,1]+.190)/.125,(p[:,2]-.428)/.125; r=np.hypot(y,z); a=np.arctan2(z,y); u=np.clip((a+2.55)/4.6,0,1); sp=np.abs(r-(.56+.08*np.sin(a))); bk=ss(.25*np.maximum(np.sin(np.pi*np.clip(u,.08,1)),0)**.6+.02,.02,sp)*((a>-2.55)&(a<2.05)); hd=ss(.27,.18,np.hypot(y+.22,z-.52)); lg=np.zeros(len(p),F)
    for k in range(4): th=-1.35+.62*k; c,s=np.cos(th),np.sin(th); q=y*c+z*s; o=-y*s+z*c+.16*np.sin(q*5+k); lg=np.maximum(lg,ss(.075,.030,np.abs(o))*(q>.02)*(q<.50))
    return np.clip(np.maximum(np.maximum(bk,hd),lg*.85),0,1)*ss(.040,.085,np.abs(p[:,0]))
def height(pc,p,w):
    h,m=flesh.relief(pc,p,w,DS,.8,veins=.8,crease=.6); n=noise(p,26,2.7,3)-.5
    ck=np.abs(noise(p,6.5,1.8,4)-.5); m['crack']=1-ss(.004,.020,ck); m['suture']=(1-ss(.0015,.006,np.abs(p[:,0]+.006*np.sin(p[:,1]*170)+.004*np.sin(p[:,1]*410+1))))*ss(.52,.56,p[:,2])
    v=np.abs(noise(p,11,4.8,3)-.5); m['web']=(1-ss(.006,.030,v))
    h=w[:,0]*(.0016*n+.0006*m['fib']-.0009*m['crease'])+w[:,1]*.0010*m['fib']+w[:,2]*(.0020*n-.0013*m['crack']-.0010*m['suture']-.0003*m['pore'])+w[:,3]*(.0016*m['web']+.0012*n)+w[:,4]*.001*n
    return h,m
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; n=noise(p,9,1.1,4); n2=noise(p,48,6.1,3); n3=noise(p,18,2.9,3); fib=np.clip(m['fib']*.5+.5,0,1); cav=ss(.15,.78,av)[:,None]; N1=lambda x:x[:,None]; e=np.zeros((len(p),3),F)
    ch=mix(col(.078,.052,.072),col(.270,.200,.240),N1(ss(.26,.72,n)*.7+.3*n2)); ch=mix(ch,col(.060,.032,.052),N1(ss(.52,.68,n3)*.6)); ch=mix(ch,col(.040,.028,.028),N1(ss(.13,.01,z)*.75)); ch=mix(ch,ch*.5,N1(m['crease']*.5))
    jt=mix(col(.036,.020,.030),col(.120,.062,.082),N1(n2)); bo=mix(col(.330,.275,.205),col(.680,.620,.510),N1(ss(.28,.68,n))); bo=mix(bo,col(.140,.085,.055),N1(ss(.50,.68,n3)*.55)); bo=mix(bo,col(.060,.044,.038),N1(ss(.42,.25,z)*.5*(pc.name=='shell'))); bo=mix(bo,bo*.25,N1(np.clip(m['crack']+m['suture'],0,1)*.8)); dk=mix(col(.030,.022,.028),col(.085,.060,.064),N1(n2))
    a=(w[:,0:1]*ch+w[:,1:2]*jt+w[:,2:3]*bo*(.88+.24*N1(fib))+w[:,3:4]*mix(col(.060,.200,.175),col(.140,.380,.330),N1(n2))+w[:,4:5]*dk)*(.30+.70*cav); r=w[:,0]*.60+w[:,1]*.55+w[:,2]*(.62+.12*n2)+w[:,3]*.34+w[:,4]*.85; T_=col(.09,.86,.66)
    if pc.name=='sac': c=curled(p); web=m['web']; k=w[:,3]*(.27+.34*ss(.30,.72,noise(p,7,3.2,3)))*(1-.55*web)*(1-.95*c); e=T_*N1(k)+col(.55,1.,.90)*N1(w[:,3]*ss(.60,.80,noise(p,5,9.2,2))*(1-c)*(1-web)*.12); a=a*(1-.6*N1(c*w[:,3]))
    elif pc.name=='shell':
        s0=V(0,-.02,.47).astype(F); d=np.linalg.norm(p-s0,axis=1); inn=np.clip(((s0-p)*gn).sum(1)/(d+1e-3)*1.3+.05,0,1); q=p-SO.astype(F); ey=np.min([np.linalg.norm((p-V(x*.0305*SC,SO[1]+.066*SC,SO[2]+(.040+.011)*SC).astype(F))/V(1.,1.5,1.).astype(F),axis=1) for x in(1,-1)],0); so=ss(.042,.022,ey)*(1-.75*np.clip(gn[:,1],0,1)); e=T_*N1(inn*ss(.26,.10,d)*.50+so*.80)*(.25+.9*bo)+T_*N1(m['crack']*w[:,2]*ss(.20,.02,p[:,1])*ss(.45,.60,n3)*.32)
        ru=V(0,SO[1]+.090*SC,SO[2]+.012*SC).astype(F); e=e+T_*N1(ss(.026,.012,np.linalg.norm(p-ru,axis=1))*.35)
    else: g=np.exp(-(np.linalg.norm((p-V(0,-.14,.44).astype(F))/V(1.,1.35,1.).astype(F),axis=1)/.21)**4)*np.clip(gn[:,2]*.7+.3,0,1); e=T_*N1(w[:,3]*.95)+T_*N1(g)*a*.55
    return a,r,e
