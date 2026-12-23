"""The Crawler: a corpse broken over backwards. It runs on its hands and feet with the belly to the sky, ribs burst open round a last ember, the head hanging upside down with the tongue across its eyes."""
from beast import *
import flesh
NAME='crawler'; EXTERNAL=True; CLAY=[(.46,.27,.23),(.28,.05,.05),(.66,.58,.45),(1.,.55,.12),(.10,.07,.07)]
def limb(p,t,arm,rng):
    H,K,Q=leg_j(t); sx=side(t); fy=1 if t[0]=='f' else -1; up=V(0,0,1); out=V(sx,0,0); f=1. if arm else 1.22; kk=K+V(0,0,-.012)
    p.cur=f'leg_{t}_hip'; d=(kk-H)/np.linalg.norm(kk-H); p.ell(H+out*.006,(.046*f,.050*f,.046*f),k=.026,mat=SKIN); p.chain(crv([H,H+d*.10+up*.004,H+d*.19-up*.002,kk],9),f*np.array([.032,.033,.032,.029,.025,.0215,.0195,.0210,.0230]),k=.014,mat=SKIN)
    for a,b_,r in((V(0,.020,.020),V(0,.012,.010),.0125),(V(0,-.022,.016),V(0,-.012,.010),.0120),(V(0,.004,-.028),V(0,.0,-.016),.0135)): mus(p,[H+a*f+d*.02,H+(a*1.25+b_*.2)*f+d*.12,kk+b_*f-d*.012],r*f,k=.008,mat=SKIN)
    p.ell(kk+out*.004,(.0235*f,.0245*f,.0225*f),k=.012,mat=SKIN); p.ell(kk+up*.016+out*.012,(.0165*f,.0170*f,.0150*f),k=.010,mat=SKIN)
    p.chain(crv([kk+up*.012+out*.010,kk+up*.044+out*.030+V(0,fy*.004,0),kk+up*(.082 if arm else .056)+out*.040+V(0,-fy*.012,0)],6),f*np.array([.0125,.0115,.0098,.0076,.0048,.0012]),k=.006,mat=BONE)     # the elbow (knee) broken out through the skin
    p.cur=f'leg_{t}_knee'; w=Q+up*.058-out*.004; d2=(w-kk)/np.linalg.norm(w-kk); g=V(0,1,0)
    p.chain(crv([kk,kk+d2*.09+out*.007,kk+d2*.20+out*.006,w],9),f*np.array([.0215,.0222,.0212,.0180,.0148,.0124,.0112,.0112,.0135]),k=.012,mat=SKIN)
    p.chain(crv([kk+out*.014-up*.01,kk+d2*.12+out*.0215,kk+d2*.25+out*.0130,w+out*.004],8),f*np.array([.0060,.0062,.0060,.0058,.0056,.0055,.0055,.0050]),k=.006,mat=BONE if arm else SKIN)     # the bone lies bare along the outside of the arm
    for s in(1,-1): mus(p,[kk+g*s*.016+out*.010,kk+d2*.11+g*s*.026+out*.016,w+g*s*.010-d2*.03],.0118*f,k=.007,mat=SKIN if s==1 else SINEW)
    [p.chain(crv([kk+d2*.12-out*.016+g*y,kk+d2*.24-out*.014+g*y*.8,w-out*.008+g*y*.7],6),[.0030,.0040,.0040,.0038,.0036,.0030],k=.004,mat=SINEW if i==1 else SKIN) for i,y in enumerate((-.010,.001,.011))]
    p.cur=f'leg_{t}_foot'; c=Q+V(sx*.004,0,.021)
    if arm:                                                    # a hand, splayed flat, the thumb inward
        p.ell(w-up*.006,(.0190,.0205,.0190),k=.012,mat=SKIN); p.ell(c+V(sx*.012,.010,.005),(.031,.034,.0145),k=.014,mat=SKIN); a=np.radians([14,44,76,112]); digits(p,t,c+V(sx*.010,.010,0),[(sx*np.sin(q),np.cos(q)) for q in a],[.122,.132,.124,.104],r=.0098,arch=.036,claw=.034); digits(p,t,c+V(-sx*.004,-.002,-.002),[(-sx*.80,.62)],[.082],r=.0110,arch=.022,claw=.026)
    else:                                                      # a foot turned back to front, toes dug in behind
        p.ell(w-up*.004,(.0220,.0240,.0220),k=.014,mat=SKIN); p.ell(c+V(sx*.004,.034,-.002),(.0200,.0260,.0190),k=.014,mat=SKIN); p.chain(crv([c+V(0,.026,.006),c+V(sx*.006,-.020,.020),c+V(sx*.012,-.062,.004)],7),[.020,.0215,.0220,.0215,.0215,.0205,.0170],k=.014,mat=SKIN)
        for i in range(5): u=(i-2)*.0125; digits(p,t,c+V(sx*.012+u,-.058,-.004),[(u*5+sx*.10,-1)],[.052-.005*abs(i-1)],r=.0088-.0008*i,arch=.012,claw=.022)
