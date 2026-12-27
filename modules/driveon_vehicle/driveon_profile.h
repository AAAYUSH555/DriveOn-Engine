#pragma once

#include "core/io/file_access.h"
#include "core/templates/local_vector.h"
#include "core/os/os.h"

// Opt-in bench capture. Collect on the main physics thread, never do file
// I/O or sort samples inside the measured loop. Times are inclusive usec.
namespace DriveOnProfile {
enum Kind { TYRES, STAMP, PUBLISH, JOLT, KINDS };
struct Tick {
	uint64_t frame = 0;
	uint64_t total = 0;
	uint64_t us[KINDS] = {};
	int tiers[3] = {};
	int tiles = 0;
	int rays = 0;
};
inline thread_local Tick *active = nullptr;
inline LocalVector<Tick> ticks;
inline String output;
inline bool configured = false;

inline void begin(uint64_t p_frame) {
	if (!configured) {
		configured = true;
		output = OS::get_singleton()->get_environment("DRIVEON_PROFILE");
		if (!output.is_empty()) {
			ticks.reserve(32768);
		}
	}
	if (!output.is_empty() && ticks.size() < 32768) {
		ticks.push_back(Tick());
		active = &ticks[ticks.size() - 1];
		active->frame = p_frame;
	}
}

struct Timer {
	Tick *tick = active;
	uint64_t start = 0;
	Kind kind;
	explicit Timer(Kind p_kind) : kind(p_kind) {
		if (tick) {
			start = OS::get_singleton()->get_ticks_usec();
		}
	}
	~Timer() {
		if (tick) {
			tick->us[kind] += OS::get_singleton()->get_ticks_usec() - start;
		}
	}
};

inline void end(uint64_t p_start) {
	if (active) {
		active->total = OS::get_singleton()->get_ticks_usec() - p_start;
		active = nullptr;
	}
}

inline void save() {
	active = nullptr;
	if (!ticks.is_empty()) {
		Ref<FileAccess> file = FileAccess::open(output, FileAccess::WRITE);
		if (file.is_valid()) {
			file->store_line("tick,total_us,tyres_us,stamp_us,publish_us,jolt_us,full,mid,far,tiles,rays");
			for (const Tick &t : ticks) {
				if (!t.total) {
					continue;
				}
				// press_tyre is nested within the solver; remove it once.
				file->store_line(itos(t.frame) + "," + itos(t.total) + "," + itos(t.us[TYRES] - t.us[STAMP]) + "," + itos(t.us[STAMP]) + "," + itos(t.us[PUBLISH]) + "," + itos(t.us[JOLT]) + "," + itos(t.tiers[0]) + "," + itos(t.tiers[1]) + "," + itos(t.tiers[2]) + "," + itos(t.tiles) + "," + itos(t.rays));
			}
		} else {
			ERR_PRINT("Could not write DRIVEON_PROFILE.");
		}
		ticks.clear();
		ticks = LocalVector<Tick>();
	}
	output = String();
	configured = false;
}
} // namespace DriveOnProfile
