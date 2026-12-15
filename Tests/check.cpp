#include "WakeStream.hpp"
#include <cstdio>
#include <random>
#include <vector>
#include <string>
#include <iostream>
#include <ctime>

int main(int argc, char **argv) {
    if (argc < 3) return 2;
    Detector baseline(argv[1], levels[0], 1, false);
    Detector current(argv[1]);
    for (int i=2; i<argc; ++i) {
        auto wav = SherpaOnnxReadWave(argv[i]);
        if (!wav || wav->sample_rate != 16000 || wav->num_samples < 3000) return 2;
        for (int mode=0; mode<3; ++mode) {
            int offset = 8000 + 1673*mode;
            std::vector<float> audio(offset + wav->num_samples + 19200);
            std::copy_n(wav->samples, wav->num_samples, audio.begin()+offset);
            int end = offset + wav->num_samples;
            while (end > offset && std::abs(audio[end-1]) < .005) --end;
            if (mode == 1) {
                std::mt19937 rng(42);
                std::normal_distribution<float> noise(0,.00045);
                for (int j=(int)audio.size()-1;j>=0;--j) {
                    float echo = j>1600 ? .35f*audio[j-500]+.18f*audio[j-1600] : 0;
                    audio[j] = .08f*(audio[j]+echo)+noise(rng);
                }
            }
            if (mode == 2) for (auto &v:audio) v *= .03f;
            baseline.reset();
            WakeStream stream(current);
            int a=-9999,b=-9999,duplicates=0;
            for(int j=0; j+320<=(int)audio.size();j+=320) {
                auto x = audio.data()+j;
                int delay = (j+320-end)/16;
                if (baseline.feed(x,320) && a==-9999) a=delay;
                bool hit = stream.feed(x,117);
                if (stream.feed(x+117,203) || hit) {
                    if (b==-9999) b=delay; else ++duplicates;
                }
            }
            std::cout << mode << " " << a << " " << b << " " << duplicates << " " << argv[i] << std::endl;
        }
        SherpaOnnxFreeWave(wav);
    }
}
