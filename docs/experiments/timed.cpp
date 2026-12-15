#include "Detector.hpp"
#include <cstdio>
#include <ctime>
#include <vector>
#include <random>
#include <fstream>
using namespace std;
int main(int argc,char**argv){
 Detector d(".",words[1]);
 mt19937 rng(123);
 for(int stride:{3000,300,0}){
 vector<float> a(16000*60);
 for(auto& x:a)x=(int(rng()%2001)-1000)*1e-6f;
 for(int j=0;j<(stride?16:60);j++){
 ifstream f(argv[1+j%16],ios::binary);
 int i=(stride?j*stride+100:j*50)*320;
 short v;
 while(f.read((char*)&v,2)&&i<a.size()) a[i++]+=v/32768.f;
 }
 for(int r=0;r<8;r++){
 bool gated=(r%4==1||r%4==2);
 d.reset();
 int end=-1,hits=0,frames=0;
 double t=clock();
 for(int i=0;i<3000;i++){
 auto x=a.data()+i*320;
 if(gated){
 float e=0;for(int k=0;k<320;k++)e+=x[k]*x[k];
 if(e>320*0.003f*0.003f){
 if(i>end){d.reset();int n=min(i,12+(i-12)%16)*320;d.feed(x-n,n);}
 end=i+48;
 }
 if(i>end)continue;
 }
 frames++;
 if(d.feed(x,320)){hits++;}
 }
 printf("stride=%d gated=%d frames=%d hits=%d cpu_ms=%.2f\n",stride,gated,frames,hits,(clock()-t)*1000./CLOCKS_PER_SEC);fflush(stdout);
 }
 }
}
