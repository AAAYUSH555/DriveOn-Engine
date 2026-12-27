#include "driveon_mud_3d.h"
#include "driveon_profile.h"

#include "core/object/class_db.h"

void DriveOnMud3D::_bind_methods() {
	ClassDB::bind_method(D_METHOD("configure_ground", "sampler", "chunks", "water_level"), &DriveOnMud3D::configure_ground);
	ClassDB::bind_method(D_METHOD("stream_ground", "focus"), &DriveOnMud3D::stream_ground);
	ClassDB::bind_method(D_METHOD("get_window_center"), &DriveOnMud3D::get_window_center);
	ClassDB::bind_method(D_METHOD("get_grid_size"), &DriveOnMud3D::get_grid_size);
	ClassDB::bind_method(D_METHOD("get_base_heights"), &DriveOnMud3D::get_base_heights);
	ClassDB::bind_method(D_METHOD("get_stream_stats"), &DriveOnMud3D::get_stream_stats);
	ClassDB::bind_method(D_METHOD("get_materials"), &DriveOnMud3D::get_materials);
	ClassDB::bind_method(D_METHOD("set_materials", "profiles"), &DriveOnMud3D::set_materials);
	ADD_PROPERTY(PropertyInfo(Variant::DICTIONARY, "surface_profiles"), "set_materials", "get_materials");
	ClassDB::bind_method(D_METHOD("set_soil_preset", "mode"), &DriveOnMud3D::set_soil_preset);
	ClassDB::bind_method(D_METHOD("advance_weather", "seconds", "rain", "sun"), &DriveOnMud3D::advance_weather);
	ClassDB::bind_method(D_METHOD("soil_at", "world_point"), &DriveOnMud3D::soil_at);
	ClassDB::bind_method(D_METHOD("get_moisture_map"), &DriveOnMud3D::get_moisture_map);
	ClassDB::bind_method(D_METHOD("reset_soil"), &DriveOnMud3D::reset_soil);
	ClassDB::bind_method(D_METHOD("get_revision"), &DriveOnMud3D::get_revision);
	ClassDB::bind_method(D_METHOD("get_heights"), &DriveOnMud3D::get_heights);
	ClassDB::bind_method(D_METHOD("get_rut_depth", "world_point"), &DriveOnMud3D::get_rut_depth);
}

namespace {
const char *const names[] = { "mud", "loose_sand", "snow", "dirt" };
}

Dictionary DriveOnMud3D::get_materials() const {
	Dictionary out;
	for (int k = 0; k < 4; ++k) {
		const Profile &s = profiles[k];
		Dictionary d;
		d["grip"] = s.grip;
		d["wet_loss"] = s.wet_loss;
		d["drag"] = s.drag;
		d["dry_sink"] = s.dry_sink;
		d["wet_sink"] = s.wet_sink;
		d["yield_rate"] = s.yield_rate;
		out[names[k]] = d;
	}
	return out;
}

