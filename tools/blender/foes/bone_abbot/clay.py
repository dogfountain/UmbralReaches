"""python3 clay.py out.jpg [clip:frac] [views] [coarse]: the whole figure as clay in one of his own poses"""
import sys,time,os; t0=time.time(); sys.path[:0]=[os.getcwd(),os.getcwd()+'/../kit']; from mesh import *; import cv2,ctypes
out=sys.argv[1]; clip,fr=(sys.argv[2].split(':')+['0'])[:2] if len(sys.argv)>2 else ('idle','.3'); views=(sys.argv[3] if len(sys.argv)>3 else 'front,side,back,head').split(','); q=float(sys.argv[4]) if len(sys.argv)>4 else 1.5; BV=ctypes.CDLL('../kit/libbvh.so'); BV.bvh_new.restype=ctypes.c_void_p
CL=A([(.33,.25,.19),(.17,.10,.08),(.62,.53,.40),(1.,.55,.12),(.55,.38,.14)]); WAX=A([(.62,.52,.36),(.17,.10,.08),(.62,.53,.40),(1.,.55,.12),(.05,.04,.04)]); DK=A([(.62,.52,.36),(.17,.10,.08),(.62,.53,.40),(.03,.02,.02),(.05,.04,.04)]); CC=dict(robe=(.070,.048,.052),cope=(.22,.035,.045),tunic=(.085,.058,.060),sleeve_l=(.080,.054,.058),sleeve_r=(.080,.054,.058),stole=(.42,.36,.27))
S=pose(clip,float(fr)) if clip!='rest' else pose(None); T=[];K=[];cnt={}
def add(v,f,w,c,nm): p=skin(v,w,S); T.append(p[f].reshape(-1,9)); K.append(c); cnt[nm]=cnt.get(nm,0)+len(f)
import pickle,hashlib
def cached(k,spec,q):
    P=spec[0](); h=hashlib.md5(P.arr().tobytes()+repr((spec[1:4],q)).encode()).hexdigest(); fn='/tmp/ab_%s.pkl'%k
    if os.path.exists(fn):
        d=pickle.load(open(fn,'rb'))
        if d[0]==h: return P,*d[1:]
    fl=Field(P,spec[1],spec[2],cs=.02); v,f=clean(*fl.mesh(spec[3]*q)); tr=spec[4]*3
    if len(f)>tr: v,f=fs.simplify(v,f,target_count=tr,agg=5); v=np.asarray(v,F); f=np.asarray(f,np.int32)
    m=fl.pts(v,mat=True)[1]; m/=m.sum(1,keepdims=True)+1e-6; w=None
    if k in PARTS: w=wsmooth(labelweights(P,v,WBLEND.get(k,.0035)),f,WSMOOTH.get(k,0))
    pickle.dump((h,v,f,m,w),open(fn,'wb')); return P,v,f,m,w
for k,spec in PARTS.items(): P,v,f,m,w=cached(k,spec,q); add(v,f,w,(m@CL)[f].mean(1),k)
lb={}
for k,spec in LIB.items(): P,v,f,m,_=cached(k,(*spec[:4],spec[4]/2.2),q); m=m.copy(); lb[k]=(v,f,(m@(DK if 'skull' in k else WAX if 'candle' in k or k=='skull4' else CL))[f].mean(1))
for (k,M,t,w) in INST: v,f,c=lb[k]; add((v@M.T+t).astype(F),f,np.repeat(wvec(w)[None],len(v),0),c*(.86+.3*((abs(t[0])*977)%1)),'inst '+k)
for s in SHEETS: o=shells(s); add(o['v'],o['f'],o['w'],np.repeat(A(CC[o['name']])[None],len(o['f']),0),'sheet '+o['name'])
o=tubes(); add(o['v'],o['f'],o['w'],np.repeat(A([(.40,.37,.33)]),len(o['f']),0),'sheet hair')
from collections import Counter; ni=Counter(i[0] for i in INST); print('budget',sum(PARTS[k][4] for k in PARTS)+sum(LIB[k][4]*n for k,n in ni.items())+sum(v for k,v in cnt.items() if 'sheet' in k),'parts',sum(PARTS[k][4] for k in PARTS),'inst',sum(LIB[k][4]*n for k,n in ni.items()),dict(ni),{k:v for k,v in cnt.items() if 'sheet' in k})
T=np.ascontiguousarray(np.concatenate(T),F); K=np.concatenate(K); own=np.zeros(len(T),np.int32); b=ctypes.c_void_p(BV.bvh_new(P_(T),I_(own),ctypes.c_long(len(T)))); lo=T.reshape(-1,3).min(0); hi=T.reshape(-1,3).max(0); print('figure',lo.round(2),hi.round(2),len(T),round(time.time()-t0,1))
def hit(o,d,tm):
    n=len(o); o=np.ascontiguousarray(o,F); d=np.ascontiguousarray(d,F); tm=np.full(n,tm,F); sk_=np.full(n,-1,np.int32); t=np.empty(n,F); tri=np.empty(n,np.int32); fc=np.empty(n,F); nr=np.empty((n,3),F); BV.bvh_hit(b,P_(o),P_(d),P_(tm),I_(sk_),ctypes.c_long(n),P_(t),I_(tri),P_(fc),P_(nr)); return t,tri,fc,nr
