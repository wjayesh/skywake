#include "WakeStream.hpp"
#include <vector>
#include <cassert>
#include <cstdio>

// The app retains one model but destroys the stream on every handoff.
// Leave a partial frame at teardown, then start with a new callback size.
int main(int argc, char **argv) {
    if (argc != 4) return 2;
    for (const auto &setting : {levels[0], levels[3]}) {
        Detector model(argv[1], setting);
        for (int n=0; n<12; ++n) {
            auto wav = SherpaOnnxReadWave(argv[2+n%2]);
            if (!wav || wav->sample_rate!=16000) return 2;
            std::vector<float> samples(8000+wav->num_samples+19200);
            std::copy_n(wav->samples,wav->num_samples,samples.begin()+8000);
            SherpaOnnxFreeWave(wav);
            WakeStream stream(model);
            int hits = 0;
            int block = 113 + n*19;
            for (int j=0; j<(int)samples.size(); j+=block) {
                bool hit = stream.feed(samples.data()+j, std::min(block,(int)samples.size()-j));
                if (j+block <= 8000) assert(!hit);
                hits += hit;
            }
            assert(hits==1);
        }
        printf("%s: 12 alternating wake and teardown cycles passed.\n",setting.name);
    }
}
