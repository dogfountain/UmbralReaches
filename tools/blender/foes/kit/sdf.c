// ordered SDF ops over points, with a uniform cell list. gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC
#include <math.h>
#include <stdlib.h>
#include <string.h>
typedef float f;
// prim: type,op,k,mat, a[3], b[3], ra, rb, r3, rot(pitch) , dir[3], dw  => 18 floats
#define NP 19
static inline f dot3(const f*a,const f*b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];}
static inline f vn(f x,f y,f z);
static f sd(const f*q,const f*p){
  const f*a=q+4,*b=q+7; int t=(int)q[0];
  if(t==0){ // round cone (cheap: lerped radius along segment)
    f ba[3]={b[0]-a[0],b[1]-a[1],b[2]-a[2]},pa[3]={p[0]-a[0],p[1]-a[1],p[2]-a[2]};
    f h=dot3(pa,ba)/(dot3(ba,ba)+1e-12f); h=h<0?0:h>1?1:h;
    f d[3]={pa[0]-ba[0]*h,pa[1]-ba[1]*h,pa[2]-ba[2]*h};
    return sqrtf(dot3(d,d))-(q[10]+(q[11]-q[10])*h);
  }
  if(t==1){ // ellipsoid: centre a, radii b, axes yaw r3 (about z) then pitch rot (about x)
    f x=p[0]-a[0],y=p[1]-a[1],z=p[2]-a[2];
    f cy=cosf(q[12]),sy=sinf(q[12]); f x1=cy*x+sy*y,y1=-sy*x+cy*y;
    f c=cosf(q[13]),s=sinf(q[13]); f y2=c*y1+s*z,z2=-s*y1+c*z;
    f k0=sqrtf(x1*x1/(b[0]*b[0])+y2*y2/(b[1]*b[1])+z2*z2/(b[2]*b[2]));
    f k1=sqrtf(x1*x1/(b[0]*b[0]*b[0]*b[0])+y2*y2/(b[1]*b[1]*b[1]*b[1])+z2*z2/(b[2]*b[2]*b[2]*b[2]))+1e-9f;
    return k0*(k0-1)/k1;
  }
  if(t==3){ // box: centre a, half sizes b, edge radius ra, turned yaw (z) then pitch (x) then rb = roll (y)
    f x=p[0]-a[0],y=p[1]-a[1],z=p[2]-a[2]; f cy=cosf(q[12]),sy=sinf(q[12]); f x1=cy*x+sy*y,y1=-sy*x+cy*y;
    f c=cosf(q[13]),s=sinf(q[13]); f y2=c*y1+s*z,z2=-s*y1+c*z; f cr=cosf(q[11]),sr=sinf(q[11]); f x3=cr*x1-sr*z2,z3=sr*x1+cr*z2;
    f u=fabsf(x3)-b[0]+q[10],v=fabsf(y2)-b[1]+q[10],w=fabsf(z3)-b[2]+q[10]; f m=fmaxf(u,fmaxf(v,w)); f ou=fmaxf(u,0),ov=fmaxf(v,0),ow=fmaxf(w,0);
    return sqrtf(ou*ou+ov*ov+ow*ow)+fminf(m,0)-q[10];
  }
  if(t==4){ // flat-ended cone from a (radius ra) to b (radius rb), edge radius yaw
    f ba[3]={b[0]-a[0],b[1]-a[1],b[2]-a[2]},pa[3]={p[0]-a[0],p[1]-a[1],p[2]-a[2]}; f e=q[12],ra=q[10]-e,rb=q[11]-e,L=sqrtf(dot3(ba,ba)),y=dot3(pa,ba)/L; f r2=dot3(pa,pa)-y*y,x=sqrtf(r2>0?r2:0); y-=e; L-=2*e;
    f k2x=rb-ra,k2y=L; f cx=x-fminf(x,y<L*0.5f?ra:rb),cyy=fabsf(y-L*0.5f)-L*0.5f; f tt=((rb-x)*k2x+(L-y)*k2y)/(k2x*k2x+k2y*k2y); tt=tt<0?0:tt>1?1:tt; f dx=x-rb+k2x*tt,dy=y-L+k2y*tt;
    f sg=(dx<0&&cyy<0)?-1.f:1.f; f d1=cx*cx+cyy*cyy,d2=dx*dx+dy*dy; return sg*sqrtf(d1<d2?d1:d2)-e;
  }
  if(t==5){ // rough box: centre a, half sizes b, corner ra, broken surface rb (noise, about 14 lumps a metre * 1/size), yaw about z, pitch about x, roll about y (slot 14); slot 15 bends the x ends inward over what it lies on
    f x=p[0]-a[0],y=p[1]-a[1],z=p[2]-a[2]; f cy=cosf(q[12]),sy=sinf(q[12]); f x1=cy*x+sy*y,y1=-sy*x+cy*y; f c=cosf(q[13]),s=sinf(q[13]); f y2=c*y1+s*z,z2=-s*y1+c*z; f cr=cosf(q[14]),sr=sinf(q[14]); f x3=cr*x1-sr*z2,z3=sr*x1+cr*z2;
    f u=x3/b[0]; y2+=q[15]*u*u; f n=q[11]>0?(vn(p[0]*30+a[0]*91,p[1]*30,p[2]*30+a[2]*57)-.5f)*1.4f+(vn(p[0]*75,p[1]*75+a[1]*33,p[2]*75)-.5f)*.7f:0;
    f d[3]={fabsf(x3)-b[0]+q[10],fabsf(y2)-b[1]+q[10],fabsf(z3)-b[2]+q[10]}; f m=fmaxf(d[0],fmaxf(d[1],d[2])); f o=0; for(int i=0;i<3;i++) if(d[i]>0)o+=d[i]*d[i]; return (sqrtf(o)+(m<0?m:0)-q[10]+q[11]*n)*.88f;
  }
  if(t==6){ // hat brim: centre a, reach front, side, back b, half thickness ra, wave rb, yaw, pitch, slots 14 side droop, 15 lift at the back, 16 droop at the front (below 0: a flap turned up)
    f x=p[0]-a[0],y=p[1]-a[1],z=p[2]-a[2]; f cy=cosf(q[12]),sy=sinf(q[12]); f x1=cy*x+sy*y,y1=-sy*x+cy*y; f c=cosf(q[13]),s=sinf(q[13]); f y2=c*y1+s*z,z2=-s*y1+c*z;
    f r=sqrtf(x1*x1+y2*y2)+1e-6f,ca=-y2/r,sa=x1/r,c2=ca*ca; f R=ca>0?b[1]+(b[0]-b[1])*c2:b[1]+(b[2]-b[1])*c2; f an=atan2f(sa,ca); R+=(vn(ca*3+7,sa*3+3,1.5f)-.5f)*.040f+(vn(ca*11+7,sa*11+3,4.5f)-.5f)*.016f;
    f t_=r/R; f t2=t_*t_; f z0=-q[14]*sa*sa*t2*(sa>0?1.25f:.70f)+(ca<0?q[15]*c2*t2:-q[16]*c2*c2*c2*t2)+q[11]*(sinf(3*an+1.1f)*.6f+sinf(5*an-.7f)*.4f)*t2; f th=q[10]*(1+.55f*expf(-(t_-.96f)*(t_-.96f)*260));
    f dz=fabsf(z2-z0)-th*.55f,dr=r-R+th*.45f; f o1=dz>0?dz:0,o2=dr>0?dr:0,mx=fmaxf(dz,dr); return (sqrtf(o1*o1+o2*o2)+(mx<0?mx:0)-th*.45f)*.72f;
  }
  // torus: centre a, axis b, major ra, minor rb
  f pa[3]={p[0]-a[0],p[1]-a[1],p[2]-a[2]}; f h=dot3(pa,b); f r2=dot3(pa,pa)-h*h; f r=sqrtf(r2>0?r2:0)-q[10];
  return sqrtf(r*r+h*h)-q[11];
}
void bbox(const f*q,f m,f*lo,f*hi){
  int t=(int)q[0]; const f*a=q+4,*b=q+7;
  if(t==0){f r=fmaxf(q[10],q[11])+m; for(int i=0;i<3;i++){lo[i]=fminf(a[i],b[i])-r;hi[i]=fmaxf(a[i],b[i])+r;}}
  else if(t==1){f r=fmaxf(b[0],fmaxf(b[1],b[2]))+m; for(int i=0;i<3;i++){lo[i]=a[i]-r;hi[i]=a[i]+r;}}
  else if(t==3){f r=sqrtf(dot3(b,b))+m; for(int i=0;i<3;i++){lo[i]=a[i]-r;hi[i]=a[i]+r;}}
  else if(t==4){f r=fmaxf(q[10],q[11])+m; for(int i=0;i<3;i++){lo[i]=fminf(a[i],b[i])-r;hi[i]=fmaxf(a[i],b[i])+r;}}
  else if(t==5){f r=sqrtf(dot3(b,b))+fabsf(q[15])+q[11]+m; for(int i=0;i<3;i++){lo[i]=a[i]-r;hi[i]=a[i]+r;}}
  else if(t==6){f r=fmaxf(b[0],fmaxf(b[1],b[2]))+.06f+m; for(int i=0;i<3;i++){lo[i]=a[i]-r;hi[i]=a[i]+r;}}
  else {f r=q[10]+q[11]+m; for(int i=0;i<3;i++){lo[i]=a[i]-r;hi[i]=a[i]+r;}}
}
typedef struct{f o[3],cs;int n[3];int*start;int*list;const f*P;int np;f far;}Cells;
Cells* cells_new(const f*P,int np,const f*o,const int*n,f cs,f marg){
  Cells*c=malloc(sizeof(Cells)); memcpy(c->o,o,12); memcpy(c->n,n,12); c->cs=cs;c->P=P;c->np=np;c->far=marg;
  long N=(long)n[0]*n[1]*n[2]; c->start=calloc(N+1,4); int*cnt=c->start;
  for(int pass=0;pass<2;pass++){
    if(pass){ int s=0; for(long i=0;i<=N;i++){int t=cnt[i];cnt[i]=s;s+=t;} c->list=malloc(4L*(s+1)); }
    int*fill= pass?malloc(4*(N+1)):0; if(pass)memcpy(fill,c->start,4*(N+1));
    for(int i=0;i<np;i++){ f lo[3],hi[3]; bbox(P+i*NP,marg+P[i*NP+2],lo,hi); int a[3],b[3];
      for(int k=0;k<3;k++){a[k]=(int)floorf((lo[k]-o[k])/cs);b[k]=(int)floorf((hi[k]-o[k])/cs); if(a[k]<0)a[k]=0; if(b[k]>=n[k])b[k]=n[k]-1;}
      for(int x=a[0];x<=b[0];x++)for(int y=a[1];y<=b[1];y++)for(int z=a[2];z<=b[2];z++){long id=((long)x*n[1]+y)*n[2]+z; if(pass)c->list[fill[id]++]=i; else cnt[id]++;}
    } free(fill);
  } return c;
}
static inline f evald(const Cells*c,const f*p,f*mat,f*dir){
  int i[3]; for(int k=0;k<3;k++){i[k]=(int)floorf((p[k]-c->o[k])/c->cs); if(i[k]<0||i[k]>=c->n[k]) return c->far;}
  long id=((long)i[0]*c->n[1]+i[1])*c->n[2]+i[2]; f d=c->far*1.5f; 
  if(mat)for(int k=0;k<5;k++)mat[k]=0; if(dir)dir[0]=dir[1]=dir[2]=0;
  for(int j=c->start[id];j<c->start[id+1];j++){ const f*q=c->P+c->list[j]*NP; f e=sd(q,p),k=q[2]; int m=(int)q[3]; const f*bq=q;
    if(q[18]>0){ while(j+1<c->start[id+1]){ const f*q2=c->P+c->list[j+1]*NP; if(q2[18]!=q[18])break; j++; f e2=sd(q2,p); if(e2<e){e=e2;bq=q2;} } }
    q=bq;
    if(q[1]==0){ f h=0.5f+0.5f*(d-e)/k; h=h<0?0:h>1?1:h; d=d+(e-d)*h-k*h*(1-h);
      if(mat){for(int z=0;z<5;z++)mat[z]*=1-h; mat[m]+=h;} }
    else { f h=0.5f-0.5f*(d+e)/k; h=h<0?0:h>1?1:h; d=d+(-e-d)*h+k*h*(1-h);
      if(mat&&m>=0){for(int z=0;z<5;z++)mat[z]*=1-h; mat[m]+=h;} }
    if(dir&&q[17]>0){ f w=q[17]*expf(-fmaxf(e,-0.02f)/(0.35f*k+0.006f)); dir[0]+=w*q[14];dir[1]+=w*q[15];dir[2]+=w*q[16]; }
  } return d;
}
void eval_pts(const Cells*c,const f*p,long n,f*d,f*mat,f*dir){
  #pragma omp parallel for schedule(dynamic,4096)
  for(long i=0;i<n;i++) d[i]=evald(c,p+3*i,mat?mat+5*i:0,dir?dir+3*i:0);
}
void eval_grid(const Cells*c,const f*o,const int*n,f h,f*d){
  #pragma omp parallel for schedule(dynamic,2)
  for(int x=0;x<n[0];x++)for(int y=0;y<n[1];y++)for(int z=0;z<n[2];z++){f p[3]={o[0]+x*h,o[1]+y*h,o[2]+z*h}; d[((long)x*n[1]+y)*n[2]+z]=evald(c,p,0,0);}
}
// noise
static inline f hsh(int x,int y,int z){unsigned h=x*374761393u+y*668265263u+z*2147483647u*3u+z*1274126177u; h=(h^(h>>13))*1274126177u; h^=h>>16; return (h&0xffffff)*(1.f/16777215.f);}
static inline f vn(f x,f y,f z){int X=(int)floorf(x),Y=(int)floorf(y),Z=(int)floorf(z);x-=X;y-=Y;z-=Z;
  x=x*x*x*(x*(x*6-15)+10);y=y*y*y*(y*(y*6-15)+10);z=z*z*z*(z*(z*6-15)+10);
  #define L(a,b,t) ((a)+((b)-(a))*(t))
  return L(L(L(hsh(X,Y,Z),hsh(X+1,Y,Z),x),L(hsh(X,Y+1,Z),hsh(X+1,Y+1,Z),x),y),L(L(hsh(X,Y,Z+1),hsh(X+1,Y,Z+1),x),L(hsh(X,Y+1,Z+1),hsh(X+1,Y+1,Z+1),x),y),z);}