def body():
    rng=np.random.default_rng(5); p=BP(); xs=(1,-1)
    # the barrel of the ribs, arched to the sky, torn open along the breastbone
    p.cur='front'; p.ell((0,.185,.365),(.122,.150,.100),k=.03,mat=SKIN); p.ell((0,.285,.372),(.105,.070,.075),k=.03,mat=SKIN); p.cur='body'; p.ell((0,.055,.350),(.112,.120,.088),k=.03,mat=SKIN)
    p.cur='body'; p.ell((0,-.110,.330),(.084,.150,.062),k=.035,mat=SKIN); p.cur='front'; p.ell((0,.170,.480),(.052,.150,.075),k=.018,mat=SINEW,op=1); p.cur='body'; p.ell((0,-.070,.420),(.066,.135,.062),k=.020,mat=SINEW,op=1)
    for i,y in enumerate(np.linspace(.310,-.035,8)):
        p.cur='front' if y>.12 else 'body'; w=np.interp(i,[0,2.5,7],[.098,.136,.108]); lean=.012*i
        for x in xs:
            burst=i in(1,2,3,4,5) and not(x==1 and i==3); top=V(x*(.060+.012*rng.random()),y+.030+lean*.3,.505+.020*np.sin(i*1.3)+(.020 if burst else 0)) if burst else V(x*.018,y+.030,.452); q=crv([V(x*.014,y-.010,.262),V(x*w*.72,y-.004,.285),V(x*w,y+.006,.360),V(x*w*.86,y+.020,.440),top],15); t_=np.linspace(0,1,15)
            p.chain(q[:11],np.interp(t_[:11],[0,.3,.7],[.0090,.0102,.0100]),k=.010,mat=SKIN); p.chain(q[9:],np.interp(t_[9:],[.6,.85,1],[.0098,.0085,.0022 if burst else .0080]),k=.005,mat=BONE)
    for x in xs:                                               # breast and belly muscle hanging in rags off the ribs
        p.cur='front'; mus(p,[(x*.150,.235,.345),(x*.120,.225,.425),(x*.068,.190,.462)],.019,k=.014); mus(p,[(x*.150,.255,.335),(x*.112,.295,.405),(x*.045,.300,.440)],.017,k=.014); p.cur='body'
        for k_ in range(3): y=.02-.05*k_; mus(p,[(x*.118,y+.05,.350),(x*.100,y-.02,.385),(x*.074,y-.10,.388)],.0115,k=.010,mat=SKIN if k_!=1 else SINEW)
    p.cur='front'; p.ell((0,.150,.400),(.034,.060,.024),k=.010,mat=EMBER); p.cur='body'; p.ell((.010,.035,.392),(.026,.050,.020),k=.012,mat=EMBER)
    for k_ in range(12): a=rng.uniform(0,6.28); y=rng.uniform(-.02,.24); p.cur='front' if y>.12 else 'body'; p.chain(crv([(rng.uniform(-.02,.02),y,.412),(np.cos(a)*.040,y+.03*np.sin(a),.425+.02*rng.random()),((1 if np.cos(a)>0 else -1)*.082,y+.05*np.sin(a),.445)],6),[.0060,.0040,.0032,.0032,.0040,.0060],k=.006,mat=SINEW)
    p.cur='body'
    for k_ in range(5): y0=-.015-.035*k_; p.chain(crv([(-.050,y0,.372),(-.018,y0-.022,.392+.006*(k_%2)),(.020,y0+.006,.386),(.052,y0-.020,.370)],9),.0145+.002*rng.random(),k=.006,mat=SINEW)       # the gut, dried in its bowl
    # the pelvis thrust up, and what was the spine dragging behind
    p.cur='tail'; p.ell((0,-.265,.345),(.098,.070,.060),k=.03,mat=SKIN)
    for x in xs: p.chain(crv([(x*.030,-.330,.350),(x*.090,-.310,.405),(x*.118,-.245,.425),(x*.098,-.185,.412)],10),[.0105,.0130,.0145,.0150,.0150,.0145,.0140,.0130,.0115,.0095],k=.012,mat=SKIN if x==1 else BONE); p.ell((x*.052,-.285,.392),(.036,.038,.018),k=.018,mat=SINEW,op=1)
    S_=[(0,-.320,.350),(.010,-.410,.345),(.030,-.500,.295),(.012,-.575,.225),(-.022,-.615,.150)]; spine(p,S_,14,(.0205,.0165,.0090),spike=.020); p.chain(crv(S_,16),np.linspace(.0110,.0050,16),k=.006,mat=SINEW)
    [p.chain(crv([(x0,-.315,.355),(x0*.8+.02,-.420,.318),(x0+.02*j,-.520+.03*j,.245-.01*j),(x0*1.2+.02*j,-.560+.04*j,.150+.02*j)],9),[.0085,.0072,.0062,.0056,.0060,.0066,.0058,.0040,.0014],k=.006,mat=SINEW) for j,x0 in enumerate((-.045,-.018,.030,.055))]
    p.cur='body'; spine(p,[(0,.300,.262),(0,.150,.246),(0,.000,.252),(0,-.150,.270),(0,-.290,.300)],17,(.0165,.0185,.0165),spike=.016,up=(0,0,-1),mat=SKIN,k=.010)
    # the neck, stretched back over itself
    p.cur='front'; N=crv([(0,.300,.375),(0,.365,.395),(0,.425,.425),(0,.480,.440)],9)
    for i in range(8): p.cur='front' if i<4 else 'head'; p.cone(N[i],N[i+1],*np.interp([i/8,(i+1)/8],[0,.4,1],[.056,.040,.042]),k=.022,mat=SKIN)
    for x in xs: p.cur='front'; mus(p,[(x*.062,.300,.415),(x*.036,.385,.440),(x*.040,.480,.478)],.0125,k=.008); p.chain(crv([(x*.014,.310,.440),(x*.013,.390,.452),(x*.012,.470,.482)],7),[.007,.0062,.006,.006,.0062,.0066,.007],k=.006,mat=SINEW)
    for t in LEGS: limb(p,t,t[0]=='f',rng)
    return p
