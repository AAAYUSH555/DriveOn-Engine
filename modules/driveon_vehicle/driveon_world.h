#pragma once

#include "core/io/resource.h"

// Metres, centred at the local origin. Only rigid yaw and translation are
// supported so that gravity, signed water depths and the heightfield agree.
class DriveOnGridResource : public Resource {
	GDCLASS(DriveOnGridResource, Resource);

protected:
	static void _bind_methods();
	Vector2i grid_size = Vector2i(2, 2);
	Vector2 world_size = Vector2(32, 32);
	Transform3D world_transform;
	int64_t sample_count() const { return int64_t(grid_size.x) * grid_size.y; }

public:
	void set_grid_size(Vector2i p_size);
	Vector2i get_grid_size() const { return grid_size; }
	void set_world_size(Vector2 p_span);
	Vector2 get_world_size() const { return world_size; }
	void set_world_transform(const Transform3D &p_transform);
	Transform3D get_world_transform() const { return world_transform; }
};

class DriveOnGroundConfig : public DriveOnGridResource {
	GDCLASS(DriveOnGroundConfig, DriveOnGridResource);

	static void _bind_methods();
	Vector2i active_chunks = Vector2i(5, 5);
	real_t pool_level = -10000;
	PackedFloat32Array heights;
	PackedByteArray materials;

public:
	DriveOnGroundConfig();
	void set_active_chunks(Vector2i p_chunks);
	Vector2i get_active_chunks() const { return active_chunks; }
	void set_pool_level(real_t p_level);
	real_t get_pool_level() const { return pool_level; }
	void set_heights(const PackedFloat32Array &p_values);
	PackedFloat32Array get_heights() const { return heights; }
	void set_materials(const PackedByteArray &p_values);
	PackedByteArray get_materials() const { return materials; }
	bool is_complete() const { return heights.size() == sample_count() && materials.size() == sample_count(); }
};

class DriveOnWaterField : public DriveOnGridResource {
	GDCLASS(DriveOnWaterField, DriveOnGridResource);

	static void _bind_methods();
	PackedVector4Array samples;

public:
	void set_samples(const PackedVector4Array &p_values);
	PackedVector4Array get_samples() const { return samples; }
	bool is_complete() const { return samples.size() == sample_count(); }
	Vector4 sample_water(Vector3 p_world) const;
};
