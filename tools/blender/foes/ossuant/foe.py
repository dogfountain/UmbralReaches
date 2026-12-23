"""The Ossuant: worked example of a foe module. kit/build.py puts its own names (sheet, grid, folds, W_, S, noise, ss, mix, col, lic...) into this module before it calls these."""
from humanoid import *
def torso():
    rng=np.random.default_rng(8); p=LP()
    path=crv([(0,.030,.950),(0,.052,1.03),(0,.056,1.10),(0,.074,1.20),(0,.082,1.31),(0,.060,1.42),(0,.022,1.505),(0,-.004,1.572)],24)
    for i,c in enumerate(path):
        z=c[2]; p.cur='Hips' if z<.99 else 'Spine' if z<1.06 else 'Chest' if z<1.135 else 'UpperChest' if z<1.45 else 'Neck' if z<1.545 else 'Head'
        s=1.15 if z<1.12 else 1.0 if z<1.42 else .82; T=path[min(i+1,23)]-path[max(i-1,0)]; T/=np.linalg.norm(T); bk=np.cross(A((1,0,0.)),T)
        bk=bk if bk[1]>0 else -bk; p.ell(c,(.0235*s,.0190*s,.0118*s),k=.006,mat=BONE,dir=(1,0,0)); l=(.040+.050*np.exp(-((z-1.40)/.085)**2)+.012*rng.random())*s
        p.chain(A([c+bk*.012,c+bk*(.018+l*.55)-T*l*.18,c+bk*(.02+l)-T*l*.42]),[.0105*s,.0075*s,.0022],k=.006,**B)
        for x in (1,-1): p.cone(c+bk*.010,c+bk*.022+A((x*.036*s,0,.004)),.0075*s,.0055*s,k=.006,**B)
    # ribs: thick, uneven, two snapped; the sternum a keel of plates
    p.cur='UpperChest'; Z=np.linspace(1.425,1.150,10)
    for x in (1,-1):
        for i,z in enumerate(Z):
            w=np.interp(i,[0,2,6,9],[.082,.122,.150,.128]); f=np.interp(i,[0,3,6,9],[-.070,-.112,-.112,-.070]); dr=np.interp(i,[0,9],[.040,.085]); p.cur='UpperChest' if i<7 else 'Chest'
            pts=[(x*.016,.078,z),(x*w*.62,.094,z+.004),(x*w,.030,z-dr*.35),(x*w*.93,f*.55,z-dr*.75),(x*w*.52,f,z-dr)]
            if i<7: pts.append((x*.018,f-.012,z-dr*.86+.004*i))
            q=crv(pts,17); q+=rng.normal(0,.0012,q.shape); r=np.interp(np.linspace(0,1,17),[0,.2,.7,1],[.0085,.0100,.0108,.0082])*(1.08 if i<8 else .9)
            if (x,i) in ((1,5),(-1,3)): q=q[:11]; r=r[:11]*np.r_[np.ones(9),.8,.45]
            if i>=8: r=r*np.r_[np.ones(12),np.linspace(1,.35,5)]
            p.chain(q,r,k=.006,**B)
        p.cur='UpperChest'
        p.chain(crv([(x*.020,-.098,1.392),(x*.075,-.082,1.412),(x*.125,-.030,1.424),(x*.170,-.004,1.408)],9),[.0125,.0115,.0105,.010,.0098,.010,.011,.012,.014],k=.008,**B)      # collarbone
        p.ell((x*.098,.104,1.335),(.050,.0095,.078),k=.010,mat=BONE,yaw=x*.35,pitch=-.12,dir=(0,0,1)); p.chain(crv([(x*.055,.112,1.372),(x*.11,.118,1.392),(x*.165,.045,1.418)],6),[.007,.009,.010,.011,.012,.013],k=.008,**B)
    for z,w in ((1.372,.026),(1.335,.0215),(1.295,.020),(1.255,.0185),(1.215,.015),(1.180,.010)): p.ell((0,-.114-.010*np.sin((1.38-z)*12),z),(w,.0085,.0235),k=.010,mat=BONE,dir=(0,0,1))
    # the grave light: a clot of wax and ember hung in the cage on dried sinew
    p.cur='UpperChest'; g=A((0,-.018,1.262)); p.ell(g,(.040,.036,.056),k=.006,mat=EMBER); p.ell(g-A((0,0,.050)),(.022,.021,.040),k=.02,mat=EMBER)
    for k in range(11):
        a=k/11*2*np.pi+rng.uniform(-.2,.2); e=A((np.cos(a)*.10,.02+np.sin(a)*.075,1.262+rng.uniform(-.10,.13))); p.chain(crv([g+A((np.cos(a)*.034,np.sin(a)*.030,rng.uniform(-.03,.03))),(g+e)/2+A((0,0,-.012)),e],6),[.0070,.0042,.0034,.0034,.004,.006],k=.006,mat=ROOT)
    # dried hide and sinew: down the spine, across the gut, up the neck
    for k in range(16):
        x=rng.uniform(-.052,.052); p.cur='Chest'; p.chain(crv([(x*.7,.045+rng.uniform(-.03,.02),1.17),(x*1.1,.028+rng.uniform(-.05,.02),1.08),(x*1.7,.022+rng.uniform(-.03,.02),.985)],9),rng.uniform(.006,.012)*np.array([.6,1,1.1,1,.8,.8,.9,1,.7]),k=.010,mat=ROOT)
    for k in range(12):
        a=rng.uniform(0,2*np.pi); p.cur='Neck'; p.chain(crv([(np.cos(a)*.052,.020+np.sin(a)*.040,1.41),(np.cos(a+.4)*.032,.010+np.sin(a+.4)*.030,1.49),(np.cos(a+.8)*.036,-.012+np.sin(a+.8)*.034,1.568)],8),rng.uniform(.0045,.0085)*np.array([.8,1,.9,.8,.8,.9,1,.8]),k=.008,mat=ROOT)
    # pelvis: flared wings, the arch, the sacrum
    p.cur='Hips'
    for x in (1,-1):
        p.ell((x*.082,.022,.985),(.066,.0135,.066),k=.014,mat=BONE,yaw=-x*.55,pitch=.22,dir=(0,0,1)); p.chain(crv([(x*.040,.066,1.02),(x*.098,.052,1.050),(x*.146,-.018,1.030),(x*.132,-.062,.985)],10),[.010,.012,.013,.0135,.0135,.013,.0125,.012,.011,.009],k=.010,**B)
        p.ell((x*.112,.002,.915),(.034,.032,.034),k=.014,**B); p.chain(crv([(x*.105,-.020,.915),(x*.055,-.062,.905),(x*.006,-.074,.895)],6),[.014,.0125,.011,.0105,.011,.012],k=.010,**B); p.chain(crv([(x*.108,.022,.905),(x*.082,.035,.850),(x*.050,-.012,.845),(x*.018,-.066,.880)],8),[.013,.0125,.013,.012,.0105,.0095,.009,.0095],k=.010,**B)
    p.ell((0,.066,.965),(.040,.016,.058),k=.012,mat=BONE,pitch=-.25); return p
