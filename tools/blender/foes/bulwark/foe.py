"""The Bulwark: the doorkeeper who held a chapel door shut the night the sky opened, and never let go.
All the weight of it is MASS: a wall of dead meat leaning on what it holds, swollen round the hinge-iron, the oak of the door grown into the shoulder that braced it, no neck left.
Its head is shut in the door's own wicket; its club is the draw-bar; the leaf on its arm still carries the ash hands of everybody it shut out, and something still burns behind the keyhole."""
from anatomy import *
from scipy.spatial.transform import Rotation as Rot
import flesh
NAME='bulwark'; FOOT=.20; MATERIALS=('Flesh','Hide'); NODES={'Kin_shield_hand_l':'door'}; ALONE=('door',)
CLAY=[(.42,.36,.34),(.24,.10,.08),(.60,.52,.40),(1.,.45,.10),(.16,.13,.12)]; CLAYCLOTH=(.20,.13,.09)
HEAD0=J['Head'].copy(); N=J['Neck']; O=HEAD0+V(0,-.062,-.066); H=J['Hips']                                                     # the head has sunk forward between the shoulders
IRON,OAK,DARK_,EMB,ROPE=0,1,2,3,4                                                                                                # slots of the gear pieces: iron, oak, bone or black, light, rope
unit=lambda v:V(*v)/np.linalg.norm(v)
def ypr(x,y,z): return Rot.from_matrix(np.stack([unit(x),unit(y),unit(z)],1)).as_euler('ZXY')
def obox(p,c,x,z,h,r=.004,**k):                             # a box on its own axes: x along, z up, y = z cross x (half sizes h in that order)
    x=unit(x); z=V(*z)-x*np.dot(z,x); z/=np.linalg.norm(z); y=np.cross(z,x); a,b,c_=ypr(x,y,z); p.box(c,h,r=r,yaw=a,pitch=b,roll=c_,**k)
def link(p,c,ax,up,R,r,st=1.45,**k):                         # a chain link: a stadium of iron
    ax,up=unit(ax),unit(up); sd=np.cross(ax,up); a=np.linspace(0,2*np.pi,13); p.chain([c+sd*np.cos(t)*R+up*(np.sin(t)*R*st) for t in a],np.full(13,r),k=k.pop('k',.0015),**k)
def nail(p,c,n,r=.0095,mat=IRON): n=unit(n); p.cyl(c-n*.004,c+n*r*.45,r,r*.72,r=.0015,k=.002,mat=mat); p.ell(c+n*r*.45,(r*.62,)*3,k=.004,mat=mat)
def rope(p,pts,R,mat=ROPE,pitch=6.2,k=.0025):
    pts=A(pts,float); L=np.linalg.norm(np.diff(pts,axis=0),axis=1).sum(); q=crv(pts,max(60,int(L/.004))); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]; m=max(8,int(s[-1]/(R*1.05))); u=np.linspace(0,s[-1],m); C=np.stack([np.interp(u,s,q[:,i]) for i in range(3)],1); T=np.gradient(C,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)
    a=np.cross(T[0],(0,0,1.) if abs(T[0][2])<.8 else (1.,0,0)); a/=np.linalg.norm(a); FR=[]
    for t in T: a=a-t*np.dot(a,t); a/=np.linalg.norm(a); FR.append((a.copy(),np.cross(t,a)))
    for j in range(3): ph=2*np.pi*(u/(pitch*R)+j/3); p.chain(C+np.stack([f[0]*np.cos(h)+f[1]*np.sin(h) for f,h in zip(FR,ph)])*R*.50,np.full(m,R*.56),k=k,mat=mat)
# ------------------------------------------------ the flesh
def mass():                                                 # muscle under fat under a century of standing still
    rng=np.random.default_rng(31); p=LP(); J['Head'][:]=O+V(0,.030,.0); torso(p,.10,1.55,belly=.9,ribs=6,rng=rng); neck(p,.0,2.0); J['Head'][:]=HEAD0
    for sd in ('Left','Right'): arm(p,sd,.10,1.75 if sd=='Right' else 1.55,claws=.010,curl=.3,rng=rng); leg(p,sd,.10,1.60,nails=.008,rng=rng)
    y0=J['UpperChest'][1]-.012
    p.cur='UpperChest'; p.ell(V(.055,.105,1.500),(.225,.130,.150),k=.07,mat=SKIN); p.ell(V(.02,.120,1.360),(.215,.105,.170),k=.06,mat=SKIN)                          # the yoke of the back, higher on the side that pushed
    p.cur='Neck'; p.ell(V(.012,.050,1.600),(.150,.095,.085),k=.05,mat=SKIN); [p.chain(crv([V(x*.020,.120,1.660),V(x*.105,.070,1.635),V(x*.120,-.040,1.585),V(x*.055,-.125,1.545)],9),np.array([.020,.030,.036,.038,.038,.036,.034,.028,.020]),k=.022,mat=SKIN) for x in (1,-1)]
    p.cur='LeftShoulder'; p.ell(J['LeftUpperArm']+V(-.040,.030,.030),(.115,.120,.105),k=.05,mat=SKIN); p.cur='RightShoulder'; p.ell(J['RightUpperArm']+V(.030,.020,.010),(.095,.100,.085),k=.05,mat=SKIN)
    p.cur='UpperChest'                                       # breast slabs, slid down
    for x in (1,-1): p.ell(V(x*.112,-.132,1.372-.012*(x>0)),(.108,.064,.082),k=.035,mat=SKIN); p.ell(V(x*.118,-.176,1.345-.012*(x>0)),(.012,.010,.012),k=.012,mat=SKIN)
    p.cur='Spine'; p.ell(V(-.012,-.095,1.130),(.232,.180,.150),k=.05,mat=SKIN); p.ell(V(-.020,-.128,1.060),(.200,.140,.100),k=.05,mat=SKIN)                          # the gut, hung over the chain
    for x in (1,-1): p.ell(V(x*.185,.030,1.130),(.070,.120,.075),k=.04,mat=SKIN); p.cur='Hips'; p.ell(V(x*.150,.040,1.020),(.090,.125,.080),k=.04,mat=SKIN); p.ell(V(x*.085,.115,.965),(.095,.085,.105),k=.04,mat=SKIN); p.cur='Spine'
    G=lambda n,s:J[s+n]
    for s,x in (('Left',1),('Right',-1)):
        a,b,c=G('UpperArm',s),G('LowerArm',s),G('Hand',s); d,d2=unit(b-a),unit(c-b); big=1.0 if x>0 else 1.12; p.cur=s+'UpperArm'; p.chain(crv([a+V(x*.010,.0,-.004),a+d*.11+V(0,-.006,0),b-d*.03],7),np.array([.085,.086,.083,.078,.071,.063,.056])*big,k=.03,mat=SKIN); p.ell(a+d*.15+V(0,.030,-.022),(.050,.048,.060),k=.04,mat=SKIN)
        p.cur=s+'LowerArm'; p.chain(crv([b+d2*.0,b+d2*.09,b+d2*.18,c-d2*.012],8),np.array([.056,.064,.069,.067,.060,.051,.043,.038])*big,k=.024,mat=SKIN); p.cur=s+'Hand'; p.ell(lerp(c,G('MiddleProximal',s),.55),(.046,.050,.046),k=.022,mat=SKIN)
        a,b,c=G('UpperLeg',s),G('LowerLeg',s),G('Foot',s); d,d2=unit(b-a),unit(c-b); p.cur=s+'UpperLeg'; p.chain(crv([a+V(x*.004,.006,-.02),a+d*.16,a+d*.32,b-d*.02],8),np.array([.128,.126,.120,.112,.101,.091,.082,.076]),k=.035,mat=SKIN); p.ell(b-d*.075+V(-x*.028,-.028,0),(.040,.034,.055),k=.03,mat=SKIN)
        p.cur=s+'LowerLeg'; p.chain(crv([b,b+d2*.12+V(0,.018,0),b+d2*.25+V(0,.012,0),c-d2*.02],8),np.array([.072,.080,.086,.084,.075,.066,.060,.057]),k=.026,mat=SKIN); p.ell(b+V(0,-.052,.006),(.034,.022,.040),k=.022,mat=SKIN); p.cur=s+'Foot'; p.ell(c+V(0,-.040,-.030),(.052,.080,.044),k=.03,mat=SKIN); p.ell(c+V(0,.024,-.036),(.046,.046,.040),k=.026,mat=SKIN)
    return p
