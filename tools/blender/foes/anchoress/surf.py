"""relief and colour of every surface: height(piece,p,w)->metres,masks ; paint(...)->albedo,rough,metal,emission (all linear)"""
import numpy as np; from lib import *; from foe import V,HT,HO,FLAMES,LC,LA,J,ring,RING,nrm_,HA,HZ,rp
F=np.float32; wts=lambda m:m/(m.sum(1,keepdims=True)+1e-6); col=lambda *c:np.array(c,F)[None]; mix=lambda a,b,t:a*(1-t)+b*t; N=noise
KIND=dict(crag=('slate','ashlar','wax','fire','iron'),robe=('wool',)*5,habit=('wool','wool','wool','linen','iron'),veil=('veil',)*5,head=('skin','raw','bone','fire','linen'),hand_l=('skin','raw','bone','fire','linen'),hand_r=('skin','raw','bone','iron','iron'),feet=('skin','raw','bone','fire','iron'),anchor=('ashlar','ashlar','wax','fire','iron'),lantern=('iron','horn','wax','fire','iron'))
STR=np.array([.10,.97,.22]); STR=(STR/np.linalg.norm(STR)).astype(F)
def tally(p,g):
    """days scratched in the rock: strokes in fives, in rows, cut into the upright faces"""
    sx=np.abs(g[:,0])>np.abs(g[:,1]); x=np.where(sx,p[:,1],p[:,0]); z0=p[:,2]; x,z=x*.98+z0*.10,z0*.99-x*.10; z=z+.004*(N(p,16,3.,2)-.5); r=np.floor(z/.098); zz=z/.098-r; xr=x+.043*np.sin(r*3.1)+.002*np.sin(zz*4+r); c=np.floor(xr/.0230); xx=(xr/.0230-c)-.5+.14*(zz-.5)*np.sin(c*5.3); k=np.mod(c,6); s=(1-ss(.055,.150,np.abs(xx)))*ss(.10,.16,zz-.03*np.sin(c*7.7))*(1-ss(.62,.72,zz-.05*np.sin(c*3.3)))*(k<4)
    q=np.mod(xr/.0230,6)/4.; d=(1-ss(.020,.050,np.abs(zz-.24-.28*q)))*(q<1.03)*(q>-.03); return (np.maximum(s,d)*(1-ss(.35,.60,np.abs(g[:,2])))).astype(F)
