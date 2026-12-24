// triangle soup BVH with an owner id per triangle; nearest hit that skips one owner. gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC
#include <stdlib.h>
#include <math.h>
#include <string.h>
#include <stdint.h>
typedef float f;
typedef struct{f lo[3];int32_t l;f hi[3];int32_t n;}Node; // n>0 leaf: l=first, n=count ; n==0 inner: l=left child, right=l+1
typedef struct{Node*N;int nn;int32_t*idx;const f*T;const int32_t*own;long nt;}B;
static f*C_;static int cmpax;
static void bounds(B*b,Node*n){ for(int k=0;k<3;k++){n->lo[k]=1e30f;n->hi[k]=-1e30f;} for(int i=0;i<n->n;i++){const f*t=b->T+9L*b->idx[n->l+i]; for(int v=0;v<3;v++)for(int k=0;k<3;k++){f x=t[3*v+k]; if(x<n->lo[k])n->lo[k]=x; if(x>n->hi[k])n->hi[k]=x;}}}
static void build(B*b,int ni,int depth){
  Node*n=&b->N[ni]; bounds(b,n); if(n->n<=6||depth>60)return;
  // binned SAH on centroid
  f clo[3]={1e30f,1e30f,1e30f},chi[3]={-1e30f,-1e30f,-1e30f}; for(int i=0;i<n->n;i++){const f*c=C_+3L*b->idx[n->l+i]; for(int k=0;k<3;k++){if(c[k]<clo[k])clo[k]=c[k];if(c[k]>chi[k])chi[k]=c[k];}}
  int ax=0; for(int k=1;k<3;k++)if(chi[k]-clo[k]>chi[ax]-clo[ax])ax=k; f w=chi[ax]-clo[ax]; if(w<1e-6f)return;
  #define NB 12
  int cnt[NB]={0}; f bl[NB][3],bh[NB][3]; for(int j=0;j<NB;j++)for(int k=0;k<3;k++){bl[j][k]=1e30f;bh[j][k]=-1e30f;}
  for(int i=0;i<n->n;i++){int id=b->idx[n->l+i]; int j=(int)((C_[3L*id+ax]-clo[ax])/w*NB); if(j>=NB)j=NB-1; cnt[j]++; const f*t=b->T+9L*id; for(int v=0;v<3;v++)for(int k=0;k<3;k++){f x=t[3*v+k]; if(x<bl[j][k])bl[j][k]=x;if(x>bh[j][k])bh[j][k]=x;}}
  f best=1e30f;int bj=-1; f la[NB];int lc[NB]; f l[3]={1e30f,1e30f,1e30f},h[3]={-1e30f,-1e30f,-1e30f};int c=0;
  #define AR(l,h) ((h[0]-l[0])*(h[1]-l[1])+(h[1]-l[1])*(h[2]-l[2])+(h[2]-l[2])*(h[0]-l[0]))
  for(int j=0;j<NB-1;j++){ c+=cnt[j]; for(int k=0;k<3;k++){if(bl[j][k]<l[k])l[k]=bl[j][k];if(bh[j][k]>h[k])h[k]=bh[j][k];} la[j]=c?AR(l,h):0;lc[j]=c;}
  f l2[3]={1e30f,1e30f,1e30f},h2[3]={-1e30f,-1e30f,-1e30f};c=0; for(int j=NB-1;j>0;j--){c+=cnt[j]; for(int k=0;k<3;k++){if(bl[j][k]<l2[k])l2[k]=bl[j][k];if(bh[j][k]>h2[k])h2[k]=bh[j][k];} f s=(c?AR(l2,h2)*c:0)+la[j-1]*lc[j-1]; if(lc[j-1]&&c&&s<best){best=s;bj=j;}}
  if(bj<0)return; int i=n->l,e=n->l+n->n-1; while(i<=e){int id=b->idx[i];int j=(int)((C_[3L*id+ax]-clo[ax])/w*NB); if(j>=NB)j=NB-1; if(j<bj)i++; else{b->idx[i]=b->idx[e];b->idx[e]=id;e--;}}
  int m=i-n->l; if(m==0||m==n->n)return; int L; 
  #pragma omp atomic capture
  { L=b->nn; b->nn+=2; }
  int first=n->l,tot=n->n; b->N[L].l=first;b->N[L].n=m;b->N[L+1].l=first+m;b->N[L+1].n=tot-m; n->l=L;n->n=0;
  if(tot>200000){
    #pragma omp task
    build(b,L,depth+1);
    build(b,L+1,depth+1);
    #pragma omp taskwait
  } else {build(b,L,depth+1);build(b,L+1,depth+1);}
}
B* bvh_new(const f*T,const int32_t*own,long nt){ B*b=calloc(1,sizeof(B)); b->T=T;b->own=own;b->nt=nt; b->idx=malloc(4*nt); C_=malloc(12*nt);
  #pragma omp parallel for
  for(long i=0;i<nt;i++){b->idx[i]=i; for(int k=0;k<3;k++)C_[3*i+k]=(T[9*i+k]+T[9*i+3+k]+T[9*i+6+k])/3;}
  b->N=malloc(sizeof(Node)*(nt+16)); b->nn=1; b->N[0].l=0;b->N[0].n=nt;
  #pragma omp parallel
  #pragma omp single
  build(b,0,0);
  free(C_); return b; }