_BF=[]
def BF():
    if not _BF: _BF.append(Field(mass(),(-.95,-.45,-.05),(.95,.45,1.95)))
    return _BF[0]
def drape(pts,off,n=28,ease=True):                                    # a line laid on the flesh, with its normals
    q=crv(pts,n).astype(F)
    for _ in range(14): q=(q-BF().grad(q,.004)*np.clip(BF().pts(q)-off,-.02,.02)[:,None]*.9).astype(F); q[1:-1]=.25*q[:-2]+.5*q[1:-1]+.25*q[2:] if ease else q[1:-1]
    q=(q-BF().grad(q,.004)*np.clip(BF().pts(q)-off,-.02,.02)[:,None]).astype(F); g=BF().grad(q,.014).astype(float); g[1:-1]=.25*g[:-2]+.5*g[1:-1]+.25*g[2:]; return q.astype(float),g/np.linalg.norm(g,axis=1,keepdims=True)
# hinge-iron: (path on the body, half width at root and tip, bones along it)
STRAPS=[([(.150,.215,1.330),(.165,.190,1.480),(.165,.060,1.660),(.150,-.120,1.520),(.112,-.195,1.400)],.036,.020,[(1.,'UpperChest')]),
        ([(-.200,.190,1.250),(-.260,.040,1.240),(-.240,-.120,1.252),(-.150,-.215,1.268)],.030,.017,[(1.,'UpperChest')]),
        ([(.060,.180,.990),(.200,.140,1.010),(.270,.010,1.040),(.225,-.150,1.070)],.028,.016,[(.45,'Hips'),(1.,'Spine')])]
_ST=[]
def straps():
    if not _ST: _ST.extend((drape(q,-.001),w0,w1,b) for q,w0,w1,b in STRAPS)
    return _ST
def body():
    rng=np.random.default_rng(44); p=mass()
    def crease(pts,r,k=.022,bone='Spine',d=.004): q,_=drape(pts,d,14); p.cur=bone; p.chain(q,np.interp(np.linspace(0,1,14),[0,.25,.75,1],[.2,1,1,.2])*r,k=k,mat=SKIN,op=1)
    crease([(-.225,-.060,1.225),(-.120,-.200,1.250),(0,-.225,1.262),(.120,-.200,1.245),(.225,-.060,1.220)],.016); crease([(-.210,-.110,1.020),(-.080,-.220,.985),(.060,-.225,.985),(.200,-.110,1.020)],.018); crease([(-.235,-.030,1.130),(-.150,-.200,1.165),(-.040,-.262,1.170)],.009,.016); crease([(.030,-.262,1.105),(.140,-.215,1.110),(.235,-.050,1.120)],.009,.016)
    for x in (1,-1): crease([(x*.215,-.090,1.330),(x*.120,-.170,1.288),(x*.020,-.165,1.310)],.013,.018,'UpperChest'); crease([(x*.180,.180,1.250),(x*.090,.205,1.215),(x*.010,.190,1.235)],.012,.018,'UpperChest'); crease([(x*.190,.170,1.130),(x*.090,.200,1.110),(x*.010,.180,1.125)],.011,.018)
    q,_=drape([(-.012,-.275,1.085),(-.010,-.280,1.075)],.0,4); p.cur='Spine'; p.ell(q[1],(.013,.020,.009),k=.014,mat=SKIN,op=1)
    for (q,g),w0,w1,b in straps():                          # skin healed up over the edges of the iron
        n=len(q); t=np.gradient(q,axis=0); t/=np.linalg.norm(t,axis=1,keepdims=True); s=np.cross(g,t); w=np.linspace(w0,w1,n)
        for e in (1,-1):
            for i in range(n-1): f=i/(n-1); p.cur=next(bb for u,bb in b if f<=u); r=.0105+.0045*np.sin(i*1.7+e)+.002*rng.normal(); p.cone(q[i]+s[i]*e*(w[i]+.004)+g[i]*.002,q[i+1]+s[i+1]*e*(w[i+1]+.004)+g[i+1]*.002,max(r,.006),max(r,.006),k=.012,mat=SKIN)
    a=np.linspace(0,2*np.pi,21); r_=.022+.007*np.sin(2*a+.8)+.004*np.sin(5*a); p.cur='LeftShoulder'; p.chain([V(.262+(.078+.010*np.sin(3*t))*np.cos(t),.050+.135*np.sin(t),1.606-.030*np.cos(t)+.010*np.sin(2*t+1.)) for t in a],r_,k=.050,mat=SKIN)      # and drawn up round the oak in the shoulder, one lip of scar
    p.chain([V(.262+.052*np.cos(t),.050+.104*np.sin(t),1.628-.024*np.cos(t)) for t in a],np.full(21,.012),k=.020,mat=SINEW)
    a=np.radians(np.linspace(-22,202,15)); p.cur='Neck'; p.chain([hb(.122*np.sign(np.cos(t))*abs(np.cos(t))**.6,.012+.130*np.sign(np.sin(t))*abs(np.sin(t))**.6,-.088-.014*np.cos(t-1.)) for t in a],.030+.007*np.sin(2.3*a+1.),k=.040,mat=SKIN)          # the neck has grown up over the rim of the box
    for x in (1,-1):                                       # folds where he bends: the elbow, the pit of the arm, the knee
        sd='Left' if x>0 else 'Right'; b_=J[sd+'LowerArm']; d_=unit(b_-J[sd+'UpperArm']); f_=V(0,-1.,0); o_=np.cross(d_,f_); p.cur=sd+'UpperArm'
        for t_,rr in ((-.030,.066),(.012,.062)): p.chain([b_+d_*t_+(f_*np.cos(h)+o_*np.sin(h))*rr*(1.12 if x<0 else 1.) for h in np.linspace(-1.5,1.5,9)],np.array([.001,.004,.006,.007,.0075,.007,.006,.004,.001]),k=.014,mat=SKIN,op=1)
        k_=J[sd+'LowerLeg']; p.cur=sd+'LowerLeg'; p.chain([k_+V(.085*np.sin(h),-.080*np.cos(h),.040+.012*np.cos(2*h)) for h in np.linspace(-1.3,1.3,9)],np.array([.001,.004,.006,.007,.0075,.007,.006,.004,.001]),k=.014,mat=SKIN,op=1)
        for n in ('Index','Middle','Ring','Little'):       # a doorkeeper's hands
            q=[J[sd+n+z] for z in ('Proximal','Intermediate','Distal')]; e_=q[2]+unit(q[2]-q[1])*.018; g=.80 if n=='Little' else 1.
            for z,a_,c_,r0,r1 in (('Proximal',q[0],q[1],.0155,.0142),('Intermediate',q[1],q[2],.0142,.0128),('Distal',q[2],e_,.0128,.0100)): p.cur=sd+n+z; p.cone(a_,c_,r0*g,r1*g,k=.007,mat=SKIN)
        t0,t1,t2=(J[sd+'Thumb'+z] for z in ('Metacarpal','Proximal','Distal')); p.cur=sd+'ThumbMetacarpal'; p.cone(t0,t1,.0230,.0180,k=.012,mat=SKIN); p.cur=sd+'ThumbProximal'; p.cone(t1,t2,.0170,.0150,k=.007,mat=SKIN); p.cur=sd+'ThumbDistal'; p.cone(t2,t2+unit(t2-t1)*.018,.0150,.0115,k=.007,mat=SKIN)
    for i in range(14):                                     # old rakes: nails got through over the top of the door
        x0=rng.choice([-.19,-.15,.18]); 
        if i%4==0: b0=V(x0+rng.uniform(-.03,.03),-.17,rng.uniform(1.36,1.46)); dr=V(rng.uniform(-.03,.03),0,-.10-.05*rng.random())
        o=V(.013*(i%4),0,.004*(i%4)); crease([b0+o,b0+o+dr*.5,b0+o+dr],.0042,.006,'UpperChest',.0)
    return p
