#pragma once
#include "c-api.h"
#include <string>
#include <stdexcept>

#include <cstring>

// Competing paths let the decoder reject common near matches.
inline constexpr char prefix[] =
    "▁HE Y ▁S K Y\n▁HE Y ▁S K Y E\n"
    "▁HE Y ▁S CO T T @ignore\n▁HE Y ▁S K Y PE @ignore\n▁HE Y ▁GU Y S @ignore\n";
inline constexpr char alternatives[] =
    "▁HI ▁S K Y @ignore\n▁HE Y ▁S K Y P @ignore\n▁HE Y ▁S K Y D IVE\n▁HE Y ▁S K Y ▁DI VE\n";

struct Tuning {
    const char *name;
    float score, threshold;
    bool filterRoom = false;
    int trailingBlanks = 2;
};
inline constexpr Tuning levels[] = {
    {"Balanced", 1.2f, .12f},
    {"More sensitive", 1.45f, .07f},
    {"Fewer false triggers", .8f, .29f},
    {"Room", 1.9f, .04f, true, 4}
};

// One detector per audio callback queue.
class Detector {
    const SherpaOnnxKeywordSpotter *model = nullptr;
    const SherpaOnnxOnlineStream *stream = nullptr;
public:
    const bool filterRoom;
    explicit Detector(std::string dir, Tuning tuning = levels[0], int blanks = -1, bool full = true)
        : filterRoom(tuning.filterRoom) {
        auto enc = dir + "/encoder.onnx", dec = dir + "/decoder.onnx";
        auto join = dir + "/joiner.onnx", tokens = dir + "/tokens.txt";
        SherpaOnnxKeywordSpotterConfig c{};
        c.feat_config.sample_rate = 16000;
        c.feat_config.feature_dim = 80;
        c.model_config.transducer.encoder = enc.c_str();
        c.model_config.transducer.decoder = dec.c_str();
        c.model_config.transducer.joiner = join.c_str();
        c.model_config.tokens = tokens.c_str();
        c.model_config.num_threads = 1;
        c.model_config.provider = "cpu";
        const auto tokensForWake = std::string(prefix) + (full ? alternatives : "");
        c.keywords_buf = tokensForWake.c_str();
        c.keywords_buf_size = (int)tokensForWake.size();
        c.max_active_paths = 4;
        c.num_trailing_blanks = blanks < 0 ? tuning.trailingBlanks : blanks;
        c.keywords_score = tuning.score;
        c.keywords_threshold = tuning.threshold;
        model = SherpaOnnxCreateKeywordSpotter(&c);
        if (!model) throw std::runtime_error("Could not load the wake word model");
        stream = SherpaOnnxCreateKeywordStream(model);
        if (!stream) {
            SherpaOnnxDestroyKeywordSpotter(model);
            throw std::runtime_error("Could not initialize the audio stream");
        }
    }
    Detector(const Detector &) = delete;
    Detector &operator=(const Detector &) = delete;
    ~Detector() {
        if (stream) SherpaOnnxDestroyOnlineStream(stream);
        SherpaOnnxDestroyKeywordSpotter(model);
    }
    void clear() {
        if (stream) SherpaOnnxDestroyOnlineStream(stream);
        stream = nullptr;
    }
    void reset() {
        auto fresh = SherpaOnnxCreateKeywordStream(model);
        if (!fresh) throw std::runtime_error("Could not create fresh stream");
        if (stream) SherpaOnnxDestroyOnlineStream(stream);
        stream = fresh;
    }
    bool feed(const float *samples, int count, int rate = 16000) {
        SherpaOnnxOnlineStreamAcceptWaveform(stream, rate, samples, count);
        bool hit = false;
        while (SherpaOnnxIsKeywordStreamReady(model, stream)) {
            SherpaOnnxDecodeKeywordStream(model, stream);
            auto result = SherpaOnnxGetKeywordResult(model, stream);
            if (!result) continue;
            if (result->keyword && *result->keyword) {
                if (std::strcmp(result->keyword, "ignore") != 0) hit = true;
                SherpaOnnxResetKeywordStream(model, stream);
            }
            SherpaOnnxDestroyKeywordResult(result);
        }
        return hit;
    }
};
