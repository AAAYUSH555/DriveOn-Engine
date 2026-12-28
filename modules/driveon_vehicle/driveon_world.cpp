#include "driveon_world.h"

#include "core/object/class_db.h"

void DriveOnGridResource::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_grid_size", "value"), &DriveOnGridResource::set_grid_size);
	ClassDB::bind_method(D_METHOD("get_grid_size"), &DriveOnGridResource::get_grid_size);
	ADD_PROPERTY(PropertyInfo(Variant::VECTOR2I, "grid_size"), "set_grid_size", "get_grid_size");
	ClassDB::bind_method(D_METHOD("set_world_size", "value"), &DriveOnGridResource::set_world_size);
	ClassDB::bind_method(D_METHOD("get_world_size"), &DriveOnGridResource::get_world_size);
	ADD_PROPERTY(PropertyInfo(Variant::VECTOR2, "world_size"), "set_world_size", "get_world_size");
	ClassDB::bind_method(D_METHOD("set_world_transform", "value"), &DriveOnGridResource::set_world_transform);
	ClassDB::bind_method(D_METHOD("get_world_transform"), &DriveOnGridResource::get_world_transform);
	ADD_PROPERTY(PropertyInfo(Variant::TRANSFORM3D, "world_transform"), "set_world_transform", "get_world_transform");
}

void DriveOnGridResource::set_grid_size(Vector2i p_size) {
	ERR_FAIL_COND(p_size.x < 2 || p_size.y < 2 || int64_t(p_size.x) * p_size.y > INT32_MAX);
	grid_size = p_size;
	emit_changed();
}

void DriveOnGridResource::set_world_size(Vector2 p_span) {
	ERR_FAIL_COND(!p_span.is_finite() || p_span.x < 1 || p_span.y < 1);
	world_size = p_span;
	emit_changed();
}

void DriveOnGridResource::set_world_transform(const Transform3D &p_transform) {
	ERR_FAIL_COND_MSG(!p_transform.is_finite() || !p_transform.basis.is_rotation() ||
			!p_transform.basis.get_column(1).is_equal_approx(Vector3(0, 1, 0)), "Use translation and yaw only. Set world_size to change the span.");
	world_transform = p_transform;
	emit_changed();
}

void DriveOnGroundConfig::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_active_chunks", "value"), &DriveOnGroundConfig::set_active_chunks);
	ClassDB::bind_method(D_METHOD("get_active_chunks"), &DriveOnGroundConfig::get_active_chunks);
	ADD_PROPERTY(PropertyInfo(Variant::VECTOR2I, "active_chunks"), "set_active_chunks", "get_active_chunks");
	ClassDB::bind_method(D_METHOD("set_pool_level", "value"), &DriveOnGroundConfig::set_pool_level);
	ClassDB::bind_method(D_METHOD("get_pool_level"), &DriveOnGroundConfig::get_pool_level);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "pool_level"), "set_pool_level", "get_pool_level");
	ClassDB::bind_method(D_METHOD("set_heights", "value"), &DriveOnGroundConfig::set_heights);
	ClassDB::bind_method(D_METHOD("get_heights"), &DriveOnGroundConfig::get_heights);
	ADD_PROPERTY(PropertyInfo(Variant::PACKED_FLOAT32_ARRAY, "heights"), "set_heights", "get_heights");
	ClassDB::bind_method(D_METHOD("set_materials", "value"), &DriveOnGroundConfig::set_materials);
	ClassDB::bind_method(D_METHOD("get_materials"), &DriveOnGroundConfig::get_materials);
	ADD_PROPERTY(PropertyInfo(Variant::PACKED_BYTE_ARRAY, "materials"), "set_materials", "get_materials");
	ClassDB::bind_method(D_METHOD("is_complete"), &DriveOnGroundConfig::is_complete);
}

DriveOnGroundConfig::DriveOnGroundConfig() {
	heights.resize(4);
	heights.fill(0);
	materials.resize(4);
	materials.fill(0);
}

void DriveOnGroundConfig::set_active_chunks(Vector2i p_chunks) {
	ERR_FAIL_COND(p_chunks.x < 1 || p_chunks.y < 1 || int64_t(p_chunks.x) * p_chunks.y > 63);
	active_chunks = p_chunks;
	emit_changed();
}

void DriveOnGroundConfig::set_pool_level(real_t p_level) {
	ERR_FAIL_COND(!Math::is_finite(p_level));
	pool_level = p_level;
	emit_changed();
}

void DriveOnGroundConfig::set_heights(const PackedFloat32Array &p_values) {
	for (float value : p_values) {
		ERR_FAIL_COND(!Math::is_finite(value));
	}
	heights = p_values;
	emit_changed();
}

void DriveOnGroundConfig::set_materials(const PackedByteArray &p_values) {
	for (uint8_t value : p_values) {
		ERR_FAIL_COND(value & 0x7c); // low two bits = substrate, bit 7 = open water
	}
	materials = p_values;
	emit_changed();
}

void DriveOnWaterField::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_samples", "value"), &DriveOnWaterField::set_samples);
	ClassDB::bind_method(D_METHOD("get_samples"), &DriveOnWaterField::get_samples);
	ADD_PROPERTY(PropertyInfo(Variant::PACKED_VECTOR4_ARRAY, "samples"), "set_samples", "get_samples");
	ClassDB::bind_method(D_METHOD("is_complete"), &DriveOnWaterField::is_complete);
	ClassDB::bind_method(D_METHOD("sample_water", "world_point"), &DriveOnWaterField::sample_water);
}

void DriveOnWaterField::set_samples(const PackedVector4Array &p_values) {
	for (const Vector4 &value : p_values) {
		ERR_FAIL_COND(!value.is_finite());
	}
	samples = p_values;
	emit_changed();
}

// Local X/Z velocity, surface Y and signed depth. Match the mesh diagonal.
Vector4 DriveOnWaterField::sample_water(Vector3 p_world) const {
	const Vector3 local = world_transform.xform_inv(p_world);
	const real_t x = (local.x / world_size.x + 0.5) * (grid_size.x - 1);
	const real_t z = (local.z / world_size.y + 0.5) * (grid_size.y - 1);
	if (!is_complete() || !(x >= 0 && z >= 0 && x <= grid_size.x - 1 && z <= grid_size.y - 1)) {
		return Vector4(0, -10000, 0, -1);
	}
	const int row = grid_size.x;
	const int ix = MIN(int(x), row - 2);
	const int iz = MIN(int(z), grid_size.y - 2);
	const real_t u = x - ix, v = z - iz;
	const Vector4 *p = samples.ptr() + iz * row + ix;
	const Vector4 s = u + v <= 1 ? p[0] * (1 - u - v) + p[1] * u + p[row] * v :
			p[row + 1] * (u + v - 1) + p[1] * (1 - v) + p[row] * (1 - u);
	const Vector3 velocity = world_transform.basis.xform(Vector3(s.x, 0, s.z));
	return Vector4(velocity.x, s.y + world_transform.origin.y, velocity.z, s.w);
}