O=V(0,.512,.462)                                               # the base of the skull; the crown hangs below it
def head():
    rng=np.random.default_rng(9); q=BP(); q.cur='head'; skullprims(q,O,1.02,pitch=np.pi,teeth=True)
    for r in q.p:
        if r[3]==BONE and not(r[0]==0 and max(r[10],r[11])<.0062): r[3]=SKIN; r[2]*=1.25
    xs=(1,-1); e=lambda c,r,kk=.012,mat=SKIN,op=0:q.ell(O+V(*c),r,k=kk,mat=mat,op=op)
    for x in xs:
        q.chain(crv([O+V(x*.066,.004,.000),O+V(x*.060,.020,.052),O+V(x*.040,.058,.092),O+V(x*.010,.082,.104)],9),[.0125,.0135,.0140,.0140,.0138,.0138,.0142,.0150,.0155],k=.014,mat=SKIN); mus(q,[O+V(x*.070,.010,-.040),O+V(x*.074,.022,.004),O+V(x*.058,.036,.058)],.0145,k=.010); [q.chain(crv([O+V(x*(.050-.008*k_),.052+.008*k_,.010),O+V(x*(.056-.006*k_),.056+.010*k_,.036),O+V(x*(.046-.006*k_),.060+.008*k_,.066)],6),[.0044,.0030,.0024,.0022,.0028,.0042],k=.004,mat=SINEW) for k_ in range(3)]
        q.chain(crv([O+V(x*.030,.092,-.030),O+V(x*.022,.098,-.062),O+V(x*.032,.086,-.095)],6),[.0034,.0042,.0040,.0036,.0030,.0020],k=.005,mat=SINEW)       # what ran down from its eyes ran up its brow
    for i in range(9): th=(i-4)/4*1.10; b=O+V(.0370*np.sin(th),.050+.0330*np.cos(th),.092-.006*abs(np.sin(th))); q.cone(b,b+V(0,.004,-.0185),.0050,.0030,k=.0010,mat=BONE)
    e((0,.030,.040),(.032,.030,.036),.012,DARK,1); T=crv([O+V(0,.020,.056),O+V(.002,.070,.062),O+V(.008,.112,.046),O+V(.018,.128,.004),O+V(.020,.124,-.046),O+V(.030,.118,-.086)],16); q.chain(T,np.interp(np.linspace(0,1,16),[0,.35,.8,1],[.0150,.0150,.0105,.0030]),k=.006,mat=SINEW)     # the tongue, across the face
    for i in range(26):                                        # hair hanging to the ground from the crown
        a=rng.uniform(0,6.28); r_=.066*np.sqrt(rng.random()); b=O+V(np.cos(a)*r_,-.012+np.sin(a)*r_*1.15,-.158+.9*r_**2*3); l=rng.uniform(.05,.12); q.chain(crv([b+V(0,0,.014),b+V(.006*np.cos(a),.010*np.sin(a),-l*.5),b+V(.016*np.cos(a)+rng.uniform(-.01,.01),.020*np.sin(a)-.012,-l)],6),np.array([.0052,.0046,.0038,.0030,.0020,.0008]),k=.004,mat=DARK)
    return q