# ------------------------------------------------ the wicket: a strongbox with a barred window, shut on the head
HP=.20; HM=Rot.from_euler('xyz',(HP,.060,-.080)).as_matrix()               # nodding forward, and never set straight
hb=lambda x,y,z:O+HM@V(x,y,z)
def helm():
    rng=np.random.default_rng(5); p=LP(); p.cur='Head'; X,Y,Z=HM@V(1.,0,0),HM@V(0,1.,0),HM@V(0,0,1.); B_=lambda c,h,mat=IRON,r=.004,yaw=0.,op=0,k=.002:obox(p,hb(*c),X*np.cos(yaw)+Y*np.sin(yaw),Z,h,r=r,mat=mat,op=op,k=k)
    # flesh behind the bars, forced into the window
    e=lambda c,r,k=.012,op=0,mat=DARK_:p.ell(hb(*c),r,k=k,op=op,mat=mat)
    for x in (1,-1): p.ell(hb(x*.034,-.098,.052),(.0150,.0150,.0150),k=.002,mat=EMB)
    # plates: front, two cheeks, back, lapped and riveted at the corners; none of them true
    B_((0,.018,.050),(.100,.114,.140),mat=DARK_,r=.030)
    B_((.108,.010,.052),(.0065,.118,.150),yaw=.06); B_((-.110,.012,.046),(.0065,.116,.145),yaw=-.05); B_((0,.128,.050),(.112,.0065,.148))
    B_((0,.012,.196),(.112,.120,.0085),r=.007); B_((0,.012,.207),(.070,.078,.008),r=.007)
    for c,h in (((0,-.118,.156),(.116,.0075,.040)),((0,-.121,-.040),(.116,.0075,.054)),((.092,-.119,.062),(.026,.0075,.060)),((-.092,-.119,.062),(.026,.0075,.060))): B_(c,h)
    # the wicket's frame, hinge, bolt and bars
    for c,h in (((0,-.131,.121),(.084,.0095,.0105)),((0,-.131,.003),(.084,.0095,.0105)),((.077,-.131,.062),(.0105,.0095,.062)),((-.077,-.131,.062),(.0105,.0095,.062))): B_(c,h,r=.003)
    for x,bend in ((-.042,.004),(-.014,-.003),(.014,.010),(.042,-.004)): p.chain(crv([hb(x,-.133,.004),hb(x+bend,-.139-.004*(bend>.005),.060),hb(x+.2*bend,-.133,.120)],9),np.full(9,.0062),k=.002,mat=IRON); nail(p,hb(x,-.140,.121),-Y,.0062); nail(p,hb(x,-.140,.003),-Y,.0062)
    p.chain([hb(-.075,-.136,.066),hb(.075,-.138,.062)],[.0056,.0056],k=.002,mat=IRON)
    for z in (.030,.098): B_((-.100,-.130,z),(.026,.0060,.0095)); p.cyl(hb(-.0905,-.138,z-.014),hb(-.0905,-.138,z+.014),.0085,.0085,k=.002,mat=IRON)
    p.cyl(hb(.066,-.142,.062),hb(.124,-.140,.063),.0072,.0072,k=.002,mat=IRON); p.ell(hb(.092,-.150,.063),(.009,.009,.009),k=.004,mat=IRON); B_((.104,-.133,.062),(.012,.0100,.017))
    # bands round it, dented; rivets
    for z,t in ((.172,.0055),(-.072,.0065)):
        for c,h,yw in (((0,-.126,z),(.120,.0060,.0165),0.),((0,.133,z),(.118,.0060,.0165),0.),((.114,.006,z),(.0060,.132,.0165),0.),((-.116,.006,z),(.0060,.130,.0165),0.)): B_(c,h,r=.003)
        for x in (-.095,-.050,0,.050,.095): nail(p,hb(x,-.131,z),-Y,.0068)
        for y in (-.09,-.03,.04,.10): nail(p,hb(.119,y,z),X,.0068); nail(p,hb(-.121,y,z),-X,.0068)
    for z in (-.010,.055,.120):
        for x in (1,-1): nail(p,hb(x*.108,-.126,z),-Y,.0060)
    e((.112,-.080,.180),(.028,.030,.022),.010,1,IRON); e((-.128,-.030,.100),(.016,.040,.050),.012,1,IRON); e((.050,-.142,.200),(.030,.018,.020),.010,1,IRON)                 # blows it has taken
    p.chain(crv([hb(-.055,-.140,-.030),hb(-.020,-.134,-.052),hb(.006,-.136,-.090)],6),np.array([.001,.0030,.0036,.0034,.0030,.001]),k=.002,mat=IRON,op=1)
    p.tor(hb(0,.030,.230),X*.8+Y*.6,.0200,.0052,k=.002,mat=IRON); p.ell(hb(0,.030,.212),(.013,.013,.009),k=.004,mat=IRON)                                                       # the ring it was lifted on by
    return p