def shoulders():
    rng=np.random.default_rng(19); p=LP()
    # left: a stranger's skull on a fan of ribs; right: shoulder blades lapped like plates, spiked
    p.cur='LeftShoulder'; c=A((.205,-.002,1.440)); skullprims(p,c+A((.006,-.012,-.022)),.78,yaw=.55,pitch=-.12,eyes=False)
    for i,a in enumerate(np.linspace(-1.25,1.35,8)):
        o=A((.150+.03*np.cos(a),.004+.055*np.sin(a),1.432)); l=.155+.035*np.cos(a*1.3)+rng.uniform(-.015,.015); dr=A((np.cos(a)*.95,np.sin(a)*.95,0)); q=[o,o+dr*l*.45+A((0,0,.012)),o+dr*l*.85+A((0,0,-.050)),o+dr*l+A((0,0,-.120-.03*rng.random()))]; p.chain(crv(q,9),np.linspace(.0125,.0035,9),k=.006,**B)
    p.cur='RightShoulder'
    for i,(dx,dz,s,t) in enumerate(((0,.030,1.12,.35),(.040,-.006,1.0,.75),(.066,-.052,.86,1.08))):
        o=A((-.178-dx,.004,1.428+dz))
        for a in np.linspace(-1.2,1.2,7):
            u=A((-np.cos(a)*np.cos(t),np.sin(a),-np.cos(a)*np.sin(t))); p.cone(o+u*.022*s,o+u*A((.075,.085,.075))*s,.013*s,.0085*s,k=.020,**B)
        p.ell(o+A((-.030*np.cos(t),0,-.030*np.sin(t)))*s,(.056*s,.066*s,.0125),k=.016,mat=BONE,dir=(1,0,0))
        for a in (-.75,.05,.8):
            if i==2: continue
            u=A((-np.cos(a)*np.cos(t)*.8,np.sin(a),.62)); u/=np.linalg.norm(u); h=o+u*.030; l=(.105 if i==0 else .070)*rng.uniform(.85,1.15); p.chain(A([h,h+u*l*.55+A((0,.006,0)),h+u*l+A((0,.030,.0))]),[.0125,.0085,.0018],k=.008,**B)
    for sd,x in (('LeftShoulder',1),('RightShoulder',-1)):
        p.cur=sd
        for k in range(5): a=rng.uniform(-1,1); p.chain(crv([(x*.05,-.05+.06*a,1.415),(x*.12,-.04+.08*a,1.425),(x*.19,.05*a,1.40)],7),[.004,.006,.0055,.005,.005,.006,.004],k=.006,mat=ROOT)
    return p
