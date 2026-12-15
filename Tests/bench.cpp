#include "WakeStream.hpp"
#include <cstdio>
#include <ctime>
#include <random>
#include <vector>

// Replay identical one-minute inputs in ABBA order. Keep synthesis, file I/O,
// model construction and reporting outside the timed section.
int main(int argc, char **argv) {
    if (argc != 18) return 2;
    Detector baseline(argv[1], levels[0], 1, false);
    Detector current(argv[1]);
    std::mt19937 rng(123);
    for (int spacing : {3000,300,50}) {
        std::vector<float> audio(16000*60);
        for (auto &x : audio) x = (int(rng()%2001)-1000)*1e-6f;
        int clips = 0;
        for (int i=spacing==50 ? 0 : 100; i<3000; i+=spacing) {
            auto wav = SherpaOnnxReadWave(argv[2+clips%16]);
            if (!wav || wav->sample_rate != 16000) return 2;
            for (int j=0; j<wav->num_samples && i*320+j<(int)audio.size(); ++j)
                audio[i*320+j] += wav->samples[j];
            SherpaOnnxFreeWave(wav);
            ++clips;
        }
        for (int run=0; run<8; ++run) {
            bool gated = (run%4 == 1 || run%4 == 2);
            baseline.reset();
            WakeStream stream(current);
            int hits = 0;
            auto start = std::clock();
            for (int j=0; j<3000; ++j) {
                auto frame = audio.data()+j*320;
                hits += gated ? stream.feed(frame,320) : baseline.feed(frame,320);
            }
            double ms = (std::clock()-start)*1000./CLOCKS_PER_SEC;
            std::printf("%d %s %d %.2f\n",clips,gated?"skywake":"baseline",hits,ms);
        }
    }
}