# ------------------------------------------------ iron and oak in the body
def gear():
    rng=np.random.default_rng(9); p=LP()
    for j,((q,g),w0,w1,b) in enumerate(straps()):
        n=len(q); t=np.gradient(q,axis=0); t/=np.linalg.norm(t,axis=1,keepdims=True); w=np.linspace(w0,w1,n)
        for i in range(n-1): f=i/(n-1); p.cur=next(bb for u,bb in b if f<=u); m=(q[i]+q[i+1])/2; ln=np.linalg.norm(q[i+1]-q[i])/2; obox(p,m+(g[i]+g[i+1])*.5*.003,q[i+1]-q[i],np.cross(g[i]+g[i+1],t[i]),(ln*1.25,.0050,(w[i]+w[i+1])/2),r=.003,mat=IRON,k=.003)
        for i in range(2,n-3,4): f=i/(n-1); p.cur=next(bb for u,bb in b if f<=u); s=np.cross(g[i],t[i]); [nail(p,q[i]+g[i]*.0065+s*e*w[i]*.50+t[i]*.010*e,g[i]+V(*rng.normal(0,.12,3)),.0100) for e in ((1,-1) if w[i]>.024 else (0,))]
        e,ge,te=q[-1],g[-1],t[-1]; s=np.cross(ge,te); p.cur=b[-1][1]                                                                                                     # the smith's ending: two curls and a leaf
        for sg in (1,-1): c,_=drape([e-te*.030+s*sg*.006,e+te*.004+s*sg*.024,e+te*.006+s*sg*.052,e-te*.026+s*sg*.058,e-te*.034+s*sg*.036,e-te*.018+s*sg*.034],.003,14,False); p.chain(c,np.linspace(.0085,.0050,14),k=.003,mat=IRON)
        c,_=drape([e-te*.01,e+te*.030,e+te*.062],.003,8,False); p.chain(c,np.array([.010,.012,.0145,.0155,.0140,.0100,.0055,.0012]),k=.003,mat=IRON)
    # the door's oak, grown into the shoulder that held it
    p.cur='LeftShoulder'; up=unit((.34,.10,1.)); fw=unit((-.05,-1.,.10)); out=np.cross(fw,up)
    for i,(y,l,z,th) in enumerate(((.115,.150,.000,.020),(.035,.185,.026,.022),(-.050,.128,-.012,.019))):
        c=V(.262,y,1.640+z)+out*(.012*(i%2)); u=unit(up+fw*(.10*(i-1))+out*.06*(i-1)); obox(p,c,fw,u,(.0385,th,l),r=.006,mat=OAK,k=.004); e=c+u*l
        for s in range(9): o=fw*rng.uniform(-.032,.032)+out*rng.uniform(-.012,.012); L=rng.uniform(.025,.110)*(1.2-abs(np.dot(o,fw))/.05); p.cone(e+o-u*.03,e+o*1.05+u*max(L,.01),rng.uniform(.009,.014),.0014,k=.004,mat=OAK)
        for s in (-1,1): nail(p,c+out*(th+.004)*1.+u*(-.02+.055*s)+fw*.012*s,out,.0110)
    obox(p,V(.268,.034,1.640)+out*.020,fw,up,(.128,.0060,.0170),r=.003,mat=IRON,k=.002); obox(p,V(.262,.034,1.600)-out*.024,fw,up,(.120,.0060,.0170),r=.003,mat=IRON,k=.002)
    # a chain for a belt, under the gut; the keys
    p.cur='Hips'; n=34; base,_=drape([(0,-.200,.955),(.185,-.110,.985),(.235,.030,1.000),(.140,.170,1.005),(0,.215,1.000),(-.140,.170,1.005),(-.235,.030,1.000),(-.185,-.110,.985),(0,-.200,.955)],.014,n+1)
    for i in range(n): c=(base[i]+base[i+1])/2; t=unit(base[i+1]-base[i]); o=unit(c-V(0,0,c[2])); link(p,c,o if i%2 else np.cross(t,o),t,.0135,.0052,st=1.75,mat=IRON)
    K=V(-.205,-.165,.900); p.tor(K,unit((-.6,-.8,.1)),.058,.0060,k=.002,mat=IRON); rope(p,[K+V(.004,.012,.055),K+V(.012,.030,.085),K+V(.020,.050,.100)],.0060)
    for i,(a,l) in enumerate(((-2.3,.150),(-1.75,.185),(-1.35,.135),(-.85,.165))):
        t0=unit((.8,-.6,0)); q=K+(t0*np.cos(a)+V(0,0,1.)*np.sin(a))*.058; d=unit(V(rng.uniform(-.25,.25)*.8,rng.uniform(-.1,.1)-.10,-1.)); f_=unit(np.cross(d,(0,1.,0))+V(0,rng.uniform(-.5,.5),0)); nn=unit(np.cross(f_,d)); p.tor(q+d*.018,nn,.0190,.0052,k=.002,mat=IRON); p.cyl(q+d*.036,q+d*l,.0062,.0062,k=.003,mat=IRON); p.tor(q+d*.050,d,.0070,.0030,k=.002,mat=IRON)
        for s,h in ((-.012,.024),(-.030,.018),(-.044,.024)): obox(p,q+d*(l+s)+f_*h*.6,f_,d,(h*.6,.0040,.0060),r=.0015,mat=IRON,k=.0015)
    # shackles the ankles have swollen over, a cuff on the arm that swings
    for s in ('Left','Right'):
        b,c=J[s+'LowerLeg'],J[s+'Foot']; d=unit(c-b); p.cur=s+'LowerLeg'; q=c-d*.060; e1=unit(np.cross(d,(0,1.,0))); e2=np.cross(d,e1); a=np.linspace(0,2*np.pi,19)
        for dz in (-.012,0,.012): p.chain([q+d*dz+(e1*np.cos(t)+e2*np.sin(t))*.0640+V(0,.006,0) for t in a],np.full(19,.0085),k=.003,mat=IRON)
        p.tor(q+V(0,-.076,-.004),(1.,0,0),.0150,.0050,k=.002,mat=IRON)
    for k in range(2): p.cur='RightLowerLeg'; b,c=J['RightLowerLeg'],J['RightFoot']; q=c-unit(c-b)*.060+V(-.004*k,-.098-.012*k,-.022-.023*k); link(p,q,(1.,0,0) if k%2 else (0,1.,.4),(0,-.35,-1.),.0120,.0046,mat=IRON)
    b,c=J['RightLowerArm'],J['RightHand']; d=unit(c-b); p.cur='RightLowerArm'; e1=unit(np.cross(d,(0,1.,0))); e2=np.cross(d,e1)
    for t,w,R_ in ((.090,.030,.0790),(.205,.024,.0560)):
        a=np.linspace(0,2*np.pi,25)
        for i in range(24): m=(a[i]+a[i+1])/2; u=e1*np.cos(m)+e2*np.sin(m); obox(p,b+d*t+u*R_,np.cross(d,u),d,(R_*.150,.0045,w/2),r=.002,mat=IRON,k=.003)
        for i in range(5): u=e1*np.cos(i*1.26)+e2*np.sin(i*1.26); nail(p,b+d*t+u*(R_+.004),u,.0075)
    # the draw-bar: oak, iron-shod, still in one of its brackets
    p.cur='Prop_hand_r'; F0=J['Prop_hand_r']; ax=unit((.002,-.94,.34)); sd=unit(np.cross(ax,(0,0,1.))); up=np.cross(sd,ax); m=lambda t:F0+ax*t
    p.chain([m(t)+V(0,0,0) for t in (-.25,-.10,0,.09,.16)],[.0225,.0210,.0205,.0210,.0250],k=.004,mat=OAK); obox(p,m(.440),ax,up,(.300,.0400,.0400),r=.010,mat=OAK,k=.010); obox(p,m(.235),ax,up,(.080,.0330,.0330),r=.012,mat=OAK,k=.012)
    for t,w,h in ((.235,.014,.0375),(.430,.017,.0445),(.715,.030,.0465),(.560,.012,.0440)): obox(p,m(t),ax,up,(w,h,h),r=.004,mat=IRON,k=.002); [nail(p,m(t)+(sd*np.cos(a)+up*np.sin(a))*(h+.001),sd*np.cos(a)+up*np.sin(a),.0085) for a in np.arange(4)*np.pi/2]
    obox(p,m(.755),ax,up,(.012,.0380,.0380),r=.006,mat=IRON,k=.004); rg=np.random.default_rng(3)
    for t,a in ((.665,.3),(.640,2.2),(.610,4.0),(.655,5.2),(.500,1.2),(.480,3.6)): u=sd*np.cos(a)+up*np.sin(a); u=unit(u+ax*rg.uniform(-.15,.25)); p.chain(crv([m(t)+u*.030,m(t)+u*.075,m(t)+u*(.105+.03*rg.random())+ax*rg.uniform(-.02,.03)],6),np.linspace(.0072,.0012,6),k=.002,mat=IRON)                                              # nails driven through
    p.tor(m(-.262),ax,.0190,.0070,k=.002,mat=IRON); p.cyl(m(-.275),m(-.245),.0240,.0240,k=.003,mat=IRON); rope(p,[m(t)+(sd*np.cos(t*330)+up*np.sin(t*330))*.0250 for t in np.linspace(-.105,.098,46)],.0052)
    return p
