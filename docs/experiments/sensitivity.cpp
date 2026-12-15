#include "Detector.hpp"
#include <vector>
#include <fstream>
#include <cstdio>
using namespace std;
int main(int argc,char**argv){
for(int level:{0,2}){
Detector d(".",words[1],levels[level]);
for(float gain:{1.f,.03f,.01f}){
for(float threshold:{0.f,.003f,.001f}){
printf("level=%d gain=%g threshold=%g ",level,gain,threshold);
for(int j=1;j<argc;j++){
 vector<float>a(48000);int i=16000;short v;
 ifstream f(argv[j],ios::binary);while(f.read((char*)&v,2)&&i<a.size())a[i++]=gain*v/32768.f;
 d.reset();bool hit=false;int end=-1;
 for(int k=0;k<150;k++){
 auto x=a.data()+320*k;float e=0;for(int z=0;z<320;z++)e+=x[z]*x[z];
 if(e>=320*threshold*threshold){
 if(k>end){int n=(k<12?k:12+(k-12)%16)*320;if(n) d.feed(x-n,n);}
 end=k+48;
 }
 if(k<=end)hit|=d.feed(x,320);
 }
 printf("%d",hit);if(j%4==0)printf(" ");
}
puts("");fflush(stdout);
}
}
}
}