def head():
    rng=np.random.default_rng(2); p=LP(); p.cur='Head'; O=J['Head']+A((0,.004,.004)); skullprims(p,O,1.10)
    # a saint's halo of ribs and finger bones driven into the back of the skull
    n=11
    for i in range(n):
        a=(i-(n-1)/2)/((n-1)/2)*1.72; c=O+A((0,.052,.120)); u=A((np.sin(a),.20,np.cos(a))); l=(.235 if i%2==0 else .150)*(1-.16*abs(a))*rng.uniform(.93,1.07); q=crv([c+u*.045,c+u*(.045+l*.5)+A((0,.022,0)),c+u*(.045+l)+A((0,-.010,0))],8)
        p.chain(q,np.interp(np.linspace(0,1,8),[0,.25,.8,1],[.0125,.0098,.0062,.0018])*(1.1 if i%2==0 else .85),k=.007,**B)
    a=np.linspace(-1.85,1.85,22); c=O+A((0,.060,.120)); p.chain(np.stack([np.sin(a)*.108+c[0],np.full(22,c[1])+.012,np.cos(a)*.108+c[2]],1),np.full(22,.0068),k=.005,mat=ROOT)
    for i in range(7): t=rng.uniform(-1.5,1.5); p.chain(crv([O+A((np.sin(t)*.10,.06,.12+np.cos(t)*.10)),O+A((np.sin(t)*.078,.028,.10+np.cos(t)*.074)),O+A((np.sin(t)*.070,-.010,.10+np.cos(t)*.072))],6),np.linspace(.0055,.003,6),k=.005,mat=ROOT)
    return p
def jaw():
    p=LP(); p.cur='Jaw'; O=J['Head']+A((0,.004,-.006)); s=1.10; T=lambda *q:A(q,float)*s+O; op=-.017
    for x in (1,-1):
        p.chain(A([T(x*.056,.000,.026),T(x*.055,-.002,-.012),T(x*.050,-.022,-.044+op),T(x*.034,-.066,-.056+op),T(x*.012,-.098,-.060+op),T(0,-.101,-.060+op)]),s*A([.0075,.0105,.0115,.0110,.0125,.0125]),k=.010,**B); p.cone(T(x*.055,-.020,-.020),T(x*.053,-.030,.012),.008,.0045,k=.010,**B)
    for i in range(10):
        th=(i-4.5)/4.5*1.18; u=A((.0265*np.sin(th),-.073-.0255*np.cos(th),-.047+op)); 
        if i in (3,): continue
        p.cone(T(*u),T(*(u+A((0,0,.0165)))),.0046*s,.0038*s,k=.0008,**B)
    return p
