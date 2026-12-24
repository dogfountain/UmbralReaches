"""clay.py for a beast (+y forward): views front,side,back,head,top,under. python3 ../kit/clayb.py out.jpg [coarse=1.6] [views=front,side,back,head] -- run in the foe's folder. Colours are the five material slots."""
import sys,time,os; t0=time.time(); KIT=os.path.dirname(os.path.abspath(__file__)); sys.path[:0]=[os.getcwd(),KIT]; from foe import *; import cv2,ctypes
B=ctypes.CDLL(KIT+'/libbvh.so'); B.bvh_new.restype=ctypes.c_void_p; out=sys.argv[1]; q=float(sys.argv[2]) if len(sys.argv)>2 else 1.6; views=(sys.argv[3] if len(sys.argv)>3 else 'front,side,back,head').split(',')
C=np.array(globals().get('CLAY',[(.16,.09,.07),(.22,.11,.08),(.62,.53,.40),(1.,.55,.12),(.10,.09,.09)]),F); T=[];K=[]
for k,(fn,lo,hi,h,tr) in PARTS.items():
    p=fn(); f_=Field(p,lo,hi,cs=.02); v,f=f_.mesh(h*q,0.); m=f_.pts(v,mat=True)[1]; m/=m.sum(1,keepdims=True)+1e-6; T.append(v[f].reshape(-1,9)); K.append((m@C)[f].mean(1)); print(k,len(p.p),'prims',len(f),'faces',v.min(0).round(2),v.max(0).round(2))
T=np.ascontiguousarray(np.concatenate(T),F); K=np.concatenate(K); own=np.zeros(len(T),np.int32); b=ctypes.c_void_p(B.bvh_new(P_(T),I_(own),ctypes.c_long(len(T)))); lo=T.reshape(-1,3).min(0); hi=T.reshape(-1,3).max(0); ctr=(lo+hi)/2; size=max(hi-lo)
def hit(o,d,tm):
    n=len(o); o=np.ascontiguousarray(o,F); d=np.ascontiguousarray(d,F); tm=np.full(n,tm,F); sk_=np.full(n,-1,np.int32); t=np.empty(n,F); tri=np.empty(n,np.int32); fc=np.empty(n,F); nr=np.empty((n,3),F); B.bvh_hit(b,P_(o),P_(d),P_(tm),I_(sk_),ctypes.c_long(n),P_(t),I_(tri),P_(fc),P_(nr)); return t,tri,fc,nr
size=max(hi[1]-lo[1],(hi[2]-lo[2])*1.1); hd=A(globals().get('FACE',J['head']+A((0,.12,.04)))); V=dict(front=(ctr,size*1.05,145,10),side=(ctr,size*1.30,-90,5),back=(ctr,size*1.05,-35,14),head=(hd,size*.36,140,6),top=(ctr,size*1.2,150,55),under=(ctr,size*1.1,150,-30),left=(ctr,size*1.30,90,5),bust=(hd,size*.62,-118,8)); ims=[]
for nm in views:
    c,s,az,el=V[nm]; W,H=560,720; az,el=np.radians(az),np.radians(el); d=A((np.sin(az)*np.cos(el),-np.cos(az)*np.cos(el),np.sin(el))); r=np.cross(-d,(0,0,1)); r/=np.linalg.norm(r); u=np.cross(r,-d); X,Y=np.meshgrid((np.arange(W)-W/2)/H*s,-(np.arange(H)-H/2)/H*s); o=(c+d*6+X[...,None]*r+Y[...,None]*u).reshape(-1,3); dd=np.broadcast_to(-d,o.shape); t,tri,fc,n=hit(o,dd,50.); h=tri>=0; im=np.zeros((W*H,3),F); im[:]=(.10,.115,.16); p=(o+dd*t[:,None])[h].astype(F); n=n[h]; n*=np.sign((n@d))[:,None]; col_=K[tri[h]]; L=np.zeros((len(p),3),F)
    for ld,lc in ((d*.55+u*.75-r*.6,(1.,.93,.82)),(-d*.5+u*.4+r*.9,(.42,.52,.95)),(d*.7+r*.7,(.22,.20,.24))):
        ld=ld/np.linalg.norm(ld); sh=hit(p+n*.004,np.broadcast_to(ld,p.shape),4.)[1]<0; L+=(np.clip(n@ld,0,1)*sh)[:,None]*A(lc)
    ao=np.zeros(len(p),F); rg=np.random.default_rng(0)
    for i in range(10): v_=rg.normal(size=(len(p),3)).astype(F); v_/=np.linalg.norm(v_,axis=1,keepdims=True); v_=v_+n; v_/=np.linalg.norm(v_,axis=1,keepdims=True)+1e-6; ao+=(hit(p+n*.004,v_,.35)[1]<0)/10
    c_=col_*(L+.42*ao[:,None]); c_[fc[h]<0]=(1,0,.9); im[h]=c_; im=np.clip(im/(im+.55)*1.55,0,1)**(1/2.2); ims.append((im.reshape(H,W,3)[:,:,::-1]*255).astype(np.uint8))        # magenta = a back face: the game would show nothing there
cv2.imwrite(out,np.hstack(ims),[1,90]); print('wrote',out,'size',(hi-lo).round(2),round(time.time()-t0,1),'s')