# ------------------------------------------------ the door
DF,DU=V(-.001,-.082,-.997),V(-.364,-.929,.077); DF/=np.linalg.norm(DF); DU=unit(DU-DF*np.dot(DU,DF)); DW=np.cross(DU,DF); GR=J['LeftHand']+unit(J['LeftHand']-J['LeftLowerArm'])*.074        # where the left fist closes
DC=GR+DF*.092-DW*.135+DU*.115; dd=lambda x,y,z=0.:DC+DW*x+DU*y+DF*z; DT=.024; WH,HH=.330,.575                                       # x away from the body, y up, z to the enemy, as he stands
top=lambda x:.205+.370*np.sqrt(np.clip(1-((WH-x)/(2*WH+.03))**2,0,1))                                                            # one leaf of a pointed doorway: high at the hinge, low beside his head
KEY=(-.205,-.060)
def door():
    rng=np.random.default_rng(23); p=LP(); p.cur='Prop_shield'; B_=lambda x,y,z,hx,hy,hz,mat=OAK,r=.004,a=0.,op=0,k=.002:obox(p,dd(x,y,z),DW*np.cos(a)+DU*np.sin(a),DU*np.cos(a)-DW*np.sin(a),(hx,hz,hy),r=r,mat=mat,op=op,k=k)
    yw=np.arctan2(DU[0],-DU[1]); pt=np.arccos(np.clip(DU[2],-1,1)); sc=1.12; S0=dd(.045,-.045,DT-.050); skullprims(p,S0,sc,yaw=-np.arctan2(-DU[0],-DU[1]),pitch=pt,eyes=False); B_(.045,.03,DT-.012-.110,.14,.20,.110,op=1,mat=IRON)
    xs=np.linspace(-WH,WH,6); low_=[-.575,-.520,-.575,-.455,-.560]
    for i in range(5):                                      # five boards, no two alike; one has lost its foot
        x0,x1=xs[i]+.0025,xs[i+1]-.0025; y1=top(x1)+.02; y0=low_[i]; z=rng.uniform(-.0035,.0035); B_((x0+x1)/2,(y0+y1)/2,z,(x1-x0)/2,(y1-y0)/2,DT,r=.005,a=rng.uniform(-.004,.004))
        for s in range(8 if i in(1,3) else 5): x=rng.uniform(x0+.012,x1-.012); l=rng.uniform(.01,.075 if i in(1,3) else .025); p.cone(dd(x,y0+.03,z+rng.uniform(-.010,.010)),dd(x+rng.uniform(-.006,.006),y0-l,z),.0140,.0016,k=.004,mat=OAK)
    c=[dd(x,top(x)+.052) for x in np.linspace(-WH-.10,WH+.02,40)]
    for z in (-.02,.02): p.chain([q+DF*z for q in c],np.full(40,.052),k=.003,mat=OAK,op=1)
    p.chain(crv([dd(-.075,-.575,0),dd(-.060,-.455,0),dd(-.082,-.350,0),dd(-.070,-.270,0)],14)-0*DF,np.interp(np.linspace(0,1,14),[0,.6,1],[.0200,.0085,.001]),k=.003,mat=OAK,op=1); p.ell(dd(.215,-.395,.020),(.050,.050,.050),k=.012,mat=OAK,op=1)          # split from the foot; an axe has been at it
    for x,y,a,l in ((.20,-.36,.6,.075),(.23,-.42,.9,.06),(.10,.20,-.7,.055),(-.25,.12,.5,.05)): q=dd(x,y,DT+.004); t=DW*np.cos(a)+DU*np.sin(a); p.chain(crv([q-t*l,q-DF*.012,q+t*l],7),np.array([.001,.0060,.0090,.0100,.0090,.0060,.001]),k=.002,mat=OAK,op=1)
    # iron: the rim of the arch, two long hinges with their curls, a foot-plate
    xs_=np.linspace(-WH+.004,WH-.004,19)
    for a_,b_ in zip(xs_[:-1],xs_[1:]): u=V(b_-a_,top(b_)-top(a_),0); t=DW*u[0]+DU*u[1]; m=dd((a_+b_)/2,(top(a_)+top(b_))/2-.016); obox(p,m,t,np.cross(t,DF),(np.linalg.norm(u)/2*1.12,DT+.0085,.0165),r=.003,mat=IRON,k=.002)
    for j,(y,l) in enumerate(((.185,.545),(-.265,.560))):
        n=16; T_=np.linspace(0,1,n+1)
        for i in range(n): f=(T_[i]+T_[i+1])/2; B_(WH-l*f,y+.008*np.sin(f*5+j),DT+.0045,l/n*.60,.0275*(1-.45*f),.0055,mat=IRON,r=.0025)
        for i in range(6): f=(i+.45)/6; nail(p,dd(WH-l*f,y+.008*np.sin(f*5+j)+.004*(-1)**i,DT+.0095),DF,.0115)
        e=(WH-l,y); z=DT+.006
        for s in (1,-1): p.chain(crv([dd(e[0]+.10,y+s*.006,z),dd(e[0]+.030,y+s*.034,z),dd(e[0]+.010,y+s*.078,z),dd(e[0]+.050,y+s*.096,z),dd(e[0]+.072,y+s*.066,z),dd(e[0]+.048,y+s*.052,z)],18),np.linspace(.0095,.0055,18),k=.003,mat=IRON); p.chain(crv([dd(WH-l*.38,y+s*.010,z),dd(WH-l*.47,y+s*.050,z),dd(WH-l*.40,y+s*.082,z),dd(WH-l*.33,y+s*.056,z)],13),np.linspace(.0090,.0048,13),k=.003,mat=IRON)
        p.chain(crv([dd(e[0]+.03,y,z),dd(e[0]-.005,y,z),dd(e[0]-.040,y,z)],7),np.array([.011,.013,.0150,.0150,.0120,.0070,.0012]),k=.003,mat=IRON); p.cyl(dd(WH+.004,y-.036,DT*.3),dd(WH+.004,y+.036,DT*.3),.0190,.0190,k=.003,mat=IRON); p.cyl(dd(WH+.004,y-.058,DT*.3),dd(WH+.004,y+.060,DT*.3),.0085,.0085,k=.002,mat=IRON)
    for x in (-.264,-.132,.0,.132,.264):                    # clout nails in rows
        for y in (.330,.045,-.120,-.420):
            if y>top(x)-.05 or rng.random()<.16 or (abs(x)<.1 and abs(y)<.1): continue
            nail(p,dd(x+rng.uniform(-.006,.006),y+rng.uniform(-.006,.006),DT),DF,.0095)
    # the lock: a plate, a keyhole with light behind it
    B_(KEY[0],KEY[1],DT+.003,.040,.058,.0055,mat=IRON,r=.003); [nail(p,dd(KEY[0]+a*.030,KEY[1]+b*.047,DT+.008),DF,.0055) for a in(1,-1) for b in(1,-1)]
    p.cyl(dd(KEY[0],KEY[1]+.010,DT-.012),dd(KEY[0],KEY[1]+.010,DT+.02),.0105,.0105,r=.001,k=.001,mat=EMB,op=1); B_(KEY[0],KEY[1]-.012,DT+.004,.0052,.022,.016,mat=EMB,r=.001,op=1,k=.001)
    # the knocker: a skull with the ring in its teeth
    p.cyl(dd(.045,.030,DT-.004),dd(.045,.030,DT+.012),.098,.088,r=.003,k=.002,mat=IRON); q=dd(.045,-.078,DT+.058); [nail(p,dd(.045+.080*np.cos(a),.030+.080*np.sin(a),DT+.010),DF,.0075) for a in np.linspace(0,2*np.pi,9)[:-1]]
    th=np.linspace(0,2*np.pi,25); p.chain([q+DW*np.cos(t)*.058+DU*(np.sin(t)*.064-.064)+DF*(.004-.018*(1-np.sin(t))/2*1.6) for t in th],.0088+.0022*(1-np.sin(th))/2,k=.002,mat=IRON); p.ell(q-DU*.130-DF*.030,(.017,.017,.017),k=.004,mat=IRON)
    # finger-nails were lost on this
    for x,y,a,l in ((-.15,-.33,-1.75,.13),(.02,-.36,-1.40,.16),(.15,-.10,-1.62,.12),(-.24,-.22,-1.5,.10),(.27,.08,-1.7,.14),(-.13,.12,-1.45,.11)):
        for i in range(4): t=DW*np.cos(a+.03*i)+DU*np.sin(a+.03*i); q=dd(x+.0165*i,y+.006*np.sin(i*2.),DT+.0015); L=l*rng.uniform(.65,1.1); p.chain(crv([q,q+t*L*.5+DW*rng.uniform(-.004,.004),q+t*L],6),np.array([.0008,.0040,.0046,.0042,.0034,.0006]),k=.0015,mat=OAK,op=1)
    # behind: ledges, a brace, the bar his fist has worn bright, the strut the forearm lies in
    for y,h in ((.190,.036),(-.270,.038)): B_(0,y,-DT-.013,WH-.028,h,.0130,a=.004)
    t=V(.52,.40,0); B_(.0,-.040,-DT-.012,.300,.030,.0110,a=np.arctan2(.40,.52))
    g=lambda s:GR+DU*s; p.cyl(g(-.082),g(.082),.0150,.0150,k=.002,mat=IRON)
    for s in (1,-1): p.chain(crv([g(s*.080),g(s*.098)+DF*.018,g(s*.100)+DF*.072],7),np.full(7,.0105),k=.004,mat=IRON); q=g(s*.100)+DF*.062; p.cyl(q,q+DF*.010,.026,.026,k=.003,mat=IRON)
    # he never let go: the wrist is roped to the handle. One end follows the hand, the other the door, so the ropes draw out when the arm hangs (the game holds the door upright off the fist: up to 20 cm) and lie short in a blow
    w0=J['LeftHand']; wd=unit(w0-J['LeftLowerArm']); w1=unit(np.cross(wd,(0,1.,0))); w2=np.cross(wd,w1); p.cur='LeftHand'
    for j in range(3): rope(p,[w0+wd*(-.030+.019*j+.004*np.sin(3*t))+(w1*np.cos(t)+w2*np.sin(t))*(.0500-.001*j) for t in np.linspace(0,2*np.pi,15)],.0092)
    for s,o in ((1,.012),(-1,.012),(1,-.016),(-1,-.010)):
        a_=w0+DU*s*.046+wd*o; b_=g(s*(.088 if o>0 else .058))+DF*(.004 if o>0 else -.012); m=lerp(a_,b_,.5)+DU*s*.012; p.cur='LeftHand'; rope(p,[a_-wd*.012,a_,lerp(a_,m,.5),m],.0095); p.cur='Prop_shield'; rope(p,[lerp(a_,m,.92),lerp(m,b_,.5),b_],.0095)
    for s in (1,-1): p.cur='Prop_shield'; rope(p,[g(s*(.052+.012*i))+(DF*np.cos(t)+DW*np.sin(t))*.0225 for i in range(3) for t in np.linspace(0,2*np.pi,9)[:-1]],.0085)
    return p