def tallywhere(p): return ss(.56,.60,N(p,4.6,4.4,2))*(p[:,2]>1.15)
def height(pc,p,w):
    K=KIND[pc.name]; use=lambda n:sum((w[:,i] for i in range(5) if K[i]==n),np.zeros(len(p),F)); h=np.zeros(len(p),F); m={}; a=use('slate')
    if a.max()>0:
        s=p@STR; n1=N(p,4.,1.3,3)-.5; t=s*46+7.*n1; fr=t-np.floor(t); ter=ss(0,.86,fr)-ss(.90,1.,fr); t2=s*190+10*n1+3*(N(p,17,5.,2)-.5); f2=t2-np.floor(t2); ter2=ss(0,.8,f2)-ss(.86,1.,f2); ck=np.abs(N(p*np.array([1,1,.45],F),9,8.8,4)-.5); ck=(1-ss(.002,.010,ck))*ss(.44,.56,N(p,5,3.9,2)); gr=N(p,210,2.,2)-.5; ch=N(p,38,6.,3)-.5; gg=pc.f.grad(p,.005); ta=tally(p,gg)*tallywhere(p)*ss(.5,.9,a)
        h+=a*(.0040*ter+.0011*ter2-.0024*ck+.0006*gr+.0032*ch-.0026*ta); m.update(ter=ter,ck=ck,gr=gr,ta=ta,ch=ch)
    a=use('ashlar')
    if a.max()>0:
        n1=N(p,14,2.,3)-.5; u=p@np.array([.55,.45,.70],F); cz=np.sin(u*620+9*n1)*ss(.35,.55,N(p,11,3.,2)); pit=1-ss(.10,.34,worley(p,120,2.2)[0]); pit=pit*ss(.45,.6,N(p,20,4.4,2)); ck=np.abs(N(p,12,8.8,4)-.5); ck=(1-ss(.002,.010,ck))*ss(.50,.60,N(p,7,3.9,2)); ta=tally(p,pc.f.grad(p,.005))*ss(.60,.64,N(p,6,9.4,2)); gr=N(p,230,2.,2)-.5
        h+=a*(.0052*n1+.00045*cz-.0011*pit-.0016*ck-.0022*ta+.0006*gr); m.update(pit=pit,cka=ck,taa=ta)
    a=use('wool')+use('veil')
    if a.max()>0:
        fb=(N(p,330,3.1,2)-.5)*3.2; n1=N(p,22,5.5,3)-.5; r=np.abs(N(p*np.array([1,1,.5],F),15,2.7,3)-.5); cr=1-ss(0,.06,r); pil=1-ss(.10,.40,worley(p,260,1.2)[0]); cz=ss(.16,.01,p[:,2]+.07*(N(p,13,3.3,3)-.5)*2) if pc.name=='robe' else 0*n1; lp=N(p,75,4.,3)-.5
        h+=a*(.00030*fb+.0024*n1+.0008*cr+.00030*pil+cz*(.0024+.0040*lp)); m.update(fb=fb,cr=cr,crust=cz,lp=lp,n1=n1)
    a=use('linen')
    if a.max()>0:
        n1=N(p,30,5.5,3)-.5; r=np.abs(N(p,34,6.6,3)-.5); cr=1-ss(0,.055,r); r2=np.abs(N(p,85,1.6,2)-.5); c2=1-ss(0,.06,r2); wv=np.sin(p[:,2]*2300)*np.sin((p[:,0]*.8+p[:,1]*.6)*2300); h+=a*(.0020*n1+.0009*cr+.00035*c2+.00012*wv)+(a*.0016*np.sin(np.arctan2(p[:,1],p[:,0])*74+p[:,2]*420) if pc.name=='habit' else 0); m.update(lcr=cr,ln=n1,lc2=c2)
    a=use('skin')
    if a.max()>0:
        k=2.2 if pc.name=='head' else 1.7; lum=N(p,55,5.5,3)-.5; fb=(lic(p,pc.vol,220,9.2,.0018,9)-.5)/.105; W1,_=worley(p,330*k**.3,2.2); pore=1-ss(.05,.35,W1); c1,c2=worley(p,95*k**.3,7.7); cre=1-ss(0,.10,c2-c1); ve=np.abs(N(p,17,8.8,3)-.5); ve=(1-ss(.004,.022,ve))*ss(.46,.58,N(p,9,3.9,2)); wr=np.sin(p[:,2]*900+14*(N(p,22,2.,2)-.5))*ss(.45,.6,N(p,19,7.,2))
        h+=a*(.00085*lum+.00022*fb-.00012*pore-.00022*cre+.00075*ve*(pc.name!='head')+.00022*ve*(pc.name=='head')+.00013*wr); m.update(cre=cre,ve=ve,lum=lum,pore=pore)
    a=use('iron')
    if a.max()>0:
        c1,_=worley(p,70,3.3); ham=ss(0,.7,c1); rp_=N(p,150,2.,3)-.5; pt=1-ss(.1,.35,worley(p,240,5.)[0]); pt=pt*ss(.48,.62,N(p,30,4.4,2)); k=.6 if pc.name=='lantern' else 1.; h+=a*k*(.0007*ham+.0008*rp_-.0006*pt); m.update(ham=ham,rs=rp_)
    a=use('wax')
    if a.max()>0: h+=a*(.0014*(N(p,60,1.,2)-.5)+.0010*(N(p*np.array([1,1,.25],F),190,2.,2)-.5))
    a=use('bone')+use('raw')
    if a.max()>0: h+=a*.0004*(N(p,160,1.,2)-.5)
    return h.astype(F),m
EY=[HT(x*.0312,-.0800,.0450) for x in (1,-1)]; SQ=V(.015,.335,1.565)
def lit(p,gn,srcs,fall):
    e=np.zeros(len(p),F)
    for q in srcs: d=np.array(q,F)-p; r=np.linalg.norm(d,axis=1); e+=np.clip((d/(r[:,None]+1e-6)*gn).sum(1)*.75+.25,0,1)/(1+(r/fall)**2)**1.6
    return e