void noise_pts(const f*p,long n,f fr,f seed,int oct,f*o){
  #pragma omp parallel for
  for(long i=0;i<n;i++){f a=.5f,s=0,q=fr,w=0;for(int k=0;k<oct;k++){s+=a*vn(p[3*i]*q+seed+k*7.3f,p[3*i+1]*q+seed*2.1f,p[3*i+2]*q-seed);w+=a;a*=.5f;q*=2.03f;}o[i]=s/w;}
}
void worley(const f*p,long n,f fr,f seed,f*o1,f*o2){
  #pragma omp parallel for
  for(long i=0;i<n;i++){f x=p[3*i]*fr+seed,y=p[3*i+1]*fr+seed,z=p[3*i+2]*fr+seed;int X=(int)floorf(x),Y=(int)floorf(y),Z=(int)floorf(z);f a=9,b=9;
   for(int u=-1;u<2;u++)for(int v=-1;v<2;v++)for(int w=-1;w<2;w++){int r=X+u,s=Y+v,t=Z+w;f dx=r+hsh(r,s,t)-x,dy=s+hsh(r+71,s,t)-y,dz=t+hsh(r,s+37,t)-z;f d=dx*dx+dy*dy+dz*dz; if(d<a){b=a;a=d;}else if(d<b)b=d;}
   o1[i]=sqrtf(a);o2[i]=sqrtf(b);}
}
// line-integral-convolved value noise along a direction volume V (n0,n1,n2,3), origin o, cell h
void lic(const f*p,long n,const f*V,const int*vn3,const f*o,f h,f fr,f seed,f step,int ns,f*out){
  #pragma omp parallel for schedule(dynamic,4096)
  for(long i=0;i<n;i++){ f s=0,w=0;
    for(int sg=-1;sg<2;sg+=2){ f q[3]={p[3*i],p[3*i+1],p[3*i+2]};
      for(int k=0;k<ns;k++){ f ww=1.f-(f)k/ns; if(!(sg==1&&k==0)){ s+=ww*vn(q[0]*fr+seed,q[1]*fr,q[2]*fr-seed); w+=ww; }
        f g[3];int I[3];int ok=1; for(int a=0;a<3;a++){g[a]=(q[a]-o[a])/h;I[a]=(int)floorf(g[a]);if(I[a]<0||I[a]>=vn3[a]-1){ok=0;break;}g[a]-=I[a];} if(!ok)break;
        f d[3]={0,0,0}; for(int c=0;c<8;c++){int x=c&1,y=(c>>1)&1,z=c>>2; f u=(x?g[0]:1-g[0])*(y?g[1]:1-g[1])*(z?g[2]:1-g[2]); const f*v=V+3*(((long)(I[0]+x)*vn3[1]+I[1]+y)*vn3[2]+I[2]+z); d[0]+=u*v[0];d[1]+=u*v[1];d[2]+=u*v[2];}
        f l=sqrtf(dot3(d,d)); if(l<1e-6f)break; for(int a=0;a<3;a++)q[a]+=sg*step*d[a]/l; } }
    out[i]=s/w; }
}
