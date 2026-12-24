"""game mesh: decimate the sculpt, add the grown parts (thorns, moss, berries), UVs, weights"""
import sys,time,struct,json,pickle; sys.path[:0]=['/home/claude/foes/thornwarden']
from detail import *; import fast_simplification as fs, xatlas
from scipy.spatial import cKDTree
t0=time.time(); log=lambda *a:print(*a,round(time.time()-t0,1),flush=True)
PC,base=pieces(); log('fields')
def clean(v,f):      # keep the big shells, drop floaters
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
    n,l=cc(coo_matrix((np.ones(len(f)*2),(np.r_[f[:,0],f[:,1]],np.r_[f[:,1],f[:,2]])),shape=(len(v),)*2),directed=False)
    c=np.bincount(l); ok=c[l]>max(60,.002*len(v)); k=ok[f].all(1); f=f[k]; u,i=np.unique(f,return_inverse=True); return v[u],i.reshape(-1,3).astype(np.int32)
low={}
for pc in PC:
    v,f=clean(*sculpt(pc)); v2,f2=fs.simplify(v,f,target_count=pc.tris,agg=4); v2,f2=clean(np.asarray(v2,F),np.asarray(f2,np.int32)) if pc.name!='x' else (v2,f2)
    low[pc.name]=(v2,f2); log(pc.name,len(f),'->',len(f2))