def paint(pc,p,m,w,gn,av):
    K=KIND[pc.name]; n=len(p); z0_=np.zeros(n,F); mk=lambda k:m.get(k,z0_); a=np.zeros((n,3),F); r=np.zeros(n,F); me=np.zeros(n,F); e=np.zeros((n,3),F); n1=N(p,7,1.1,4)[:,None]; n2=N(p,60,6.1,3)[:,None]; n3=N(p,19,2.4,4)[:,None]; up=gn[:,2]; z=p[:,2]; cav=ss(.18,.80,av)[:,None]; EM=col(1.,.50,.13); HOT=col(1.,.76,.36)
    def put(name,A_,R_,M_=0.):
        nonlocal a,r,me
        q=sum((w[:,i] for i in range(5) if K[i]==name),np.zeros(n,F)); a=a+q[:,None]*A_; r=r+q*R_; me=me+q*M_; return q
    if 'slate' in K:
        b=mix(col(.022,.027,.038),col(.078,.090,.114),ss(.28,.70,n1)); b=mix(b,col(.074,.066,.086),ss(.50,.68,n3)*.45); b=b*(.72+.42*mk('ter')[:,None])*(.80+.40*n2)
        b=mix(b,col(.120,.078,.050),ss(.60,.74,N(p*np.array([1,1,.3],F),9,8.4,4))[:,None]*.28)                                              # iron stain run down it
        wt=ss(.50,.66,N(p*np.array([1.,1.,.10],F),24,3.,3)); b=mix(b,b*.42,wt[:,None]*ss(.2,-.3,up)[:,None]*0+wt[:,None]*.45)                       # water dark
        b=mix(b,col(.020,.020,.026),mk('ck')[:,None]*.85); b=mix(b,col(.235,.240,.250),mk('ta')[:,None]*.72)
        li=ss(.60,.68,N(p,26,3.3,4))*ss(.45,.60,N(p,6,7.1,2)); b=mix(b,col(.165,.180,.165)*(.7+.6*n2),li[:,None]*.55); mo=ss(.46,.62,N(p,11,7.7,4)+.42*(up-.55))*ss(.10,.6,up); b=mix(b,mix(col(.018,.030,.012),col(.085,.115,.035),N(p,150,3.,2)[:,None]),mo[:,None]*.9)
        put('slate',b,(.70+.14*n2[:,0]-.22*wt+.25*mo+.12*li).clip(.35,.97))
    if 'ashlar' in K:
        b=mix(col(.210,.205,.200),col(.430,.415,.385),ss(.30,.68,n1))*(.78+.40*n2); b=mix(b,col(.075,.070,.070),ss(.48,.66,n3)*.62); b=mix(b,col(.040,.034,.032),(mk('pit')*.6+mk('cka')*.8).clip(0,1)[:,None]); b=mix(b,col(.05,.045,.045),mk('taa')[:,None]*.75)
        if pc.name=='anchor': b=b*col(.42,.44,.50); b=mix(b,col(.42,.40,.36),ss(.55,.70,N(p,17,6.3,3))[:,None]*.45)             # salt on it
        mo=ss(.52,.66,N(p,13,7.7,4)+.40*(up-.6))*ss(.2,.7,up); b=mix(b,col(.045,.065,.022)*(.5+n2),mo[:,None]*.85); so=lit(p,gn,[],1.)[:,None]; put('ashlar',b,.84+.08*n2[:,0])
    if 'wool' in K or 'veil' in K:
        dk='veil' in K; b=mix(col(.013,.012,.016),col(.036,.033,.042),ss(.3,.7,n1)) if dk else mix(col(.040,.042,.052),col(.108,.112,.130),ss(.28,.70,n1)); b=b*(.74+.26*np.clip(mk('fb')*.5+.6,0,1.3)[:,None])*(.80+.36*n2)
        ridge=ss(-.25,.35,mk('n1')+.4*mk('cr'))[:,None]; b=mix(b,b*1.45+col(.012,.011,.010),ridge*ss(.5,.95,cav)*.45); b=mix(b,b*col(.62,.58,.58),ss(.54,.70,n3)*.55)                                                                                                             # worn thin on the folds, old stains
        if not dk: b=mix(b,col(.175,.172,.168)*(.7+.5*n2),ss(.62,.74,N(p*np.array([1,1,.35],F),12,5.4,4))[:,None]*.20)                                       # lime dust in streaks
        rr=.93-.05*ridge[:,0]
        if pc.name=='robe':
            d=ss(.46,.02,z+.22*(N(p*np.array([1,1,.4],F),12,3.6,3)-.5))[:,None]; b=mix(b,col(.040,.035,.033)*(.6+.8*n2),d*.72); c=mk('crust')[:,None]*ss(.36,.56,N(p,30,2.2,3))[:,None]; b=mix(b,mix(col(.150,.142,.132),col(.300,.288,.262),n2),c*.66); rr=mix(rr,.88,c[:,0])     # wet earth, then the lime it stands in
        put('veil' if dk else 'wool',b,rr)
    if 'linen' in K:
        b=mix(col(.300,.272,.225),col(.580,.545,.470),ss(.28,.70,n1)*.6+.4*ss(.2,.8,n2)); b=mix(b,b*col(.42,.33,.26),(mk('lcr')*.45+mk('lc2')*.18)[:,None]); b=mix(b,col(.105,.070,.045),ss(.54,.72,n3)*.62)
        if pc.name=='head':
            q=np.stack([np.abs(p[:,0]-e_[0]) for e_ in EY],1).min(1); q=q+.0045*(N(p,120,1.,2)-.5); st=(1-ss(.0035,.0125,q))*ss(EY[0][2]+.020,EY[0][2]+.004,z)*(p[:,1]<HO[1]-.05)*(z>HO[2]-.02); so=np.min([np.hypot(p[:,0]-e_[0],(p[:,2]-e_[2])*1.2) for e_ in EY],0)+9.*(p[:,1]>HO[1]-.030)+.006*(n3[:,0]-.5); b=mix(b,col(.050,.018,.013),np.maximum(st*.85,(1-ss(.010,.021,so))*.92)[:,None]); g=np.exp(-(np.min([np.hypot(p[:,0]-e_[0],p[:,2]-e_[2])+9.*(p[:,1]>HO[1]-.030) for e_ in EY],0)/.0105)**2)*(.35+.9*ss(.35,.7,N(p,330,2.,2))); e+=EM*(g*w[:,4]*.34)[:,None]
            b=mix(b,b*.55,ss(1.44,1.30,z)[:,None]*.5*n3*2)
        if pc.name=='habit': st=.5+.5*np.sin(np.arctan2(p[:,1],p[:,0])*74+z*420); b=b*col(.50,.46,.42)*(.45+.65*st[:,None])          # the lay of the cord
        if pc.name!='head': b=mix(b,col(.060,.044,.036),ss(.40,.60,n3)*(.7 if pc.name[:4]=='hand' else .35))
        put('linen',b,.92)
    if 'skin' in K:
        b=mix(col(.215,.185,.170),col(.400,.350,.310),ss(.28,.70,n1))*(.86+.26*n2); b=mix(b,col(.165,.085,.090),ss(.50,.68,n3)*.50); b=mix(b,col(.130,.100,.125),mk('ve')[:,None]*.42); b=mix(b,b*.62,mk('cre')[:,None]*.30)
        if pc.name=='head':
            c_=HT(0,-.088,-.026); d=np.linalg.norm((p-c_)*np.array([.75,1,1]),axis=1); b=mix(b,col(.120,.050,.050),(1-ss(.012,.030,d))[:,None]*.75); q=np.stack([np.abs(p[:,0]-e_[0]) for e_ in EY],1).min(1)+.005*(N(p,110,1.,2)-.5); st=(1-ss(.0020,.0085,q))*ss(HO[2]-.058,HO[2]-.010,z)*(z<EY[0][2]-.01); b=mix(b,col(.050,.018,.014),st[:,None]*.80); b=mix(b,b*col(.80,.62,.58),ss(.02,.0,np.abs(z-HO[2]-.004))[:,None]*.3)
        else:
            s=1 if pc.name=='hand_l' else -1; tips=np.min([np.linalg.norm(p-J[('Left' if s>0 else 'Right')+f_+'Distal'],axis=1) for f_ in ('Index','Middle','Ring','Little','Thumb')],0) if pc.name.startswith('hand') else z; d=ss(.075,.010,tips+.03*(n3[:,0]-.5)) if pc.name.startswith('hand') else ss(.22,.02,z+.12*(n3[:,0]-.5)); b=mix(b,col(.045,.032,.030)*(.6+.9*n2),d[:,None]*.84); b=mix(b,col(.36,.33,.28),ss(.60,.72,N(p,48,8.,3))[:,None]*.5*d[:,None])
        put('skin',b,.66+.12*n2[:,0]-.06*mk('ve'))
    if 'raw' in K: put('raw',mix(col(.030,.008,.009),col(.110,.024,.024),n2),.42)
    if 'bone' in K: put('bone',mix(col(.20,.15,.09),col(.46,.38,.26),n2)*(.6+.5*n1),.50)
    if 'wax' in K: put('wax',mix(col(.36,.30,.21),col(.62,.54,.41),n1)*(.8+.35*n2),.56)
    if 'iron' in K:
        ru=ss(.42,.66,N(p,24,4.4,4)+.5*mk('rs'))[:,None]; ed=ss(.5,.95,av)[:,None]; b=mix(col(.075,.068,.068),col(.21,.195,.185),ed*.6*n2*1.4); b=mix(b,mix(col(.060,.024,.014),col(.200,.080,.034),n2),ru*.85); put('iron',b,(.46+.40*ru[:,0]+.10*n2[:,0]),(.80*(1-ru[:,0]*.92)))
    if 'horn' in K:
        q=(p-LC.astype(F)); d_=q@LA.astype(F); rr=np.exp(-((d_-.012)/.040)**2); q=put('horn',mix(col(.18,.08,.025),col(.42,.24,.09),n2),.38); e+=(mix(EM,HOT,ss(.55,1.,rr)[:,None])*(q*(.10+.62*rr)*(.70+.55*N(p*np.array([1,1,1.],F),70,3.,3))*(1-.5*ss(.4,.62,n3[:,0])))[:,None])
    if 'fire' in K:
        q=put('fire',col(.05,.03,.02),.6)
        if pc.name=='crag':
            fl=np.min([np.linalg.norm((p-np.array(f_,F))*np.array([1,1,.5]),axis=1) for f_ in FLAMES],0); sq=np.linalg.norm((p-SQ.astype(F))*np.array([1,.3,.55]),axis=1); k=np.where(fl<.03,1.,.34*np.exp(-(sq/.055)**2)+.05); hz=np.min([np.abs(z-f_[2]+.012) for f_ in FLAMES],0); e+=mix(EM,HOT,np.where(fl<.03,ss(.03,.0,fl),.3)[:,None])*(q*k)[:,None]
    a=a*(.30+.70*cav); a=mix(a,a*col(.86,.72,.72),(1-cav)*.5)
    if pc.name in('crag','head','veil','habit'):                                              # her candles on the stone, on the linen
        g=lit(p,gn,FLAMES,.050)*(.35+.65*av)
        if pc.name=='crag': g+=1.3*lit(p,gn,[SQ+V(0,.050,-.03),SQ+V(0,.045,.05)],.030)*(av*.6+.4)
        if pc.name=='crag': g+=.62*lit(p,gn,[V(-.095,.020,1.66),V(.100,.030,1.70),V(0,.010,1.80)],.075)*ss(-.155,-.085,p[:,1])*(1-ss(.10,.24,p[:,1]))*(.35+.65*av)
        e+=EM*(a*.9+.004)*(g*np.clip(1-sum((w[:,i] for i in range(5) if K[i]=='fire'),np.zeros(n,F)),0,1))[:,None]*1.15
        if 'wax' in K: q=w[:,2]; top=np.min([np.linalg.norm(p-np.array(f_,F)-V(0,0,-.018),axis=1) for f_ in FLAMES],0); e+=EM*(q*.42*np.exp(-(top/.022)**2))[:,None]
    return a,r.clip(.05,1),me.clip(0,1),e
