#pragma once

#include "driveon_world.h"
#include "core/templates/hash_map.h"
#include "scene/3d/physics/static_body_3d.h"
#include "scene/resources/3d/height_map_shape_3d.h"

// A window of shared soil samples, with one Jolt shape per active chunk.
class DriveOnMud3D : public StaticBody3D {
	GDCLASS(DriveOnMud3D, StaticBody3D);

	static constexpr int SPAN = 21; // 3 m, plus a shared border vertex
	static constexpr int MAX_CHUNKS = 63;
	static constexpr real_t GRID = 7;
	int NX = 0, NZ = 0, SIDE = 0, ROWS = 0, TILES = 0;
	uint64_t ALL_TILES = 0;
	Ref<HeightMapShape3D> tiles[MAX_CHUNKS];
	uint32_t owners[MAX_CHUNKS] = {};
	Vector<float> heights; // displacement, never absolute elevation
	Vector<float> base;
	Vector2i origin;
	Callable sampler;
	Ref<DriveOnGroundConfig> ground_config;
	void apply_ground_config();
	void detach_ground_config();
	void configure_samples(const PackedFloat32Array &p_heights, const PackedByteArray &p_materials, Vector2i p_lut_size, Vector2 p_world_size, Vector2i p_chunks, real_t p_water_level);
	// Native C++ LUT sampler (zero GDScript callbacks during chunk shifts).
	bool lut_valid = false;
	// Inputs are immutable until the outstanding job is joined. The worker
	// owns only the next ring of base samples, never live soil or Jolt nodes.
	struct TerrainRing {
		PackedFloat32Array lut_heights;
		PackedByteArray lut_materials;
		Vector2i lut_size;
		Vector2 lut_world_size;
		Vector2i center;
		int width = 0;
		int rows = 0;
		Vector<Vector2> samples;
		Vector2 sample_lut(real_t p_x, real_t p_z) const;
		static void prepare(void *p_data);
	} ring;
	int64_t ring_job = -1;
	void join_ring();
	void queue_ring();

	// Sparse persistent archive of modified 3 m chunks (untouched chunks cost 0 bytes).
	struct SavedChunk {
		Vector<float> bed;
		Vector<float> pack;
		Vector<float> water;
		Vector<uint8_t> wet;
		Vector<uint8_t> crust;
	};
	HashMap<uint64_t, SavedChunk> archive;
	uint64_t modified_tiles = 0;
	uint64_t erosion_tiles = 0;
	float rain_seconds = 0;
	bool erode_tracks(float p_seconds);
	static uint64_t chunk_key(int p_cx, int p_cz) {
		return (uint64_t(uint32_t(p_cx)) << 32) | uint32_t(p_cz);
	}
	void save_tile_to_archive(int p_tx, int p_tz);
	bool load_tile_from_archive(int p_tx, int p_tz);

	float pool_level = -10000;
	float ambient = 0.58f;
	bool fill_pool = true;
	int sampled = 0;
	int refreshed = 0;
	int restored = 0;
	struct Profile {
		float grip, wet_loss, drag, dry_sink, wet_sink, yield_rate, wash_rate;
	};
	Profile profiles[4] = {
		{0.61f, 0.23f, 0.034f, 0.064f, 0.20f, 1.0f, 0.036f},
		{0.43f, -0.08f, 0.062f, 0.155f, 0.10f, 1.24f, 0.064f},
		{0.33f, 0.10f, 0.047f, 0.19f, 0.23f, 1.55f, 0.018f},
		{0.79f, 0.19f, 0.023f, 0.017f, 0.076f, 0.68f, 0.012f},
	};
	Vector3 center() const { return Vector3(origin.x * 3, 0, origin.y * 3); }
	void shift(Vector2i p_origin, bool p_first);
	float storage(int i) const {
		if (climate[i].open_water) {
			return 0;
		}
		return CLAMP(MAX(0.0f, pool_level - base[i]) - heights[i] - 0.001f, 0.0f, base[i] < pool_level ? 0.18f : 0.064f);
	}
	Vector<float> packing; // negative is churned soil, positive is consolidated
	struct Cell {
		float wet = 0.58f;
		float water = 0;
		float crust = 0;
		uint8_t surface = 0;
		bool open_water = false;
	};
	Vector<Cell> climate;
	Vector<uint8_t> moisture_map;
	uint64_t weather_tiles = ALL_TILES;
	int weather_mode = -1;
	bool exchange(uint64_t p_active, float p_step);

	uint64_t dirty = 0;
	uint32_t revision = 0;
	real_t elapsed = 0;
	Vector<real_t> publish_scratch;
	void mark(int p_x, int p_z);
	void publish();

protected:
	static void _bind_methods();
	void _notification(int p_what);

public:
	void set_ground_config(const Ref<DriveOnGroundConfig> &p_config);
	Ref<DriveOnGroundConfig> get_ground_config() const { return ground_config; }
	DriveOnMud3D();
	~DriveOnMud3D() override;
	void configure_ground(Callable p_sampler, Vector2i p_chunks, real_t p_water_level);
	void configure_ground_lut(const PackedFloat32Array &p_heights, const PackedByteArray &p_materials, Vector2i p_lut_size, Vector2 p_world_size, Vector2i p_chunks, real_t p_water_level);
	bool stream_ground(Vector3 p_focus);
	void clear_archive();
	int get_archived_chunk_count() const { return archive.size(); }
	int get_restored_chunks() const { return restored; }
	Error save_tracks(const String &p_path);
	Error load_tracks(const String &p_path);
	Dictionary get_materials() const;
	void set_materials(const Dictionary &p_profiles);
	Vector3 get_window_center() const { return center(); }
	Vector2i get_grid_size() const { return Vector2i(SIDE, ROWS); }
	Vector<float> get_base_heights() const { return base; }
	Vector3i get_stream_stats() const { return Vector3i(TILES, sampled, refreshed); }
	void reset_soil();
	void set_soil_preset(int p_mode);
	bool advance_weather(real_t p_seconds, bool p_rain, real_t p_sun);
	bool has_open_water(Vector3 p_world) const;
	Vector3 soil_at(Vector3 p_world) const;
	Vector<uint8_t> get_moisture_map() const { return moisture_map; }
	int get_revision() const { return revision; }
	Vector<float> get_heights() const { return heights; }
	real_t get_rut_depth(Vector3 p_world) const;
	// Returns the available shear coefficient and rolling resistance.
	Vector2 press_tyre(Vector3 p_point, Vector3 p_heading, real_t p_width, real_t p_length, real_t p_load, real_t p_speed, real_t p_slip, real_t p_lateral, real_t p_dt, real_t p_radius);
};