def arm(x,side):
    rng=np.random.default_rng(31+x); p=LP(); G=lambda n:J[side+n]; p.cur=side+'UpperArm'; a,b,c=G('UpperArm'),G('LowerArm'),G('Hand'); out=A((0,0,1.))
    p.ell(a+A((x*.004,0,.004)),(.0285,.0285,.0285),k=.008,**B); p.bone(a,b,.0148,1.55,1.75,bow=(0,.010,.004)); p.ell(b+A((0,.018,0)),(.024,.018,.020),k=.008,**B)
    d=(b-a)/np.linalg.norm(b-a); u=np.cross(d,A((0,1.,0))); 
    for k in range(9):
        f=k/9*2*np.pi; o0=A((0,np.cos(f),0))+u*np.sin(f); f+=1.3; o1=A((0,np.cos(f),0))+u*np.sin(f); p.chain(crv([a+d*.01+o0*.022,a+d*.10+o0*.024+o1*.006,a+d*.17+o1*.022,b-d*.015+o1*.018],9),rng.uniform(.0040,.0085)*np.array([.6,1,1.2,1.2,1,.8,.6,.5,.5]),k=.007,mat=ROOT)
    p.cur=side+'LowerArm'; d=(c-b)/np.linalg.norm(c-b); u=np.cross(d,A((0,1.,0)))
    p.bone(b+A((0,-.010,.004)),c+A((0,-.011,0)),.0098,1.5,1.55,bow=u*.010); p.bone(b+A((0,.018,0)),c+A((0,.013,0)),.0092,1.7,1.35,bow=-u*.008)
    n=7      # the bracer: long bones lashed round the forearm, their ends jutting past the elbow
    for k in range(n):
        f=k/n*2*np.pi+.3; o=A((0,np.cos(f),0))+u*np.sin(f); s=-.030-.055*(np.cos(f-.8)>.2)*rng.uniform(.6,1.1); e=.205+rng.uniform(-.02,.02); p.bone(b+d*s+o*.036,b+d*e+o*.027,.0083*rng.uniform(.9,1.15),1.6,1.45,k=.005)
    for t in (.045,.060,.135,.150,.163): p.tor(b+d*t,d,.0425-.05*t,.0052,k=.004,mat=ROOT)
    p.cur=side+'Hand'
    p.ell(c+d*.016,(.024,.024,.016),k=.012,**B)
    for f in ('Index','Middle','Ring','Little'):
        q=[G(f+'Proximal'),G(f+'Intermediate'),G(f+'Distal')]; p.cur=side+'Hand'; p.bone(c+d*.022+(q[0]-c)*.12+A((0,(q[0][1]-c[1])*.35,0)),q[0],.0062,1.35,1.5,k=.005)
        p.cur=side+f+'Proximal'; p.bone(q[0],q[1],.0058,1.45,1.40,k=.004); p.cur=side+f+'Intermediate'; p.bone(q[1],q[2],.0052,1.45,1.35,k=.004); p.cur=side+f+'Distal'; dd=(q[2]-q[1])/np.linalg.norm(q[2]-q[1]); L=.105 if f!='Little' else .080; dn=A((-x*.22,-.05,-.55)); p.chain(crv([q[2],q[2]+dd*L*.5+dn*.004,q[2]+dd*L+dn*.030],7),[.0082,.0078,.0072,.0062,.0048,.0032,.0012],k=.004,**B)
    q=[G('ThumbMetacarpal'),G('ThumbProximal'),G('ThumbDistal')]; p.cur=side+'ThumbMetacarpal'; p.bone(q[0],q[1],.0068,1.5,1.4,k=.005); p.cur=side+'ThumbProximal'; p.bone(q[1],q[2],.0060,1.45,1.35,k=.004); p.cur=side+'ThumbDistal'; dd=(q[2]-q[1])/np.linalg.norm(q[2]-q[1]); p.chain(A([q[2],q[2]+dd*.040,q[2]+dd*.075+A((0,0,-.018))]),[.0080,.0062,.0012],k=.004,**B)
    return p