def strippaint(S,H,RG):
    X,Y=np.meshgrid((np.arange(S)+.5)/S,(np.arange(H)+.5)/H); q=lambda a,b,s,o:N(np.stack([X*a,Y*b,X*0+s],-1).reshape(-1,3).astype(F),1.,s,o).reshape(H,S); A_=np.zeros((H,S,3),F); R_=np.full((H,S),.8,F); M_=np.zeros((H,S),F); Hm=np.zeros((H,S),F); reg=lambda k:(X>RG[k][0]-.02)&(X<RG[k][1]+.02); f1=q(420,26,3.,3)[...,None]; f2=q(1500,180,5.,2)[...,None]
    s=reg('iron'); ru=ss(.40,.62,q(300,30,8.,4))[...,None]; c=mix(mix(np.array([.070,.064,.064],F),np.array([.24,.225,.215],F),ss(.4,.8,f1)),mix(np.array([.060,.024,.014],F),np.array([.215,.085,.036],F),f2),ru*.85); A_[s]=c[s]; R_[s]=(.44+.42*ru[...,0])[s]; M_[s]=(.82*(1-ru[...,0]*.92))[s]; Hm[s]=(f1[...,0]*1.6+f2[...,0]*.8)[s]
    s=reg('hair'); st=q(2100,5,9.,2); s2=q(700,2.5,4.,2); c=mix(np.array([.070,.068,.070],F),np.array([.270,.262,.255],F),ss(.30,.75,st)[...,None])*(.65+.6*s2[...,None]); c=mix(c,np.array([.10,.070,.050],F),(ss(.50,.70,q(60,3,7.,3))*.5)[...,None]); A_[s]=c[s]; R_[s]=.80; Hm[s]=(st*1.2+s2*.8)[s]
    s=reg('root'); c=mix(np.array([.030,.020,.016],F),np.array([.150,.098,.066],F),ss(.25,.8,f1)); A_[s]=c[s]; R_[s]=.90; Hm[s]=(f1[...,0]*3)[s]
    s=reg('grass'); c=mix(np.array([.028,.036,.014],F),np.array([.165,.170,.070],F),(Y**1.2)[...,None])*(.7+.6*f1); A_[s]=c[s]; R_[s]=.88; Hm[s]=f1[...,0][s]
    return A_,R_,M_,Hm