// rays: o(3) d(3) unit, tmax; skip: owner to ignore (-1 none); out: t, tri, facing (+1 front face hit, -1 back face)
void bvh_hit(const B*b,const f*o,const f*d,const f*tm,const int32_t*skip,long n,f*ot,int32_t*otri,f*face,f*nrm){
  #pragma omp parallel for schedule(dynamic,2048)
  for(long r=0;r<n;r++){ const f*O=o+3*r,*D=d+3*r; f best=tm[r];int bt=-1; f inv[3]; for(int k=0;k<3;k++){f q=D[k]; if(fabsf(q)<1e-9f)q=q<0?-1e-9f:1e-9f; inv[k]=1/q;}
    int st[96],sp=0; st[sp++]=0; f bn[3]={0,0,0}; int sk=skip?skip[r]:-1;
    while(sp){ const Node*nd=&b->N[st[--sp]]; f t0=0,t1=best; int ok=1; for(int k=0;k<3;k++){f a=(nd->lo[k]-O[k])*inv[k],c=(nd->hi[k]-O[k])*inv[k]; if(a>c){f z=a;a=c;c=z;} if(a>t0)t0=a; if(c<t1)t1=c; if(t0>t1*1.00001f+1e-6f){ok=0;break;}} if(!ok)continue;
      if(nd->n==0){ if(sp<94){st[sp++]=nd->l;st[sp++]=nd->l+1;} continue; }
      for(int i=0;i<nd->n;i++){ int id=b->idx[nd->l+i]; if(b->own[id]==sk&&sk>=0)continue; const f*t=b->T+9L*id; f e1[3],e2[3],p[3],s[3],q[3]; for(int k=0;k<3;k++){e1[k]=t[3+k]-t[k];e2[k]=t[6+k]-t[k];s[k]=O[k]-t[k];}
        p[0]=D[1]*e2[2]-D[2]*e2[1];p[1]=D[2]*e2[0]-D[0]*e2[2];p[2]=D[0]*e2[1]-D[1]*e2[0]; f det=e1[0]*p[0]+e1[1]*p[1]+e1[2]*p[2]; if(fabsf(det)<1e-14f)continue; f iv=1/det; f u=(s[0]*p[0]+s[1]*p[1]+s[2]*p[2])*iv; if(u<-1e-5f||u>1.00001f)continue;
        q[0]=s[1]*e1[2]-s[2]*e1[1];q[1]=s[2]*e1[0]-s[0]*e1[2];q[2]=s[0]*e1[1]-s[1]*e1[0]; f v=(D[0]*q[0]+D[1]*q[1]+D[2]*q[2])*iv; if(v<-1e-5f||u+v>1.00001f)continue; f tt=(e2[0]*q[0]+e2[1]*q[1]+e2[2]*q[2])*iv; if(tt>0&&tt<best){best=tt;bt=id; bn[0]=e1[1]*e2[2]-e1[2]*e2[1];bn[1]=e1[2]*e2[0]-e1[0]*e2[2];bn[2]=e1[0]*e2[1]-e1[1]*e2[0];}
      } }
    ot[r]=bt>=0?best:-1; otri[r]=bt; f l=sqrtf(bn[0]*bn[0]+bn[1]*bn[1]+bn[2]*bn[2])+1e-20f; for(int k=0;k<3;k++)bn[k]/=l; face[r]=-(bn[0]*D[0]+bn[1]*D[1]+bn[2]*D[2]); if(nrm)for(int k=0;k<3;k++)nrm[3*r+k]=bn[k]; }
}
void bvh_free(B*b){ if(!b)return; free(b->N); free(b->idx); free(b); }