bp=lambda n,o=(0,0,0):(S[ix[n]]@np.r_[J[n]+A(o),1])[:3]; hd=bp('Head',(0,-.03,.10)); ctr=A((0,.0,1.0)); size=2.15; V=dict(front=(ctr,size,-32,8),side=(ctr,size,-88,5),back=(ctr,size,150,10),face0=(ctr,size,0,6),right=(ctr,size,75,6),head=(hd,.62,-30,5),chest=(bp('UpperChest',(0,-.1,0)),.62,-18,6),yoke=(bp('UpperChest',(0,0,.1)),1.0,150,16),crook=(bp('Prop_crozier')+pose(clip,float(fr))[ix['Prop_crozier']][:3,:3]@(foe.CH*.55),.8,-50,4) if clip!='rest' else (foe.CP+foe.CH*.5,1.,-32,8)); ims=[]
for nm in views:
    c,s,az,el=V[nm]; W_,H_=520,720; az,el=np.radians(az),np.radians(el); d=A((np.sin(az)*np.cos(el),-np.cos(az)*np.cos(el),np.sin(el))); r=np.cross(-d,(0,0,1)); r/=np.linalg.norm(r); u=np.cross(r,-d); X,Y=np.meshgrid((np.arange(W_)-W_/2)/H_*s,-(np.arange(H_)-H_/2)/H_*s); o=(c+d*6+X[...,None]*r+Y[...,None]*u).reshape(-1,3); dd=np.broadcast_to(-d,o.shape); t,tri,fc,n=hit(o,dd,50.); h=tri>=0; im=np.zeros((W_*H_,3),F); im[:]=(.030,.036,.055); p=(o+dd*t[:,None])[h].astype(F); n=n[h]; n*=np.sign((n@d))[:,None]; col_=K[tri[h]]; L=np.zeros((len(p),3),F)
    for ld,lc in ((d*.55+u*.75-r*.6,(1.,.93,.82)),(-d*.5+u*.4+r*.9,(.42,.52,.95)),(d*.7+r*.7,(.22,.20,.24))):
        ld=ld/np.linalg.norm(ld); sh=hit(p+n*.003,np.broadcast_to(ld,p.shape),4.)[1]<0; L+=(np.clip(n@ld,0,1)*sh)[:,None]*A(lc)
    ao=np.zeros(len(p),F); rg=np.random.default_rng(0)
    for i in range(8): v_=rg.normal(size=(len(p),3)).astype(F); v_/=np.linalg.norm(v_,axis=1,keepdims=True); v_=v_+n; v_/=np.linalg.norm(v_,axis=1,keepdims=True)+1e-6; ao+=(hit(p+n*.003,v_,.30)[1]<0)/8
    c_=col_*(L+.42*ao[:,None]); em=(col_[:,0]>.95); c_[em]=col_[em]*3; c_[fc[h]<0]=(1,0,.9); im[h]=c_; im=np.clip(im/(im+.55)*1.55,0,1)**(1/2.2); ims.append((im.reshape(H_,W_,3)[:,:,::-1]*255).astype(np.uint8))
cv2.imwrite(out,np.hstack(ims),[1,90]); print('wrote',out,round(time.time()-t0,1),'s')
