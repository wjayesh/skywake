#include "WakeStream.hpp"
#include <cassert>
#include <cstdio>
#include <random>
#include <vector>

// Low-frequency room noise continues across the phrase and the following pause.
// Preserve phase across arbitrary capture boundaries, including after a restart.
int main(int argc, char **argv) {
    assert(argc > 2);

    for (const auto &setting : {levels[1], levels[3]}) {
        Detector model(argv[1], setting);
        int hits[3]={}, counts[3]={}, duplicates=0;
        for(int i=2;i<argc;i++) {
            auto wav=SherpaOnnxReadWave(argv[i]);
            assert(wav && wav->sample_rate==16000);
            std::string name=argv[i];
            int kind=name.find("-Hey Sky.wav")!=std::string::npos ? 0 :
                     name.find("-Hey Skydive.wav")!=std::string::npos ? 1 : 2;
            double power=0;
            for(int j=0;j<wav->num_samples;j++) power+=wav->samples[j]*wav->samples[j];
            assert(power>0);
            float level=.019f/std::sqrt(power/wav->num_samples);
            for(int offset : {1,9}) {
                int start=8000+offset*320;
                std::vector<float> samples(start+wav->num_samples+19200);
                for(int j=0;j<wav->num_samples;j++) samples[start+j]=level*wav->samples[j];
                std::mt19937 rng(17+offset);
                std::normal_distribution<float> noise(0,.00085);
                float slow=0;
                for(float &sample : samples) {
                    slow=.94f*slow+noise(rng);
                    sample+=slow+noise(rng);
                }
                WakeStream stream(model);
                int events=0;
                for(size_t j=0;j<samples.size();j+=237)
                    events+=stream.feed(samples.data()+j,std::min<size_t>(237,samples.size()-j));
                ++counts[kind];
                hits[kind]+=events>0;
                duplicates+=std::max(0,events-1);
            }
            SherpaOnnxFreeWave(wav);
        }
        printf("%s: Hey Sky %d/%d, Hey Skydive %d/%d, false activations %d/%d, duplicates %d\n",
               setting.name,hits[0],counts[0],hits[1],counts[1],hits[2],counts[2],duplicates);
        assert(!duplicates);
    }
}