# ---------------------------------------------------------------- weights from the shipped mesh (same skeleton, same rest)
GLB='/home/claude/umbralreaches/art/models/bosses/vb_thornwarden.glb'
d=open(GLB,'rb').read(); nj=struct.unpack('<I',d[12:16])[0]; js=json.loads(d[20:20+nj]); bin_=d[20+nj+8:]
def acc(i):
    a=js['accessors'][i]; b=js['bufferViews'][a['bufferView']]; dt={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]; c={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
    o=b.get('byteOffset',0)+a.get('byteOffset',0); return np.frombuffer(bin_,dt,a['count']*c,o).reshape(a['count'],c)
at=js['meshes'][0]['primitives'][0]['attributes']; op=acc(at['POSITION']); op=np.stack([op[:,0],-op[:,2],op[:,1]],1); oj=acc(at['JOINTS_0']); ow=acc(at['WEIGHTS_0']); names=[js['nodes'][k]['name'] for k in js['skins'][0]['joints']]
NB=len(names); W0=np.zeros((len(op),NB),F); np.add.at(W0,(np.arange(len(op))[:,None],oj),ow); ix={n:i for i,n in enumerate(names)}
hcent=np.linalg.norm(op-np.array(HEART),axis=1)<.12; print('heart bones',[(names[i],round(float(x),2)) for i,x in enumerate(W0[hcent].mean(0)) if x>.02])
headish=W0[:,ix['Head']]+W0[:,ix['Jaw']]
src=(headish<.98); tr=cKDTree(op[src]); Ws=W0[src]
def onebone(n,name): w=np.zeros((n,NB),F); w[:,ix[name]]=1; return w
def adj_smooth(w,f,n,it):
    from scipy.sparse import coo_matrix
    e=np.r_[f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]; e=np.r_[e,e[:,::-1]]; M=coo_matrix((np.ones(len(e)),(e[:,0],e[:,1])),shape=(n,n)).tocsr(); M.data[:]=1; dg=np.asarray(M.sum(1)).ravel()
    for _ in range(it): w=.4*w+.6*(M@w)/dg[:,None]
    return w
W={}
v,f=low['body']; dist,i=tr.query(v,12); k=1/(dist+.004)**2; w=(Ws[i]*k[...,None]).sum(1)/k.sum(1)[:,None]
w[:,ix['Jaw']]=0; tb=[ix[n] for n in names if n.startswith('Cloth')]; w[:,tb]=0; w/=w.sum(1,keepdims=True)+1e-9; W['body']=adj_smooth(w,f,len(v),7)
W['skull']=onebone(len(low['skull'][0]),'Head'); W['antlers']=onebone(len(low['antlers'][0]),'Head'); W['jaw']=onebone(len(low['jaw'][0]),'Jaw'); W['heart']=onebone(len(low['heart'][0]),'Chest')
# tail: bones by arc
v=low['tail'][0]; c=crv(TAIL,200); s=np.argmin(((v[:,None]-c[None])**2).sum(-1),1)/199.
ibm=acc(js['skins'][0]['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1); org=np.array([np.linalg.inv(m.astype(float))[:3,3] for m in ibm]); org=np.stack([org[:,0],-org[:,2],org[:,1]],1)
chain=['Hips']+['Cloth_tail_0_%d'%i for i in range(4)]; bs=[-.02]+[float(np.argmin(((c-org[ix[n]])**2).sum(1))/199.) for n in chain[1:]]; print('tail bones at',np.round(bs,2),[tuple(org[ix[n]].round(2)) for n in chain[1:]])
ctr=[-.1]+[ (bs[i]+(bs[i+1] if i+1<len(bs) else 1.))/2 for i in range(1,5)]; w=np.zeros((len(v),NB),F)
for a in range(len(v)):
    x=np.interp(s[a],ctr,range(5)); i0=int(x); fr=x-i0; w[a,ix[chain[i0]]]+=1-fr; 
    if i0<4: w[a,ix[chain[i0+1]]]+=fr
W['tail']=w
log('weights')
# ---------------------------------------------------------------- grown parts: tubes with a UV strip each (kind, u0, v)
rng=np.random.default_rng(77); bv,bf=low['body']; bt=cKDTree(bv); G=dict(v=[],f=[],uv=[],w=[],n=[]); cnt=0
STRIP=dict(moss=(0,.40),thorn=(.42,.58),berry=(.60,.68))       # u ranges in the strip at the atlas foot
def tube(pts,r,sides,kind,w,flat=1.):
    global cnt
    pts=np.asarray(pts,float); n=len(pts); T=np.gradient(pts,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)+1e-9; ref=rng.normal(0,1,3); u=np.cross(T,ref); u/=np.linalg.norm(u,axis=1,keepdims=True)+1e-9; vv=np.cross(T,u)
    a=np.arange(sides+1)/sides*2*np.pi; lo,hi=STRIP[kind]; du=.024 if kind=='moss' else .04; u0=rng.uniform(lo,hi-du)
    N=u[:,None]*np.cos(a)[None,:,None]+vv[:,None]*np.sin(a)[None,:,None]*flat; V=pts[:,None]+N*np.asarray(r)[:,None,None]; N/=np.linalg.norm(N,axis=2,keepdims=True)
    uv=np.stack(np.broadcast_arrays(u0+a/(2*np.pi)*du,np.linspace(.02,.98,n)[:,None]),-1)
    q=np.arange(n*(sides+1)).reshape(n,sides+1); A0,B0,C0,D0=q[:-1,:-1],q[:-1,1:],q[1:,1:],q[1:,:-1]; F_=np.concatenate([np.stack([A0,B0,C0],-1).reshape(-1,3),np.stack([A0,C0,D0],-1).reshape(-1,3)])
    G['v'].append(V.reshape(-1,3)); G['n'].append(N.reshape(-1,3)); G['uv'].append(uv.reshape(-1,2)); G['f'].append(F_+cnt); G['w'].append(np.repeat(w[None],len(q.ravel()),0)); cnt+=q.size
def bw(p): return W['body'][bt.query(p)[1]]
bf_=PC[0].f
def on(p,it=8):
    p=np.asarray(p,F).reshape(-1,3).copy()
    for _ in range(it): p=(p-bf_.grad(p)*np.clip(bf_.pts(p),-.03,.03)[:,None]).astype(F)
    return p,bf_.grad(p)
# hackles: a crest of thorns raking back from the poll to the rump, tallest on the hump
sv=bv[(np.abs(bv[:,0])<.02)&(bv[:,2]>1.05)]; ys=np.linspace(-.72,.60,60); top=np.array([sv[np.abs(sv[:,1]-y)<.03][:,2].max() for y in ys])
for row,off in ((0,0),(1,.045),(-1,-.045),(2,.095),(-2,-.095)):
    for y in np.arange(-.70,.58,.040 if row==0 else .058 if abs(row)==1 else .085):
        y+=rng.uniform(-.014,.014); z=np.interp(y,ys,top); p,n=on([off+rng.normal(0,.008),y,z-abs(off)*.25]); p,n=p[0],n[0]; e=np.exp(-((y+.36)/.24)**2)+.30*np.exp(-((y-.42)/.12)**2)
        l=(.055+.20*e)*rng.uniform(.75,1.2)*(1,.72,.5)[abs(row)]; d=n*.85+np.array([off*2,.55,.0])+rng.normal(0,.10,3); d/=np.linalg.norm(d); t=np.linspace(0,1,5)[:,None]
        tube(p-n*.012+d*l*t+np.array([0,.42*l,-.10*l])*t**2,(.0075+.072*l)*np.array([1.15,.80,.52,.27,.02]),5,'thorn',bw(p))
for x in (1,-1):       # shoulder, haunch and elbow spurs
    for (c0,rad,k,ln) in (((.31,-.42,1.16),.11,13,.11),((.30,.44,1.06),.10,9,.08),((.27,-.36,.72),.05,4,.07),((.23,.60,.45),.03,3,.07)):
        for _ in range(k):
            p,n=on(np.array(c0)*[x,1,1]+rng.normal(0,rad*.55,3)); p,n=p[0],n[0]; l=ln*rng.uniform(.5,1.25); d=n+np.array([0,.5,.1])+rng.normal(0,.15,3); d/=np.linalg.norm(d); t=np.linspace(0,1,4)[:,None]
            tube(p-n*.01+d*l*t+np.array([0,.3*l,.12*l])*t**2,(.006+.085*l)*np.array([1.1,.7,.35,.02]),5,'thorn',bw(p))
# moss: hanging off the throat and jaw line, the elbows, the belly, the antlers
def hang(p,n,w,l,r,out=.02,seg=7):
    t=np.linspace(0,1,seg)[:,None]; sw=rng.normal(0,.10*l,3)*[1,1,0]; tube(p-n*.006+n*out*np.sin(np.minimum(t*2.2,np.pi/2))+np.array([0,0,-l])*t**1.15+sw*t**2+np.sin(t*rng.uniform(5,9)+rng.uniform(0,6))*t*rng.normal(0,.05*l,3)*[1,1,0],r*np.array([.6,1.0,.8,1.0,.6,.35,.04])*rng.uniform(.75,1.25,7),3,'moss',w,flat=.6)
def scatter(n,cond,lr,rr,out=.02):
    c=np.where(cond)[0]; 
    for i in rng.choice(c,min(n,len(c)),replace=False): p,nn=on(bv[i],3); hang(p[0],nn[0],W['body'][i],rng.uniform(*lr),rng.uniform(*rr),out)
x,y,z=bv.T; ndn=vnormals(bv,bf)
scatter(95,(y<-.50)&(z>1.16)&(z<1.56)&(np.abs(x)>.03),(.14,.34),(.007,.013)); scatter(40,(y<-.42)&(z>1.10)&(z<1.4)&(ndn[:,1]<-.3)&(np.linalg.norm(bv-np.array(HEART),axis=1)>.20),(.10,.22),(.006,.011))
scatter(42,(np.abs(y)<.36)&(z<.86)&(z>.62)&(ndn[:,2]<-.45),(.08,.24),(.006,.011)); scatter(26,(np.abs(x)>.17)&(y>-.60)&(y<-.25)&(z>.72)&(z<.98)&(ndn[:,1]>.2),(.10,.2),(.006,.010)); scatter(26,(y>.5)&(z>.6)&(z<1.),(.08,.18),(.006,.010))
av,af=low['antlers']; an=vnormals(av,af); hw=onebone(1,'Head')[0]
c=np.where((an[:,2]<-.55)&(np.abs(av[:,0])>.10))[0]
for i in rng.choice(c,64,replace=False): hang(av[i],an[i],hw,rng.uniform(.07,.30)*(1.3 if rng.random()<.25 else .8),rng.uniform(.004,.009),0)
jv,jf=low['jaw']; jn=vnormals(jv,jf); c=np.where((jn[:,2]<-.6))[0]; jw=onebone(1,'Jaw')[0]
for i in rng.choice(c,16,replace=False): hang(jv[i],jn[i],jw,rng.uniform(.05,.16),rng.uniform(.004,.008),0)
# thorn-berries in clusters under the tines
P=np.load('/home/claude/foes/thornwarden/pts.npz')['under']; P=P[(np.abs(P[:,0])>.16)]
for q in P[rng.choice(len(P),19,replace=False)]:
    for _ in range(int(rng.integers(3,6))):
        r=rng.uniform(.008,.0125); c=q+rng.normal(0,.013,3)+np.array([0,0,-.020]); tt=np.linspace(0,np.pi,5); tube(c+np.array([0,0,1.])*np.cos(tt)[:,None]*r,r*np.sin(tt)+1e-4,6,'berry',hw)
for k in G: G[k]=np.concatenate(G[k])
log('grown',len(G['f']))
# ---------------------------------------------------------------- UVs
order=[p.name for p in PC]; at_=xatlas.Atlas()
DENS=dict(body=1.,skull=1.75,jaw=1.6,antlers=1.15,heart=1.7,tail=1.)
for n in order: at_.add_mesh(low[n][0]*DENS[n],low[n][1].astype(np.uint32),vnormals(*low[n]))
co=xatlas.ChartOptions(); co.max_iterations=2; co.normal_deviation_weight=1.2; co.max_cost=4.; po=xatlas.PackOptions(); po.padding=5; po.resolution=0; po.texels_per_unit=0; po.bilinear=True; po.resolution=2048; po.bruteForce=False; po.rotate_charts=True
at_.generate(co,po); print('atlas',at_.width,at_.height,'charts',at_.chart_count,'util',round(at_.utilization,3)); log('uv')
out=[]; FOOT=.085
for i,n in enumerate(order):
    vm,ff,uv=at_[i]; V=low[n][0][vm]; N=vnormals(*low[n])[vm]; uv=uv.astype(float); uv=np.stack([uv[:,0],uv[:,1]*(1-FOOT)],1); out.append(dict(name=n,v=V,n=N,f=ff.astype(np.int32),uv=uv,w=W[n][vm]))
uv=G['uv'].copy(); uv[:,1]=1-FOOT+.004+uv[:,1]*(FOOT-.008); out.append(dict(name='grown',v=G['v'].astype(F),n=G['n'].astype(F),f=G['f'].astype(np.int32),uv=uv,w=G['w']))
for o_ in out:
    vv,ff_=o_['v'].astype(float),o_['f']; vol=(vv[ff_[:,0]]*np.cross(vv[ff_[:,1]],vv[ff_[:,2]])).sum()/6; print(o_['name'],'volume',round(float(vol),4),'normals out',round(float((np.cross(vv[ff_[:,1]]-vv[ff_[:,0]],vv[ff_[:,2]]-vv[ff_[:,0]])*o_['n'][ff_].mean(1)).sum(1).__gt__(0).mean()),3))
print('total tris',sum(len(o['f']) for o in out),{o['name']:len(o['f']) for o in out}); pickle.dump((out,names,FOOT,STRIP,(at_.width,at_.height)),open('/home/claude/foes/thornwarden/low.pkl','wb')); log('done')