PARTS=dict(body=(body,(-.68,-.74,-.02),(.68,.56,.62),.0040,15000),head=(head,(-.15,.36,.14),(.15,.72,.64),.0021,6500))
DENS=dict(body=1.,head=1.7); WBLEND=dict(body=.016,head=.010); WSMOOTH=dict(body=9,head=4); WFROM={}
def height(pc,p,w): return flesh.relief(pc,p,w,DS,2.0 if pc.name=='head' else 1.2,veins=1.3,crease=1.)
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; n=noise(p,9,1.1,4); dirt=np.maximum(ss(.16,.0,z+.10*(n-.5))*.95,ss(.28,.42,np.abs(p[:,0])+.10*(n-.5))*ss(.45,.10,z)*.7); a,r=flesh.dead(p,m,w,av,pale=(.400,.235,.200),deep=(.170,.070,.064),bruise=(.110,.030,.040),mould=(.150,.110,.080),dirt=dirt,blot=.80,raw=((.050,.009,.010),(.230,.034,.030)),dark=((.012,.010,.011),(.040,.032,.030)),wet=.25)
    ef=noise(p,60,2.,3); k=w[:,3]*(.25+.95*ss(.42,.82,ef*1.3)); g=np.zeros(len(p),F)
    if pc.name=='body': d=np.linalg.norm((p-V(.004,.095,.392).astype(F))/V(1.,1.7,1.).astype(F),axis=1); g=.34*np.exp(-(np.maximum(d-.028,0)/.045)**2)*(1-w[:,3])*np.clip(((V(.004,.095,.392).astype(F)-p)*gn).sum(1)/(d+1e-3)*.7+.35,0,1); k=k+.30*m['vein']*w[:,0]*ss(.24,.40,z)*ss(.20,.02,np.abs(p[:,0])-.03)
    else: d=np.min([np.linalg.norm(p-(O+V(x*.0300,.052,-.040)*1.02).astype(F),axis=1) for x in(1,-1)],0); k=.95*w[:,3]*ss(.0125,.0080,d)+.02*w[:,3]
    e=col(1.,.40,.09)*k[:,None]+col(1.,.26,.06)*(a*1.7+.02)*g[:,None]*2.; return a,r,e
