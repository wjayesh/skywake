#pragma once

enum class MicState { idle, active, unknown };

// Reject delayed callbacks after a stall or device change. A queued event
// belongs only to the capture session that actually heard the wake word.
struct Activation {
    double detectedAt;
    bool eligible(double now, double lastBuffer, bool sameSession, bool suspended,
                  bool healthy, bool authorized, bool chatRunning, MicState skydive) const {
        return skydive == MicState::idle && sameSession && !suspended && healthy && authorized && chatRunning &&
               now >= detectedAt && now - detectedAt < 1.5 &&
               lastBuffer > 0 && now - lastBuffer < 1.0;
    }
};

// Sleep longer when armed. While waiting for Skydive to release the mic,
// the only transition signal may be a changed Accessibility menu label.
inline double recoverySeconds(bool waiting, bool capturing, double lastBuffer,
                              double now, double started) {
    if (waiting) return .5;
    if (capturing && !lastBuffer) return now-started < 1 ? .2 : 1;
    return 5;
}