def leg(x,side):
    rng=np.random.default_rng(41+x); p=LP(); G=lambda n:J[side+n]; a,b,c,t=G('UpperLeg'),G('LowerLeg'),G('Foot'),G('Toes'); p.cur=side+'UpperLeg'
    p.ell(a+A((-x*.004,0,.008)),(.030,.030,.030),k=.008,**B); p.cone(a,a+A((x*.034,.004,-.020)),.017,.020,k=.012,**B); p.ell(a+A((x*.040,.006,-.012)),(.020,.022,.032),k=.012,**B); p.bone(a+A((x*.030,.004,-.030)),b+A((0,.004,.012)),.0188,1.1,1.45,bow=(0,-.014,0))
    for s in (1,-1): p.ell(b+A((s*.020,.008,.006)),(.0205,.028,.023),k=.008,**B)
    d=(b-a)/np.linalg.norm(b-a)
    for k in range(13):
        f=k/13*2*np.pi; o=A((np.cos(f),np.sin(f),0)); o2=A((np.cos(f+1.),np.sin(f+1.),0)); p.chain(crv([a+A((x*.020,0,0))+o*.034,a*.66+b*.34+o*.034,a*.3+b*.7+o2*.028,b+o2*.026],10),rng.uniform(.0050,.0115)*np.array([.6,1,1.2,1.3,1.1,.9,.7,.6,.5,.5]),k=.009,mat=ROOT)
    p.cur=side+'LowerLeg'; p.ell(b+A((0,-.034,.004)),(.019,.011,.022),k=.006,**B)
    p.bone(b+A((-x*.004,-.004,-.016)),c+A((-x*.004,-.004,.020)),.0162,1.75,1.35,bow=(0,-.006,0)); p.bone(b+A((x*.030,.018,-.030)),c+A((x*.022,.010,.010)),.0078,1.5,1.6)
    for s,o in enumerate(((-.022,-.032),(.006,-.040),(.030,-.026))):      # greave: three shins split and lashed on the front
        u=A((x*o[0],o[1],0)); p.bone(b+u*1.0+A((0,-.004,.030-.012*abs(s-1)*2)),c+u*.80+A((0,0,.075)),.0112,1.55,1.2,k=.006)
    for z in (.10,.115,.245,.262): q=b+(c-b)*z/.44; p.tor(q+A((x*.002,-.006,0)),c-b,.0405-.03*z,.0054,k=.004,mat=ROOT)
    p.cur=side+'Foot'; p.ell(c+A((0,.032,-.036)),(.021,.034,.024),k=.012,**B); p.ell(c+A((0,-.020,-.014)),(.027,.034,.022),k=.012,**B)
    for i in range(5):
        u=(i-2)*.0165*x*-1; m=A((t[0]+u,t[1]+.018+.010*abs(i-1.5),.020)); p.cur=side+'Foot'; p.bone(c+A((u*.7,-.040,-.022)),m,.0072 if i else .0098,1.35,1.5,k=.006); p.cur=side+'Toes'; e=m+A((u*.35,-.040,-.006)); p.bone(m,e,.0066,1.4,1.3,k=.004); p.chain(A([e,e+A((u*.1,-.020,.004)),e+A((u*.15,-.045,-.010))]),[.0080,.0064,.0014],k=.004,**B)
    return p
