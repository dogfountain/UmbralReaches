#include <math.h>
// rasterise UV triangles: tri id + barycentrics per texel
void rast(const float*uv,const int*f,int nf,int S,int*id,float*bc){
 for(int t=0;t<nf;t++){ float x[3],y[3]; for(int k=0;k<3;k++){x[k]=uv[2*f[3*t+k]]*S-.5f;y[k]=uv[2*f[3*t+k]+1]*S-.5f;}
  float A=(x[1]-x[0])*(y[2]-y[0])-(x[2]-x[0])*(y[1]-y[0]); if(fabsf(A)<1e-9f)continue;
  int x0=(int)ceilf(fminf(x[0],fminf(x[1],x[2]))-.5f),x1=(int)floorf(fmaxf(x[0],fmaxf(x[1],x[2]))+.5f),y0=(int)ceilf(fminf(y[0],fminf(y[1],y[2]))-.5f),y1=(int)floorf(fmaxf(y[0],fmaxf(y[1],y[2]))+.5f);
  if(x0<0)x0=0;if(y0<0)y0=0;if(x1>=S)x1=S-1;if(y1>=S)y1=S-1;
  for(int j=y0;j<=y1;j++)for(int i=x0;i<=x1;i++){ float a=((x[1]-i)*(y[2]-j)-(x[2]-i)*(y[1]-j))/A,b=((x[2]-i)*(y[0]-j)-(x[0]-i)*(y[2]-j))/A,c=1-a-b;
   float m=fminf(a,fminf(b,c)); if(m<-.06f)continue; int q=j*S+i; if(m<0&&id[q]>=0)continue; if(a<0)a=0;if(b<0)b=0;if(c<0)c=0; float s=a+b+c; id[q]=t;bc[2*q]=a/s;bc[2*q+1]=b/s; } } }