# ------------------------------------------------ hide
def hidef(a,s): a=np.asarray(a,float); return .55*np.sin(4.2*a+s)+.35*np.sin(9.3*a+2.2*s)+.18*np.sin(17*a-s)
AP=[dict(a0=-np.pi/2-1.02,a1=-np.pi/2+1.05,z0=.985,z1=.430,u=(.004,.330),s=1.1,yo=-.030),dict(a0=np.pi/2-1.25,a1=np.pi/2+1.20,z0=1.000,z1=.380,u=(.336,.700),s=3.0,yo=0.)]
def cloth():
    for k in AP:                                            # a butcher's weight of apron, before and behind, slit over the thighs
        U,T=grid(13,41); a=k['a0']+(k['a1']-k['a0'])*U; f=hidef(a,k['s'])*T**.7; X=np.cos(a)*(.238+.040*T+.026*f); Y=.004+k['yo']*(1-T)+np.sin(a)*(.190+.052*T**.8+.030*f); Z=k['z0']+(k['z1']-k['z0'])*T*(1-.10*np.cos(2*(a-k['a0']))+.05*np.sin(3*a+k['s']))
        L=ss(-.30,.30,np.cos(a)); up=ss(0,.45,T)*.86; sheet(np.stack([X,Y,Z],-1),np.stack([k['u'][0]+U*(k['u'][1]-k['u'][0]),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-up,LeftUpperLeg=up*L,RightUpperLeg=up*(1-L)))
    for s,u0 in (('Left',.706),('Right',.846)):             # rags bound under the knees
        b,c=J[s+'LowerLeg'],J[s+'Foot']; d,f_,o_,L=frame(b,c); U,T=grid(11,25); a=U*2*np.pi; r=lerp(.093,.080,T)+.006*np.sin(T*30+2*a)+.0025*np.sin(5*a+9*T); P=b+d*(L*lerp(-.02,.50,T))[...,None]+V(0,.012,0)+f_*(np.cos(a)*r)[...,None]+o_*(np.sin(a)*r)[...,None]; w=ss(.0,.16,T); sheet(P,np.stack([u0+U*.136,1-FOOT+.006+T*.86*(FOOT-.012)],-1),W_(U.shape,**{s+'LowerLeg':.55+.45*w,s+'UpperLeg':.45*(1-w)}))
PARTS=dict(body=(body,(-.92,-.42,-.02),(.92,.40,1.80),.0044,15800),helm=(helm,(-.16,-.32,1.50),(.16,.14,1.93),.0021,6200),gear=(gear,(-1.0,-.95,-.01),(.44,.36,2.00),.0032,11000),door=(door,(-.02,-.75,.80),(1.02,.72,1.16),.0032,8500))
AGG=dict(gear=6,helm=5,door=5); DENS=dict(body=.85,helm=1.7,gear=1.0,door=1.15); WBLEND=dict(body=.020,gear=.004,helm=.004); WSMOOTH=dict(body=14,gear=2,door=10)

# ------------------------------------------------ surfaces
CAX=unit((.002,-.94,.34)); SUP=unit((.34,.10,1.)); EY=[hb(x*.034,-.098,.052) for x in (1,-1)]
def dxyz(p): q=p-DC.astype(F); return q@DW.astype(F),q@DU.astype(F),q@DF.astype(F)
def along(p,ax,sq=.93): ax=ax.astype(F); return (p-ax[None]*((p@ax)*sq)[:,None]).astype(F)       # space drawn out along the grain
def grained(pc,p): return along(p,DU) if pc.name=='door' else np.where((p[:,0]<-.35)[:,None],along(p,CAX),along(p,SUP)).astype(F)
def segd(p,pts):
    d=np.full(len(p),9.,F)
    for a,b in zip(pts[:-1],pts[1:]): a,b=np.asarray(a,F),np.asarray(b,F); ba=b-a; h=np.clip(((p-a)@ba)/(ba@ba+1e-12),0,1); d=np.minimum(d,np.linalg.norm(p-a-h[:,None]*ba,axis=1))
    return d
def height(pc,p,w):
    if pc.name=='body': return flesh.relief(pc,p,w,DS,1.,veins=1.5,crease=1.5,rough=1.5)
    lump=noise(p,24*DS,5.5,3)-.5; fine=noise(p,150*DS,2.5,2)-.5; W1,W2=worley(p,17*DS,8.1); pit=ss(.52,.70,noise(p,40*DS,3.3,4)); rust=ss(.42,.60,noise(p,8*DS,1.9,4)); fl=noise(p,75*DS,6.1,3)-.5; big=noise(p,5*DS,4.4,2)-.5
    q=grained(pc,p); gr=noise(q,95*DS,3.1,4)-.5; g2=noise(q,26*DS,6.3,3); split=1-ss(.004,.022,np.abs(g2-.5)); worm=(1-ss(.10,.17,worley(p,52*DS,4.2)[0]))*ss(.50,.60,noise(p,6*DS,3.1,2)); fib=(lic(p,pc.vol,70*DS,3.1,.0040/DS,11)-.5)/.105
    hi=.0014*(W1-.5)+.0016*big-.0009*pit*(.3+.7*rust)+.0011*fl*rust; ho=.0036*gr+.0014*lump-.0026*split-.0014*worm; hb_=.0008*fib+.0011*lump
    return w[:,0]*hi+w[:,1]*ho+w[:,2]*hb_*.7+w[:,3]*.0008*lump+w[:,4]*(.0006*fib+.0005*fine),dict(gr=gr,split=split,worm=worm,rust=rust,pit=pit,fib=fib,lump=lump)
# ash hands: everybody it shut out (x, y on the leaf, turn, size, left or right, how dark, how far it slid)
HANDS=((-.150,-.215,.10,1.,1,1.,.0),(.020,-.250,-.18,.92,-1,.8,.05),(.170,-.030,.22,1.05,1,.9,.0),(-.255,.060,-.10,.95,-1,.7,.09),(.255,.110,-.25,.62,1,1.,.0),(-.070,.170,.05,1.,1,.55,.0),(-.235,-.385,.30,.60,-1,1.,.0),(-.180,-.400,.12,.58,1,.8,.03),(.120,-.455,-.2,.9,-1,.6,.10),(.190,.260,.3,1.,-1,.6,.04))
def prints(x,y):
    m=np.zeros(len(x),F); P=np.stack([x,y,0*x],1).astype(F); n=noise(P,55,3.3,3)-.5; n2=noise(P,14,8.3,2)
    for hx,hy,an,sz,sd,k,sl in HANDS:
        X,Y=x-hx,y-hy; c_,s_=np.cos(an),np.sin(an); u=(c_*X+s_*Y)/sz*sd; v=(-s_*X+c_*Y)/sz; v=np.where(v<0,v/(1+sl*14),v); d=(np.sqrt((u/.040)**2+(v/.046)**2)-1)*.040
        for b,e,r in (((-.028,.034),(-.044,.094),.0088),((-.010,.044),(-.014,.116),.0092),((.009,.043),(.014,.110),.0088),((.026,.034),(.040,.088),.0078),((-.034,-.014),(-.072,.030),.0100)):
            bx,by=e[0]-b[0],e[1]-b[1]; h=np.clip(((u-b[0])*bx+(v-b[1])*by)/(bx*bx+by*by),0,1); d=np.minimum(d,np.hypot(u-b[0]-h*bx,v-b[1]-h*by)-r)
        m=np.maximum(m,ss(.0040,-.0045,d+.012*n)*k*(.55+.45*ss(.35,.6,n2)))
    return m
def ironwork(p,m,av):
    n=noise(p,30,4.4,4)[:,None]; r_=(m['rust']*(.60+.40*m['pit'])+.60*ss(.62,.28,av)).clip(0,1)[:,None]; worn=ss(.86,1.,av)[:,None]*(1-r_)
    return mix(mix(col(.052,.050,.056)*(.7+.6*n),col(.190,.180,.180),worn*.60),mix(col(.034,.015,.011),col(.165,.062,.028),n),r_*.88),r_
def paint(pc,p,m,w,gn,av):
    z=p[:,2]; n1=noise(p,8,1.1,4)[:,None]; n2=noise(p,52,6.1,3)[:,None]; n3=noise(p,17,2.4,4)[:,None]; e=np.zeros((len(p),3),F); EM=col(1.,.42,.10); HOT=col(1.,.74,.34); cav=ss(.18,.80,av)[:,None]; W_=[w[:,i:i+1] for i in range(5)]
    if pc.name=='body':
        dirt=np.maximum(ss(.40,.0,z+.16*(n1[:,0]-.5)),ss(.46,.66,np.abs(p[:,0])+.10*(n1[:,0]-.5)))*.80; a,r=flesh.dead(p,m,w,av,pale=(.212,.204,.204),deep=(.088,.078,.086),bruise=(.066,.036,.054),mould=(.095,.100,.082),dirt=dirt,bone=((.36,.30,.21),(.54,.46,.34)),blot=.72)
        a=mix(a,a*col(.62,.44,.56),(ss(1.24,1.02,z+.10*(n3[:,0]-.5))*ss(.80,.95,z)*.60)[:,None])                                                     # blood has settled in the hang of the gut
        ds=np.min([segd(p,q[::2]) for (q,g),_,_,_ in straps()],0)+.010*(n2[:,0]-.5); raw=ss(.062,.030,ds)[:,None]; a=mix(a,a*col(.92,.46,.46),raw*.62)       # the skin round the iron never healed
        a=mix(a,col(.105,.042,.020),((ss(.56,.74,noise(p*A([1,1,.14],F),34,3.7,3))*ss(.24,.05,ds)*(z>.95))[:,None]*.60))                                      # and rust has run down from it
        return a,r-.10*raw[:,0],e
    ir,ru=ironwork(p,m,av); g_=np.clip(m['gr']*1.6+.5,0,1)[:,None]; oak=mix(col(.026,.018,.014),col(.112,.086,.067),(.62*g_+.38*n1))*(.72+.5*n2); oak=mix(oak,col(.128,.120,.114),ss(.42,.72,n3)*.55*cav); oak=mix(oak,col(.010,.007,.006),np.clip(m['split']*.8+m['worm'],0,1)[:,None]*.85)
    fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; hemp=mix(col(.050,.036,.026),col(.215,.165,.110),fib*.6+.4*n1)*(.65+.55*n2); bone=mix(col(.30,.24,.165),col(.52,.44,.32),ss(.3,.66,n1))*(.80+.30*fib); bone=mix(bone,col(.040,.030,.026),ss(.44,.66,n3)*.55); bone=mix(bone,col(.045,.032,.026),(1-cav)*.6)
    blk=col(.016,.013,.013)*(.6+.8*n2)
    if pc.name=='door':
        x,y,zz=dxyz(p); face_=(zz>.012)[:,None]; oak=mix(oak,col(.040,.046,.030)*(.6+.8*n2),(ss(-.30,-.58,y+.12*(n1[:,0]-.5))*.65)[:,None]); h=prints(x,y)[:,None]*face_*(.55+.45*cav); ash=col(.335,.325,.320)*(.75+.5*n2)
        so=((ss(.36,.05,np.hypot(x-KEY[0],(y-KEY[1])*.7)+.10*(n1[:,0]-.5))*.45)[:,None])*face_; oak=mix(oak,oak*.42,so); oak=mix(oak,ash,h*.78); ir=mix(ir,ash*.7,h*.35)
        a=W_[0]*ir+W_[1]*oak+W_[2]*bone+W_[3]*blk+W_[4]*hemp; r=w[:,0]*(.56+.30*ru[:,0])+w[:,1]*(.82+.10*h[:,0])+w[:,2]*.60+w[:,3]*.8+w[:,4]*.92; a*=(.26+.74*cav)
        k=np.hypot((x-KEY[0])*1.2,y-KEY[1]); key=w[:,3]*(k<.05); e+=mix(EM,HOT,(key*n1[:,0])[:,None])*(key*.95)[:,None]; e+=EM*((1-w[:,3])*face_[:,0]*.16*np.exp(-(k/.030)**2))[:,None]; return a,r,e
    a=W_[0]*ir+W_[1]*oak+W_[2]*blk+W_[3]*col(.03,.015,.01)+W_[4]*hemp; r=w[:,0]*(.60+.28*ru[:,0])+w[:,1]*.84+w[:,2]*.85+w[:,3]*.5+w[:,4]*.92
    if pc.name=='helm':
        d=np.min([np.linalg.norm(p-q.astype(F),axis=1) for q in EY],0); k=w[:,3]*(.55+.65*ss(.4,.8,noise(p,90,2.,3)*1.2)); e+=mix(EM,HOT,ss(.8,1.25,k)[:,None]*.6)*k[:,None]*.85; e+=EM*((1-w[:,3])*(.42*w[:,2]+.10*w[:,0])*np.exp(-(d/.026)**2))[:,None]
        run=ss(.55,.74,noise(p*A([1,1,.12],F),40,5.1,3))[:,None]*ss(.02,-.09,(p-O.astype(F))@HM[:,2].astype(F)-.06)[:,None]; a=mix(a,col(.050,.022,.016),run*.6)            # what has run out through the bars
    a*=(.26+.74*cav); return a,r,e
def metal(pc,p,m,w): return 0*w[:,0] if pc.name=='body' else (w[:,0]*(.60-.48*m['rust'])).clip(0,1)
def paint_cloth(X,Y,N_n):                                   # black ox-hide, greased and split; linen bound under the knees
    n1=N_n(18,5,3.,4); s2=N_n(80,3.,6.,3); fine=N_n(420,110,2.,3); mot=N_n(60,14,4.,3); cr=1-ss(.0,.035,np.abs(N_n(44,9,8.,4)-.5)); a=mix(np.array([.022,.014,.012],F),np.array([.100,.062,.046],F),(.5*ss(.25,.75,n1)+.5*ss(.3,.7,s2))[...,None])*(.80+.35*fine)[...,None]; a=mix(a,np.array([.150,.108,.082],F),(ss(.55,.80,s2)*ss(.35,.65,mot)*.45)[...,None]); a*=(1-.55*cr)[...,None]; ro=.62+.22*mot; Hm=(s2*1.6+fine*.5-cr*1.4).astype(F); al=np.ones_like(X,F)
    for k in AP:
        q=(X>=k['u'][0]-.003)&(X<k['u'][1]+.003); U=(X-k['u'][0])/(k['u'][1]-k['u'][0]); f=hidef(k['a0']+(k['a1']-k['a0'])*U,k['s']); a[q]*=(.62+.38*ss(-.7,.5,f)*1.1)[q][:,None]; e=Y<.93+.16*(N_n(17,0.,5.,3)-.5)+.05*(N_n(160,.6,9.,2)-.5)
        for u_,w_r,d in ((.27,.028,.42),(.58,.016,.26),(.83,.034,.34)): e&=~(np.abs(U-u_-.012*np.sin(Y*7+u_*30))<w_r*np.clip((Y-(1-d))/d,0,1)**1.3)
        al[q]=e[q].astype(F)
        for u_ in (.12,.44,.70): st=(np.abs(U-u_-.012*np.sin(Y*5+u_*20))<.006)&q; a[st]*=.35; Hm[st]-=1.6; st2=(np.abs(U-u_-.012*np.sin(Y*5+u_*20))<.020)&(((Y*26)%1.)<.30)&q; a[st2]=a[st2]*.4+np.array([.150,.115,.080],F)*.6; Hm[st2]+=1.2                                     # laced seams
    q=X>.703; band=.5+.5*np.sin(Y*44+X*150+5.*N_n(14,2,12.,2)); li=mix(np.array([.030,.023,.019],F),np.array([.112,.092,.072],F),(.22*band+.78*ss(.2,.8,n1))[...,None])*(.75+.4*fine)[...,None]; li=mix(li,np.array([.075,.022,.018],F),(ss(.56,.72,n1)*.55)[...,None]); a[q]=li[q]; ro[q]=.94; Hm[q]=(band*2.4+fine*.6)[q].astype(F); al[q]=(Y<.80+.12*(N_n(60,.0,5.,3)-.5))[q].astype(F)
    a=mix(a,np.array([.018,.014,.013],F),(ss(.55,1.05,Y+.35*(mot-.5))*.65)[...,None]); return a.astype(F),ro.astype(F),al,Hm