def belt():
    rng=np.random.default_rng(7); p=LP(); p.cur='Hips'; a=np.linspace(0,2*np.pi,40); ring=np.stack([np.cos(a)*.150,np.sin(a)*.100+.002,1.012+.010*np.sin(a*3+1)],1); p.chain(ring,np.full(40,.0088),k=.004,mat=ROOT); p.chain(ring+A((0,0,-.017))+rng.normal(0,.0015,ring.shape),np.full(40,.0070),k=.004,mat=ROOT)
    skullprims(p,A((.074,-.106,.950)),.62,yaw=.30,pitch=-.1,eyes=False); skullprims(p,A((-.098,-.090,.942)),.54,yaw=-.55,pitch=.1,eyes=False)
    for (x,y) in ((.0,-.112),(.142,-.03),(-.146,.0),(-.03,-.110),(.11,.075)):
        z=1.0
        for i in range(int(rng.integers(5,9))): z-=.0215; c=A((x*(1+.01*i),y*(1+.012*i),z)); p.ell(c,(.0115,.0105,.0070),k=.003,mat=BONE,dir=(1,0,0)); p.cone(c,c+A((0,-.017 if y<0 else .017,-.006)),.0045,.002,k=.003,**B); p.cone(c-A((.014,0,0)),c+A((.014,0,0)),.0036,.0036,k=.003,**B)
        p.cone((x,y,1.01),(x*(1+.01*8),y*1.09,z),.003,.003,k=.003,mat=ROOT)
    return p
PARTS=dict(torso=(torso,(-.24,-.22,.80),(.24,.26,1.62),.0026,7000),shoulders=(shoulders,(-.42,-.24,1.20),(.46,.24,1.70),.0026,5200),head=(head,(-.40,-.20,1.52),(.40,.30,2.06),.0017,7200),jaw=(jaw,(-.12,-.18,1.44),(.12,.06,1.64),.0015,2000),
  arm_l=(lambda:arm(1,'Left'),(.12,-.24,.72),(.86,.12,1.46),.0024,3500),arm_r=(lambda:arm(-1,'Right'),(-.86,-.24,.72),(-.12,.12,1.46),.0024,3500),leg_l=(lambda:leg(1,'Left'),(.05,-.28,-.01),(.30,.14,.98),.0026,3000),leg_r=(lambda:leg(-1,'Right'),(-.30,-.28,-.01),(-.05,.14,.98),.0026,3000),belt=(belt,(-.24,-.20,.78),(.24,.16,1.08),.0024,2300))

DENS=dict(torso=1.,shoulders=1.05,head=1.75,jaw=1.6,arm_l=1.,arm_r=1.,leg_l=.9,leg_r=.9,belt=1.)   # texel density per piece
NAME='ossuant'; FOOT=.20      # FOOT: share of the map kept for cloth
def height(pc,p,w):
    a=(lic(p,pc.vol,60*DS,3.1,.0060/DS,11)-.5)/.105; fur=ss(.02,.5,np.abs(a)); fib=(lic(p,pc.vol,150*DS,9.2,.0024/DS,9)-.5)/.105; lump=noise(p,30*DS,5.5,3)-.5
    crack=np.abs(noise(p,9*DS,8.8,4)-.5); crack=(1-ss(.002,.011,crack))*ss(.48,.60,noise(p,6*DS,3.9,2)); pit=1-ss(.12,.42,worley(p,95*DS,2.2)[0]); pit=pit*ss(.45,.62,noise(p,14*DS,4.4,2))
    hr=.0007*fib+.0016*lump+.0011*(fur-1); ho=-.0016*crack-.0009*pit+.0022*lump+.00035*fib+.0011*ss(.50,.62,noise(p,22*DS,13.1,3)); he=.0022*lump; h=w[:,1]*hr+w[:,2]*ho+w[:,3]*he+w[:,0]*hr+w[:,4]*ho
    return h,dict(fur=fur,fib=fib,lump=lump,crack=crack,pit=pit)