void DriveOnMud3D::set_materials(const Dictionary &p_profiles) {
	for (int k = 0; k < 4; ++k) {
		const Variant entry = p_profiles.get(names[k], Variant());
		if (entry.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary d = entry;
		auto read = [&](const char *key, float fallback, float lo, float hi) {
			const float value = d.get(key, fallback);
			return Math::is_finite(value) ? CLAMP(value, lo, hi) : fallback;
		};
		Profile &s = profiles[k];
		s.grip = read("grip", s.grip, 0.1f, 1.6f);
		s.wet_loss = read("wet_loss", s.wet_loss, -0.4f, 0.8f);
		s.drag = read("drag", s.drag, 0.02f, 0.3f);
		s.dry_sink = read("dry_sink", s.dry_sink, 0, 0.4f);
		s.wet_sink = read("wet_sink", s.wet_sink, 0, 0.4f);
		s.yield_rate = read("yield_rate", s.yield_rate, 0, 4);
	}
}

DriveOnMud3D::DriveOnMud3D() {
	configure_ground(Callable(), Vector2i(3, 18), -10000);
}

void DriveOnMud3D::configure_ground(Callable p_sampler, Vector2i p_chunks, real_t p_water_level) {
	ERR_FAIL_COND(p_chunks.x < 1 || p_chunks.y < 1 || int64_t(p_chunks.x) * p_chunks.y > MAX_CHUNKS);
	ERR_FAIL_COND(!Math::is_finite(p_water_level));
	for (int t = 0; t < TILES; ++t) {
		remove_shape_owner(owners[t]);
		tiles[t].unref();
	}
	sampler = p_sampler;
	pool_level = p_water_level;
	ambient = 0.58f;
	fill_pool = true;
	NX = p_chunks.x;
	NZ = p_chunks.y;
	SIDE = NX * SPAN + 1;
	ROWS = NZ * SPAN + 1;
	TILES = NX * NZ;
	ALL_TILES = (uint64_t(1) << TILES) - 1;
	shift(Vector2i(), true);
}

bool DriveOnMud3D::stream_ground(Vector3 p_focus) {
	const Vector3 local = to_local(p_focus);
	const Vector2i target(Math::round(local.x / 3), Math::round(local.z / 3));
	if (target == origin) {
		return false;
	}
	shift(target, false);
	return true;
}

// One integer lattice for all chunks. Move the bounded working set only at
// chunk crossings. Retain exact tyre histories and Jolt owners in the overlap.
void DriveOnMud3D::shift(Vector2i p_origin, bool p_first) {
	const Vector2i delta = p_origin - origin;
	origin = p_origin;
	const int count = SIDE * ROWS;
	Vector<float> old_base, old_bed, old_pack;
	Vector<Cell> old_cells;
	old_base = base; base.clear();
	old_bed = heights; heights.clear();
	old_pack = packing; packing.clear();
	old_cells = climate; climate.clear();
	base.resize(count);
	heights.resize(count);
	packing.resize(count);
	climate.resize(count);
	moisture_map.resize(count * 4);
	float *ground = base.ptrw(), *bed = heights.ptrw(), *pack = packing.ptrw();
	Cell *cells = climate.ptrw();
	uint8_t *pixels = moisture_map.ptrw();
	sampled = 0;
	const bool procedural = sampler.is_valid();
	for (int z = 0; z < ROWS; ++z) {
		const int oz = z + delta.y * SPAN;
		for (int x = 0; x < SIDE; ++x) {
			const int ox = x + delta.x * SPAN;
			const int i = z * SIDE + x;
			Cell &c = cells[i];
			if (!p_first && ox >= 0 && ox < SIDE && oz >= 0 && oz < ROWS) {
				const int from = oz * SIDE + ox;
				ground[i] = old_base[from];
				bed[i] = old_bed[from];
				pack[i] = old_pack[from];
				c = old_cells[from];
			} else {
				Vector2 sample;
				if (procedural) {
					const Variant v = sampler.call((x + origin.x * SPAN - (SIDE - 1) * 0.5) / GRID,
							(z + origin.y * SPAN - (ROWS - 1) * 0.5) / GRID);
					sample = v.get_type() == Variant::VECTOR2 ? Vector2(v) : Vector2(real_t(v), 0);
					++sampled;
				}
				ground[i] = Math::is_finite(sample.x) ? sample.x : 0;
				bed[i] = pack[i] = 0;
				c = Cell();
				c.surface = uint8_t(CLAMP(sample.y, 0, 3));
				c.water = fill_pool ? storage(i) : 0;
				c.wet = c.water > 0 ? 1 : ambient;
			}
			pixels[4 * i] = uint8_t(c.wet * 255 + 0.5f);
			pixels[4 * i + 1] = uint8_t(MIN(255.0f, c.water * 1275 + 0.5f));
			pixels[4 * i + 2] = uint8_t(c.crust * 255 + 0.5f);
			pixels[4 * i + 3] = c.surface * 85;
		}
	}

	Ref<HeightMapShape3D> old_tiles[MAX_CHUNKS];
	uint32_t old_owners[MAX_CHUNKS];
	for (int t = 0; t < TILES; ++t) {
		old_tiles[t] = tiles[t];
		old_owners[t] = owners[t];
	}
	const uint64_t pending = dirty;
	dirty = 0;
	weather_tiles = ALL_TILES;
	refreshed = 0;
	for (int t = 0; t < TILES; ++t) {
		const int x = t % NX + delta.x, z = t / NX + delta.y;
		const int slot = ((z % NZ + NZ) % NZ) * NX + (x % NX + NX) % NX;
		const uint64_t bit = uint64_t(1) << t;
		if (p_first) {
			tiles[t].instantiate();
			tiles[t]->set_map_width(SPAN + 1);
			tiles[t]->set_map_depth(SPAN + 1);
			owners[t] = create_shape_owner(this);
			shape_owner_add_shape(owners[t], tiles[t]);
		} else {
			tiles[t] = old_tiles[slot];
			owners[t] = old_owners[slot];
			if (x >= 0 && x < NX && z >= 0 && z < NZ) {
				if (pending & (uint64_t(1) << slot)) {
					dirty |= bit;
				}
				continue;
			}
		}
		++refreshed;
		Transform3D local;
		local.basis.scale(Vector3(1, 1, 1) / GRID);
		local.origin = center() + Vector3(t % NX - (NX - 1) * 0.5, 0, t / NX - (NZ - 1) * 0.5) * 3;
		shape_owner_set_transform(owners[t], local);
		if (procedural || !p_first) {
			dirty |= bit;
		}
	}
	if (dirty) {
		publish();
	}
}

// Include both tiles sharing an edge and all four at a shared corner.
void DriveOnMud3D::mark(int p_x, int p_z) {
	if (!dirty) {
		set_physics_process_internal(true);
	}
	for (int z = (p_z - 1) / SPAN; z <= MIN(NZ - 1, p_z / SPAN); ++z) {
		for (int x = (p_x - 1) / SPAN; x <= MIN(NX - 1, p_x / SPAN); ++x) {
			const uint64_t bit = uint64_t(1) << (z * NX + x);
			dirty |= bit;
			weather_tiles |= bit | (bit >> NX) | ((bit << NX) & ALL_TILES);
			if (x > 0) {
				weather_tiles |= bit >> 1;
			}
			if (x + 1 < NX) {
				weather_tiles |= bit << 1;
			}
		}
	}
}

void DriveOnMud3D::reset_soil() {
	heights.fill(0);
	packing.fill(0);
	dirty = weather_tiles = ALL_TILES;
	for (int i = 0; i < SIDE * ROWS; ++i) {
		climate.write[i].water = fill_pool ? storage(i) : 0;
		climate.write[i].crust = 0;
		moisture_map.write[4 * i + 1] = uint8_t(climate[i].water * 1275 + 0.5f);
		moisture_map.write[4 * i + 2] = 0;
	}
	set_physics_process_internal(true);
	elapsed = 1;
}

void DriveOnMud3D::_notification(int p_what) {
	if (p_what == NOTIFICATION_INTERNAL_PHYSICS_PROCESS && dirty) {
		elapsed += get_physics_process_delta_time();
		if (elapsed >= 1.0 / 30.0 - 0.000001) {
			publish();
		}
	}
}

// Never replace collision shapes inside the rigid-body callback. A dirty tile
// updates at most once per batch regardless of how many tyres touched it.
void DriveOnMud3D::publish() {
	DriveOnProfile::Timer timer(DriveOnProfile::PUBLISH);
	for (int t = 0; t < TILES; ++t) {
		if (!(dirty & (uint64_t(1) << t))) {
			continue;
		}
		Vector<real_t> samples;
		samples.resize((SPAN + 1) * (SPAN + 1));
		real_t *dst = samples.ptrw();
		const float *src = heights.ptr() + (t / NX) * SPAN * SIDE + (t % NX) * SPAN;
		const float *terrain = base.ptr() + (src - heights.ptr());
		for (int z = 0; z <= SPAN; ++z) {
			for (int x = 0; x <= SPAN; ++x) {
				*dst++ = (src[z * SIDE + x] + terrain[z * SIDE + x]) * GRID;
			}
		}
		tiles[t]->set_map_data(samples);
		if (DriveOnProfile::active) {
			DriveOnProfile::active->tiles++;
		}
	}
	dirty = 0;
	elapsed = 0;
	++revision;
	set_physics_process_internal(false);
}

real_t DriveOnMud3D::get_rut_depth(Vector3 p_world) const {
	const Vector3 p = to_local(p_world) - center();
	const real_t x = p.x * GRID + (SIDE - 1) * 0.5;
	const real_t z = p.z * GRID + (ROWS - 1) * 0.5;
	if (x < 0 || z < 0 || x >= SIDE - 1 || z >= ROWS - 1) {
		return 0;
	}
	const int i = int(z) * SIDE + int(x);
	const real_t fx = x - int(x);
	const real_t fz = z - int(z);
	// Interpolate on the same pair of triangles as the collision shape.
	if (fx + fz <= 1) {
		return MAX(0, -(heights[i] * (1 - fx - fz) + heights[i + 1] * fx + heights[i + SIDE] * fz));
	}
	return MAX(0, -(heights[i + SIDE + 1] * (fx + fz - 1) + heights[i + 1] * (1 - fz) + heights[i + SIDE] * (1 - fx)));
}

Vector2 DriveOnMud3D::press_tyre(Vector3 p_point, Vector3 p_heading, real_t p_width, real_t p_length, real_t p_load, real_t p_speed, real_t p_slip, real_t p_lateral, real_t p_dt, real_t p_radius) {
	DriveOnProfile::Timer timer(DriveOnProfile::STAMP);
	const Vector3 p = to_local(p_point) - center();
	const Vector3 axis = get_global_transform().basis.xform_inv(p_heading);
	const Vector2 forward = Vector2(axis.x, axis.z).normalized();
	const real_t x = p.x * GRID + (SIDE - 1) * 0.5;
	const real_t z = p.z * GRID + (ROWS - 1) * 0.5;
	const real_t depth = get_rut_depth(p_point);
	// Stored shear history changes the next tyre's bearing strength.
	const int nearest = CLAMP(int(z + 0.5), 0, ROWS - 1) * SIDE + CLAMP(int(x + 0.5), 0, SIDE - 1);
	const Cell *cells = climate.ptrw();
	const Cell &contact = cells[nearest];
	const Profile &soil = profiles[contact.surface];
	const real_t wet = contact.wet;
	const real_t firm = packing[nearest] * (1 - contact.crust) + contact.crust;
	const real_t pool = MIN(1.0f, contact.water / 0.045f);
	const real_t shear = MIN(1, Math::sqrt(p_slip * p_slip + p_lateral * p_lateral) / 6);
	const real_t grip = CLAMP(soil.grip - wet * soil.wet_loss - shear * 0.095 - depth * 0.44 + firm * 0.085 - pool * 0.048, 0.10, soil.grip + 0.15);
	const real_t resistance = soil.drag + wet * 0.028 + 0.36 * depth - 0.018 * firm + pool * 0.026;
	const Vector2 response(grip, resistance);
	if (p_load < 10 || forward.is_zero_approx() || p_width <= 0) {
		return response;
	}

	// A rolling contact sweeps a narrow bow wave and two side lobes.
	// Transfer column depth between equal-area cells. Never discard excess
	// at the edge, on a high bank, or when the receiver is already full.
	const real_t travel = Math::abs(p_speed);
	if (p_dt > 0 && travel > 0.05 && contact.water > 0.0001f) {
		const Vector2 along = p_speed < 0 ? -forward : forward;
		const Vector2 side(-along.y, along.x);
		const int cx = nearest % SIDE, cz = nearest / SIDE;
		const float swept = MIN(0.75, travel * p_dt * GRID) * MIN(1.0, p_load / 1600.0);
		Cell *fluid = climate.ptrw();
		uint8_t *map = moisture_map.ptrw();
		const float budget = fluid[nearest].water * swept;
		auto wake_cell = [&](int col, int row) {
			const int tile = MIN(NZ - 1, row / SPAN) * NX + MIN(NX - 1, col / SPAN);
			weather_tiles |= uint64_t(1) << tile;
			const int index = row * SIDE + col;
			map[4 * index + 1] = uint8_t(MIN(255.0f, fluid[index].water * 1275 + 0.5f));
		};
		for (int flank = -1; flank <= 1; ++flank) {
			const Vector2 dir = flank == 0 ? along : (side * flank + along * 0.35).normalized();
			const int tx = cx + int(Math::round(dir.x * 1.45));
			const int tz = cz + int(Math::round(dir.y * 1.45));
			if (tx < 0 || tz < 0 || tx >= SIDE || tz >= ROWS) {
				continue;
			}
			const int target = tz * SIDE + tx;
			const float rise = base[target] + heights[target] - base[nearest] - heights[nearest];
			if (rise > fluid[nearest].water + MIN(0.12, travel * travel / 19.62)) {
				continue;
			}
			const float moved = MIN(budget * (flank == 0 ? 0.36f : 0.32f), 0.20f - fluid[target].water);
			if (moved > 0) {
				fluid[nearest].water -= moved;
				fluid[target].water += moved;
				wake_cell(tx, tz);
				wake_cell(cx, cz);
			}
		}
	}

	// Smooth the actual footprint over the coarse grid. Normalise pressure
	// against the reference tyre's 0.064 square metre loaded rectangle.
	const real_t area = MAX(0.015, p_width * p_length);
	const real_t pressure = CLAMP(p_load / 4400 * (0.064 / area), 0, 2.5);
	if (p_dt <= 0) {
		// Distant tyres read existing ruts but do not stamp them. Approximate
		// compaction work as load times lost height per tyre diameter. The
		// fraction is fitted to the original rolling pass.
		const real_t potential = MIN(MAX(soil.dry_sink, soil.wet_sink), (soil.dry_sink + (soil.wet_sink - soil.dry_sink) * wet) * Math::sqrt(pressure));
		const real_t lost = 0.37 * MAX(0, potential - depth) * (1 - contact.crust);
		return Vector2(grip, resistance + MIN(0.2, lost / (2 * p_radius)));
	}
	const real_t motion = MIN(1, Math::abs(p_speed) * 0.75 + shear * 2);
	const real_t demand = MIN(1, (0.40 + 0.60 * motion) * Math::sqrt(pressure));
	const real_t rate = (2.25 + 0.25 * MIN(Math::abs(p_speed), 12) + 5.5 * shear) * p_dt * MIN(1.55, pressure);
	const real_t width = 0.50 * p_width + 0.10;
	const real_t reach = 0.50 * p_length + 0.17 + MIN(0.12, Math::abs(p_speed) * p_dt * 0.5);
	// Bound work to the rotated ellipse rather than scanning a fixed square.
	const int rx = int(Math::ceil((Math::abs(forward.x) * reach + Math::abs(forward.y) * width) * GRID));
	const int rz = int(Math::ceil((Math::abs(forward.y) * reach + Math::abs(forward.x) * width) * GRID));
	const int x0 = MAX(1, int(x) - rx);
	const int x1 = MIN(SIDE - 2, int(x) + rx);
	const int z0 = MAX(1, int(z) - rz);
	const int z1 = MIN(ROWS - 2, int(z) + rz);
	const int bx = int(Math::round(forward.y * width * 1.52 * GRID));
	const int bz = -int(Math::round(forward.x * width * 1.52 * GRID));
	float *memory = packing.ptrw();
	float *bed = heights.ptrw();
	for (int row = z0; row <= z1; ++row) {
		for (int col = x0; col <= x1; ++col) {
			const Vector2 d = Vector2(col - x, row - z) / GRID;
			const real_t across = d.cross(forward) / width;
			const real_t along = d.dot(forward) / reach;
			const real_t weight = 1 - across * across - along * along;
			if (weight <= 0) {
				continue;
			}
			const int index = row * SIDE + col;
			const real_t edge = MIN(1, 0.35 * MIN(MIN(col, SIDE - 1 - col), MIN(row, ROWS - 1 - row)));
			// Rolling packs the rut floor. Spinning and lateral scrubbing
			// remould it. Standing still cannot polish the track indefinitely.
			const real_t work = p_dt * MIN(1.5, pressure) * weight;
			const real_t rolling = MIN(12, Math::abs(p_speed)) * (1 - shear) * 0.68;
			const Cell &cell = cells[index];
			const real_t softness = 1 - cell.crust;
			const real_t churn = shear * (1 + 8 * cell.wet) * softness;
			const Profile &s = profiles[cell.surface];
			const real_t limit = (s.dry_sink + (s.wet_sink - s.dry_sink) * cell.wet) * demand;
			const real_t old = memory[index];
			memory[index] = CLAMP(old + softness * work * (rolling * (1 - old) - churn * (1 + old)), -1, 1);
			const real_t floor_depth = MIN(MAX(s.dry_sink, s.wet_sink), limit * (1 - 0.16 * old));
			const real_t push = MIN(0.010, MIN(1, s.yield_rate * rate * weight * softness * (0.65 + 0.65 * cell.wet)) * (floor_depth * edge + bed[index]));
			if (push < 0.00001) {
				continue;
			}
			bed[index] -= push;
			mark(col, row);
			// Compact most of the volume. Move a smaller fraction to each
			// shoulder, never filling an existing deep track with loose spoil.
			for (int side = -1; side <= 1; side += 2) {
				const int sx = col + side * bx;
				const int sz = row + side * bz;
				if (sx > 0 && sx < SIDE - 1 && sz > 0 && sz < ROWS - 1) {
					float &h = bed[sz * SIDE + sx];
					if (h >= 0 && h < 0.045f) {
						mark(sx, sz);
						h = MIN(0.045, h + push * (0.15 + 0.12 * shear));
					}
				}
			}
		}
	}
	return response;
}

// The contact grid owns all three histories. Water is measured in metres.
// The RGBA8 mirror is for the lab surface only (R saturation, G 0..200 mm, B crust, A surface).
void DriveOnMud3D::set_soil_preset(int p_mode) {
	ERR_FAIL_INDEX(p_mode, 3);
	weather_tiles = ALL_TILES;
	weather_mode = -1;
	ambient = p_mode == 1 ? 1.0f : (p_mode == 2 ? 0.04f : 0.18f);
	fill_pool = p_mode == 1;
	Cell *cells = climate.ptrw();
	uint8_t *pixels = moisture_map.ptrw();
	const float *bed = heights.ptr();
	for (int i = 0; i < SIDE * ROWS; ++i) {
		Cell &c = cells[i];
		c.wet = ambient;
		c.water = p_mode == 1 ? storage(i) : 0.0f;
		c.crust = p_mode == 2 && bed[i] < -0.001f ? 1.0f : 0.0f;
		pixels[4 * i] = uint8_t(c.wet * 255 + 0.5f);
		pixels[4 * i + 1] = uint8_t(c.water * (255 / 0.2f) + 0.5f);
		pixels[4 * i + 2] = uint8_t(c.crust * 255 + 0.5f);
	}
}

Vector3 DriveOnMud3D::soil_at(Vector3 p_world) const {
	const Vector3 p = to_local(p_world) - center();
	const int x = int(Math::round(p.x * GRID + (SIDE - 1) * 0.5));
	const int z = int(Math::round(p.z * GRID + (ROWS - 1) * 0.5));
	if (x < 0 || x >= SIDE || z < 0 || z >= ROWS) {
		return Vector3();
	}
	const Cell &c = climate[z * SIDE + x];
	return Vector3(c.wet, c.water, c.crust);
}

bool DriveOnMud3D::advance_weather(real_t p_seconds, bool p_rain, real_t p_sun) {
	if (!(p_seconds > 0) || !Math::is_finite(p_seconds) || !Math::is_finite(p_sun)) {
		return false;
	}
	const int mode = p_rain ? 1 : (p_sun > 0 ? 0 : 2);
	if (weather_mode != mode) {
		weather_tiles = ALL_TILES;
		weather_mode = mode;
	}
	const float dt = MIN(p_seconds, 4.0);
	const float heat = CLAMP(p_sun, 0, 1);
	ambient = CLAMP(ambient + dt * (p_rain ? 0.105f : -heat * 0.032f), 0.04f, 1.0f);
	if (p_rain && ambient > 0.55f) {
		fill_pool = true;
	} else if (!p_rain && heat > 0 && ambient <= 0.04f) {
		fill_pool = false;
	}
	if (!weather_tiles) {
		return false;
	}
	const float *bed = heights.ptr();
	const float *packed = packing.ptr();
	Cell *cells = climate.ptrw();
	uint8_t *pixels = moisture_map.ptrw();
	bool changed = false;
	uint64_t flow = 0;
	// Partition shared border samples between tiles, so they never receive
	// rain twice. No collider or geometry publication on a weather update.
	for (int t = 0; t < TILES; ++t) {
		const uint64_t bit = uint64_t(1) << t;
		if (!(weather_tiles & bit)) {
			continue;
		}
		const int sx = (t % NX) * SPAN;
		const int sz = (t / NX) * SPAN;
		const int ex = sx + SPAN + (t % NX == NX - 1);
		const int ez = sz + SPAN + (t / NX == NZ - 1);
		bool unsettled = false;
		for (int z = sz; z < ez; ++z) {
			for (int i = z * SIDE + sx; i < z * SIDE + ex; ++i) {
				Cell &c = cells[i];
				const float old_water = c.water;
				const float old_crust = c.crust;
				const float old_wet = c.wet;
				const float cap = storage(i);
				if (p_rain) {
					// Ruts retain runoff. Packed soil absorbs rain more slowly.
					c.wet = MIN(1.0f, old_wet + dt * (0.105f - 0.035f * packed[i] + cap));
					if (c.wet > 0.55f && old_water < cap) {
						c.water = MIN(cap, old_water + dt * (0.004f + 0.012f * c.wet));
					}
					c.crust = MAX(0.0f, c.crust - dt * 0.22f * c.wet);
					unsettled |= c.wet < 1 || c.water < cap || c.crust > 0;
				} else if (heat > 0) {
					const float sun_time = dt * heat;
					c.water = MAX(0.0f, old_water - sun_time * 0.0028f);
					// Standing water buffers evaporation. A rut hardens as
					// the film recedes, without refilling the collision bed.
					const float evaporation = c.water > 0 ? 0.003f : 0.032f / (1.0f + 3.0f * cap);
					c.wet = MAX(0.04f, old_wet - sun_time * evaporation);
					if (bed[i] < -0.001f && c.wet < 0.38f && c.water == 0) {
						c.crust = MIN(1.0f, c.crust + sun_time * (0.38f - c.wet) * 0.72f);
					}
					unsettled |= c.water > 0 || c.wet > 0.04f || (bed[i] < -0.001f && c.crust < 1);
				}
				if (c.water > 0) {
					flow |= bit;
				}
				if (c.wet != old_wet || c.water != old_water || old_crust != c.crust) {
					pixels[4 * i] = uint8_t(c.wet * 255 + 0.5f);
					pixels[4 * i + 1] = uint8_t(c.water * (255 / 0.2f) + 0.5f);
					pixels[4 * i + 2] = uint8_t(c.crust * 255 + 0.5f);
					changed = true;
				}
			}
		}
		if (!unsettled) {
			weather_tiles &= ~bit;
		}
	}
	return (flow && exchange(flow, dt)) || changed;
}

// Process each shared face once. In-place, bounded pair transfers cannot
// invert a head difference, create water, or drain across a dry berm.
bool DriveOnMud3D::exchange(uint64_t p_active, float p_step) {
	Cell *cells = climate.ptrw();
	const float *bed = heights.ptr();
	uint8_t *pixels = moisture_map.ptrw();
	const float rate = MIN(0.42f, 1.6f * p_step);
	uint64_t wake = 0;
	auto face = [&](int a, int b, uint64_t owners) {
		float &wa = cells[a].water;
		float &wb = cells[b].water;
		if (wa + wb <= 0) {
			return;
		}
		const float head = (base[a] + bed[a] + wa) - (base[b] + bed[b] + wb);
		if (Math::abs(head) < 0.00012f) {
			return;
		}
		const float transfer = CLAMP(head * rate, -wb, wa);
		if (transfer == 0) {
			return;
		}
		wa -= transfer;
		wb += transfer;
		pixels[4 * a + 1] = uint8_t(MIN(255.0f, wa * 1275 + 0.5f));
		pixels[4 * b + 1] = uint8_t(MIN(255.0f, wb * 1275 + 0.5f));
		wake |= owners;
	};
	for (int t = 0; t < TILES; ++t) {
		const uint64_t bit = uint64_t(1) << t;
		if (!(p_active & bit)) {
			continue;
		}
		const int sx = t % NX * SPAN;
		const int sz = t / NX * SPAN;
		const int ex = sx + SPAN + (t % NX == NX - 1);
		const int ez = sz + SPAN + (t / NX == NZ - 1);
		for (int z = sz; z < ez; ++z) {
			for (int x = sx; x < ex; ++x) {
				const int i = z * SIDE + x;
				if (x + 1 < SIDE) {
					face(i, i + 1, x + 1 == ex ? bit | (bit << 1) : bit);
				}
				if (z + 1 < ROWS) {
					face(i, i + SIDE, z + 1 == ez ? bit | (bit << NX) : bit);
				}
				// West and north faces without an active neighbour.
				if (x == sx && sx && !(p_active & (bit >> 1))) {
					face(i - 1, i, bit | (bit >> 1));
				}
				if (z == sz && sz && !(p_active & (bit >> NX))) {
					face(i - SIDE, i, bit | (bit >> NX));
				}
			}
		}
	}
	weather_tiles |= wake;
	return wake != 0;
}