def skirt(z0,z1,rx,ry,fx,fy,ph,u0,u1,rows=9,cols=61,front=0.):
    U,T=grid(rows,cols); a=U*2*np.pi+np.pi; drop=1+front*np.cos(a+np.pi/2)**2*0; fo=folds(a,ph)*T**.8; X=np.cos(a)*(rx+fx*T**.8+.019*fo); Y=np.sin(a)*(ry+fy*T**.8+.019*fo)+.004; Z=z0+(z1-z0)*T*drop+.010*np.sin(3*a+ph)*(1-T)
    L=ss(-.35,.35,np.cos(a)); s=np.clip(T*1.15-.05,0,1)*.80; sheet(np.stack([X,Y,Z],-1),np.stack([u0+U*(u1-u0),1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,Hips=1-s,LeftUpperLeg=s*L,RightUpperLeg=s*(1-L)))
def cloth():
    global U,T,a,fo,X,Y,Z,s,b,rr,R0
    skirt(1.022,.50,.148,.104,.052,.062,.7,.004,.330); skirt(1.026,.66,.156,.112,.060,.066,3.1,.336,.60,rows=7)
    U,T=grid(10,33); a=(U-.5)*3.7; fo=folds(a*1.25,1.9)*T**.7; X=np.sin(a)*(.100+.120*T**.7+.018*fo); Y=.022+np.cos(a)*(.092+.088*T**.6+.022*fo); Z=1.468-.020*np.abs(np.sin(a))**2-T*(.62-.30*np.abs(np.sin(a*.5))**1.5)+.004*fo
    s=np.clip((1.22-Z)/.22,0,1); sheet(np.stack([X,Y,Z],-1),np.stack([.606+U*.216,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,UpperChest=1-s,Chest=s*.7,Spine=s*.3))
    U,T=grid(8,41); a=U*2*np.pi+np.pi/2; b=T*2*np.pi; rr=.0275+.0060*np.sin(7*a+3*b)+.0045*np.sin(4*a-2*b+1); R0=.082+.006*np.sin(3*a); X=np.cos(a)*(R0+.018+np.cos(b)*rr); Y=.014+np.sin(a)*(R0*.88+.012+np.cos(b)*rr); Z=1.447+.020*np.sin(a)+np.sin(b)*rr*.92
    sheet(np.stack([X,Y,Z],-1)[::-1],np.stack([.828+U*.168,1-FOOT+.006+T*(FOOT-.012)],-1),W_(U.shape,UpperChest=np.full_like(U,.75),Neck=np.full_like(U,.25)))
O=J["Head"]+A((0,.004,.004)); EY=[O+A((x*.0300,-.052,.040))*1.10 for x in (1,-1)]; GL=A((0,-.018,1.262))
def paint(pc,p,m,w,gn,av):
    fib=np.clip(m['fib']*.5+.5,0,1)[:,None]; n1=noise(p,9,1.1,4)[:,None]; n2=noise(p,55,6.1,3)[:,None]; W_=[w[:,i:i+1] for i in range(5)]; ck=m['crack'][:,None]; pt=m['pit'][:,None]
    n0=noise(p,4.6,12.3,2)[:,None]; n4=noise(p,5.8,31.7,2)[:,None]; bone=mix(col(.30,.215,.130),col(.66,.560,.410),ss(.30,.66,n1)); bone=mix(bone,mix(col(.235,.215,.180),col(.47,.44,.375),n1),ss(.50,.62,n0)*.85); bone=mix(bone,mix(col(.125,.075,.040),col(.33,.215,.120),n1),ss(.53,.64,n4)*.85)       # bones of many dead: ivory, grave-grey, peat-brown
    bone=bone*(.74+.40*fib); st=ss(.45,.64,noise(p,16,2.4,4))[:,None]; bone=mix(bone,col(.120,.066,.034),st*.72); bone=bone*mix(.62,1.,ss(-.75,.35,gn[:,2]))[:,None]; gore=(np.clip(w[:,1]*3.2,0,1)*(1-w[:,1]))[:,None]; bone=mix(bone,col(.060,.022,.014),gore*.85)       # undersides stained, dried gore where the sinew holds; bone=mix(bone,col(.085,.045,.024),(ck*.9+pt*.5).clip(0,1)*.9)
    bone=mix(bone,bone*col(.72,.86,.72),ss(.58,.72,noise(p,12,8.4,3))[:,None]*.5)
    if pc.name=='head':                                    # soot from the eyes up the brow, the crown of the skull worn pale
        q=p-O.astype(F); so=np.exp(-((np.abs(q[:,0])-.034)/.022)**2)*ss(-.02,-.06,q[:,1])*ss(.030,.055,q[:,2])*ss(.150,.065,q[:,2]); bone=mix(bone,col(.026,.018,.014),(so*(.45+.75*n1[:,0]))[:,None].clip(0,1)*.9); bone=mix(bone,col(.095,.052,.028),(ss(.050,-.010,q[:,2])*.55)[:,None])
    if pc.name in('arm_l','arm_r'): bone=mix(bone,col(.050,.030,.024),ss(.60,.76,np.abs(p[:,0]))[:,None]*.80)       # hands and claws blackened
    if pc.name in('leg_l','leg_r'): bone=mix(bone,col(.085,.062,.042),ss(.20,.0,p[:,2]+.10*(n1[:,0]-.5))[:,None]*.72)  # grave earth to the shin
    hide=mix(col(.030,.013,.010),col(.165,.070,.042),ss(.15,1.,fib)*.7+.3*n2)*(.7+.6*n1)*(.42+.58*m['fur'][:,None]); wax=mix(col(.10,.045,.015),col(.60,.36,.13),n2)
    a=W_[0]*hide+W_[1]*hide+W_[2]*bone+W_[3]*wax+W_[4]*bone; r=W_[2]*(.62+.18*n2+.12*ck)+(W_[0]+W_[1])*(.72-.14*fib)+W_[3]*.55+W_[4]*.6; cav=ss(.22,.80,av)[:,None]; a=a*(.26+.74*cav); a=mix(a,a*col(.90,.72,.60),(1-cav)*.6)
    e=np.zeros((len(p),3),F); EM=col(1.,.50,.10); HOT=col(1.,.74,.30)
    if pc.name in('head','shoulders','belt'):
        a=mix(a,col(.010,.007,.006),W_[3]*(.96))
        if pc.name=='head': de=np.min([np.linalg.norm(p-q.astype(F),axis=1) for q in EY],0); k=ss(.0120,.0085,de)*.95*W_[3][:,0]+.05*np.exp(-(de/.022)**2)*W_[3][:,0]; e+=mix(EM,HOT,ss(.5,1.,k)[:,None])*k[:,None]
    if pc.name=='torso':
        k=.72*W_[3][:,0]*(.18+.90*ss(.42,.85,noise(p,70,2.,3)*1.35)); e+=mix(EM,HOT,ss(.45,1.,k)[:,None])*k[:,None]
        dg=np.linalg.norm(p-GL.astype(F),axis=1); tw=np.clip(((GL.astype(F)-p)/(dg[:,None]+1e-6)*gn).sum(1)*.7+.3,0,1); g=.26*np.exp(-(np.maximum(dg-.05,0)/.050)**2)*tw*(1-W_[3][:,0]); e+=EM*(a*1.6+.02)*g[:,None]*2.2         # its light on the inside of the cage
    return a,r.ravel(),e
def paint_cloth(X,Y,N_n):   # X 0..1 across, Y 0..1 down the strip
    H,S=X.shape
    fo=N_n(75,1.6,1.,2); fine=N_n(260,5,2.,3); big=N_n(16,4,3.,4); mot=N_n(60,14,4.,3); weave=.5+.25*np.sin(X*S*np.pi/2.0)+.25*np.sin(Y*H*np.pi/2.0)
    A_=mix(np.array([.052,.010,.012],F),np.array([.225,.040,.036],F),(ss(.25,.8,fo)*.65+.35*big)[...,None]); A_=mix(A_,np.array([.21,.145,.090],F),(ss(.52,.70,big)*.55)[...,None]); A_*=(.70+.35*weave*.8+.25*fine)[...,None]; A_=mix(A_,np.array([.035,.024,.018],F),(ss(.45,1.,Y+.25*(mot-.5))*.80)[...,None])
    edge=.70+.55*(N_n(42,0.,5.,3)-.5)+.40*(N_n(150,0.6,6.,2)-.5); al_=(Y<edge).astype(F); hole=(N_n(48,7,7.,3)>.665)&(Y>.18); rip=(np.abs(N_n(26,.5,8.,2)-.5)<.010)&(Y>.40); al_[hole|rip]=0
    sc=(X>.826); al_[sc]=1.; al_[(X<.60)&(X>.336)&(Y>edge*.94)]=0
    Hm=(fo*2.2+fine*.55+weave*.10).astype(F)
    return A_,.93+0*fo,al_,Hm