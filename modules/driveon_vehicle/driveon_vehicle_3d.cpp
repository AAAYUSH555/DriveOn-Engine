#include "driveon_vehicle_3d.h"
#include "driveon_profile.h"
#include "driveon_mud_3d.h"

#include "core/config/engine.h"
#include "core/object/class_db.h"
#include "scene/main/scene_tree.h"
#include "scene/resources/3d/world_3d.h"
#include "servers/physics_3d/physics_server_3d.h"

void DriveOnVehicle3D::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_tyre_pressure", "index", "psi"), &DriveOnVehicle3D::set_tyre_pressure);
	ClassDB::bind_method(D_METHOD("setup_wheel", "index", "mount", "radius", "inertia", "rest", "travel", "spring", "damping"), &DriveOnVehicle3D::setup_wheel);
	ClassDB::bind_method(D_METHOD("set_drivetrain", "peak_nm", "ratio", "front_share"), &DriveOnVehicle3D::set_drivetrain);
	ClassDB::bind_method(D_METHOD("set_water_body", "level", "flow_velocity"), &DriveOnVehicle3D::set_water_body);
	ClassDB::bind_method(D_METHOD("set_water_field", "samples", "grid_size", "span"), &DriveOnVehicle3D::set_water_field);
	ClassDB::bind_method(D_METHOD("sample_water", "world_point"), &DriveOnVehicle3D::sample_water);
	ClassDB::bind_method(D_METHOD("get_water_lift"), &DriveOnVehicle3D::get_water_lift);
	ClassDB::bind_method(D_METHOD("get_max_water_depth"), &DriveOnVehicle3D::get_max_water_depth);
	ClassDB::bind_method(D_METHOD("set_inputs", "throttle", "brake", "steer", "handbrake"), &DriveOnVehicle3D::set_inputs);
	ClassDB::bind_method(D_METHOD("reset_wheels"), &DriveOnVehicle3D::reset_wheels);
	ClassDB::bind_method(D_METHOD("get_wheel_pose", "index"), &DriveOnVehicle3D::get_wheel_pose);
	ClassDB::bind_method(D_METHOD("get_wheel_state", "index"), &DriveOnVehicle3D::get_wheel_state);
	ClassDB::bind_method(D_METHOD("get_engine_rpm"), &DriveOnVehicle3D::get_engine_rpm);
	ClassDB::bind_method(D_METHOD("set_wheel_mount", "index", "value"), &DriveOnVehicle3D::set_wheel_mount);
	ClassDB::bind_method(D_METHOD("get_wheel_mount", "index"), &DriveOnVehicle3D::get_wheel_mount);
	ClassDB::bind_method(D_METHOD("set_wheel_radius", "index", "value"), &DriveOnVehicle3D::set_wheel_radius);
	ClassDB::bind_method(D_METHOD("get_wheel_radius", "index"), &DriveOnVehicle3D::get_wheel_radius);
	ClassDB::bind_method(D_METHOD("set_wheel_inertia", "index", "value"), &DriveOnVehicle3D::set_wheel_inertia);
	ClassDB::bind_method(D_METHOD("get_wheel_inertia", "index"), &DriveOnVehicle3D::get_wheel_inertia);
	ClassDB::bind_method(D_METHOD("set_rest_length", "index", "value"), &DriveOnVehicle3D::set_rest_length);
	ClassDB::bind_method(D_METHOD("get_rest_length", "index"), &DriveOnVehicle3D::get_rest_length);
	ClassDB::bind_method(D_METHOD("set_travel_fraction", "index", "value"), &DriveOnVehicle3D::set_travel_fraction);
	ClassDB::bind_method(D_METHOD("get_travel_fraction", "index"), &DriveOnVehicle3D::get_travel_fraction);
	ClassDB::bind_method(D_METHOD("set_spring_rate", "index", "value"), &DriveOnVehicle3D::set_spring_rate);
	ClassDB::bind_method(D_METHOD("get_spring_rate", "index"), &DriveOnVehicle3D::get_spring_rate);
	ClassDB::bind_method(D_METHOD("set_damper_rate", "index", "value"), &DriveOnVehicle3D::set_damper_rate);
	ClassDB::bind_method(D_METHOD("get_damper_rate", "index"), &DriveOnVehicle3D::get_damper_rate);
	ClassDB::bind_method(D_METHOD("get_tyre_pressure", "index"), &DriveOnVehicle3D::get_tyre_pressure);
	ClassDB::bind_method(D_METHOD("set_peak_torque_nm", "value"), &DriveOnVehicle3D::set_peak_torque_nm);
	ClassDB::bind_method(D_METHOD("get_peak_torque_nm"), &DriveOnVehicle3D::get_peak_torque_nm);
	ClassDB::bind_method(D_METHOD("set_gear_reduction", "value"), &DriveOnVehicle3D::set_gear_reduction);
	ClassDB::bind_method(D_METHOD("get_gear_reduction"), &DriveOnVehicle3D::get_gear_reduction);
	ClassDB::bind_method(D_METHOD("set_front_torque_share", "value"), &DriveOnVehicle3D::set_front_torque_share);
	ClassDB::bind_method(D_METHOD("get_front_torque_share"), &DriveOnVehicle3D::get_front_torque_share);

	ADD_GROUP("Drivetrain", "");
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "peak_torque_nm", PROPERTY_HINT_RANGE, "0,2500,1,or_greater,suffix:Nm"), "set_peak_torque_nm", "get_peak_torque_nm");
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "gear_reduction", PROPERTY_HINT_RANGE, "-80,80,0.01"), "set_gear_reduction", "get_gear_reduction");
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "front_torque_share", PROPERTY_HINT_RANGE, "0,1,0.01"), "set_front_torque_share", "get_front_torque_share");

	ClassDB::bind_method(D_METHOD("set_front_diff_locked", "value"), &DriveOnVehicle3D::set_front_diff_locked);
	ClassDB::bind_method(D_METHOD("get_front_diff_locked"), &DriveOnVehicle3D::get_front_diff_locked);
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "front_diff_locked"), "set_front_diff_locked", "get_front_diff_locked");
	ClassDB::bind_method(D_METHOD("set_rear_diff_locked", "value"), &DriveOnVehicle3D::set_rear_diff_locked);
	ClassDB::bind_method(D_METHOD("get_rear_diff_locked"), &DriveOnVehicle3D::get_rear_diff_locked);
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "rear_diff_locked"), "set_rear_diff_locked", "get_rear_diff_locked");
	ClassDB::bind_method(D_METHOD("set_center_diff_locked", "value"), &DriveOnVehicle3D::set_center_diff_locked);
	ClassDB::bind_method(D_METHOD("get_center_diff_locked"), &DriveOnVehicle3D::get_center_diff_locked);
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "center_diff_locked"), "set_center_diff_locked", "get_center_diff_locked");
	ClassDB::bind_method(D_METHOD("set_low_range_enabled", "value"), &DriveOnVehicle3D::set_low_range_enabled);
	ClassDB::bind_method(D_METHOD("get_low_range_enabled"), &DriveOnVehicle3D::get_low_range_enabled);
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "low_range_enabled"), "set_low_range_enabled", "get_low_range_enabled");
	ClassDB::bind_method(D_METHOD("set_low_range_multiplier", "value"), &DriveOnVehicle3D::set_low_range_multiplier);
	ClassDB::bind_method(D_METHOD("get_low_range_multiplier"), &DriveOnVehicle3D::get_low_range_multiplier);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "low_range_multiplier", PROPERTY_HINT_RANGE, "1,10,0.01"), "set_low_range_multiplier", "get_low_range_multiplier");
	ADD_GROUP("Water", "");
	ClassDB::bind_method(D_METHOD("set_hull_displacement_m3", "value"), &DriveOnVehicle3D::set_hull_displacement_m3);
	ClassDB::bind_method(D_METHOD("get_hull_displacement_m3"), &DriveOnVehicle3D::get_hull_displacement_m3);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "hull_displacement_m3", PROPERTY_HINT_RANGE, "0,20,0.001,or_greater,suffix:m³"), "set_hull_displacement_m3", "get_hull_displacement_m3");
	ClassDB::bind_method(D_METHOD("set_water_resource", "value"), &DriveOnVehicle3D::set_water_resource);
	ClassDB::bind_method(D_METHOD("get_water_resource"), &DriveOnVehicle3D::get_water_resource);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "water_resource", PROPERTY_HINT_RESOURCE_TYPE, "DriveOnWaterField"), "set_water_resource", "get_water_resource");

	ADD_GROUP("Handling", "");
	ClassDB::bind_method(D_METHOD("set_front_anti_roll_n_m", "value"), &DriveOnVehicle3D::set_front_anti_roll_n_m);
	ClassDB::bind_method(D_METHOD("get_front_anti_roll_n_m"), &DriveOnVehicle3D::get_front_anti_roll_n_m);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "front_anti_roll_n_m", PROPERTY_HINT_RANGE, "0,40000,10,or_greater,suffix:N/m"), "set_front_anti_roll_n_m", "get_front_anti_roll_n_m");
	ClassDB::bind_method(D_METHOD("set_rear_anti_roll_n_m", "value"), &DriveOnVehicle3D::set_rear_anti_roll_n_m);
	ClassDB::bind_method(D_METHOD("get_rear_anti_roll_n_m"), &DriveOnVehicle3D::get_rear_anti_roll_n_m);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "rear_anti_roll_n_m", PROPERTY_HINT_RANGE, "0,40000,10,or_greater,suffix:N/m"), "set_rear_anti_roll_n_m", "get_rear_anti_roll_n_m");
	ClassDB::bind_method(D_METHOD("set_engine_braking_nm", "value"), &DriveOnVehicle3D::set_engine_braking_nm);
	ClassDB::bind_method(D_METHOD("get_engine_braking_nm"), &DriveOnVehicle3D::get_engine_braking_nm);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "engine_braking_nm", PROPERTY_HINT_RANGE, "0,400,1,or_greater,suffix:Nm"), "set_engine_braking_nm", "get_engine_braking_nm");
	ClassDB::bind_method(D_METHOD("set_speed_steer_falloff", "value"), &DriveOnVehicle3D::set_speed_steer_falloff);
	ClassDB::bind_method(D_METHOD("get_speed_steer_falloff"), &DriveOnVehicle3D::get_speed_steer_falloff);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "speed_steer_falloff", PROPERTY_HINT_RANGE, "0,0.2,0.001"), "set_speed_steer_falloff", "get_speed_steer_falloff");
	ClassDB::bind_method(D_METHOD("set_steer_return_rate", "value"), &DriveOnVehicle3D::set_steer_return_rate);
	ClassDB::bind_method(D_METHOD("get_steer_return_rate"), &DriveOnVehicle3D::get_steer_return_rate);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "steer_return_rate", PROPERTY_HINT_RANGE, "0.5,10,0.1"), "set_steer_return_rate", "get_steer_return_rate");
	ClassDB::bind_method(D_METHOD("set_grip_curve_sharpness", "value"), &DriveOnVehicle3D::set_grip_curve_sharpness);
	ClassDB::bind_method(D_METHOD("get_grip_curve_sharpness"), &DriveOnVehicle3D::get_grip_curve_sharpness);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "grip_curve_sharpness", PROPERTY_HINT_RANGE, "0,1,0.01"), "set_grip_curve_sharpness", "get_grip_curve_sharpness");

	const char *prefixes[] = { "front_left_", "front_right_", "rear_left_", "rear_right_" };
	const char *labels[] = { "Front Left", "Front Right", "Rear Left", "Rear Right" };
	for (int i = 0; i < 4; ++i) {
		const String prefix = prefixes[i];
		ADD_GROUP(labels[i], prefix);
		ADD_PROPERTYI(PropertyInfo(Variant::VECTOR3, prefix + "wheel_mount", PROPERTY_HINT_NONE, "suffix:m"), "set_wheel_mount", "get_wheel_mount", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "wheel_radius", PROPERTY_HINT_RANGE, "0.05,2,0.001,or_greater,suffix:m"), "set_wheel_radius", "get_wheel_radius", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "wheel_inertia", PROPERTY_HINT_RANGE, "0.05,50,0.01,or_greater"), "set_wheel_inertia", "get_wheel_inertia", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "rest_length", PROPERTY_HINT_RANGE, "0.001,2,0.001,or_greater,suffix:m"), "set_rest_length", "get_rest_length", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "travel_fraction", PROPERTY_HINT_RANGE, "0.001,1,0.001"), "set_travel_fraction", "get_travel_fraction", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "spring_rate", PROPERTY_HINT_RANGE, "1,150000,1,or_greater,suffix:N/m"), "set_spring_rate", "get_spring_rate", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "damper_rate", PROPERTY_HINT_RANGE, "0,30000,1,or_greater"), "set_damper_rate", "get_damper_rate", i);
		ADD_PROPERTYI(PropertyInfo(Variant::FLOAT, prefix + "tyre_pressure", PROPERTY_HINT_RANGE, "10,55,0.5,suffix:PSI"), "set_tyre_pressure", "get_tyre_pressure", i);
	}
}

DriveOnVehicle3D::DriveOnVehicle3D() {
	set_mass(1800);
	set_can_sleep(false);
	for (int i = 0; i < 4; ++i) {
		wheels[i].mount = Vector3(i % 2 ? 0.83 : -0.83, 0, i < 2 ? -1.39 : 1.39);
	}
}

void DriveOnVehicle3D::setup_wheel(int p_index, Vector3 p_mount, real_t p_radius, real_t p_inertia, real_t p_rest, real_t p_travel, real_t p_spring, real_t p_damping) {
	ERR_FAIL_INDEX(p_index, 4);
	ERR_FAIL_COND(!p_mount.is_finite() || !Math::is_finite(p_radius + p_inertia + p_rest + p_travel + p_spring + p_damping));
	ERR_FAIL_COND(p_radius < 0.05 || p_inertia < 0.05 || p_rest <= 0 || p_travel <= 0 || p_travel > p_rest || p_spring <= 0 || p_damping < 0);
	Wheel &w = wheels[p_index];
	w.mount = p_mount;
	w.radius = p_radius;
	w.inertia = p_inertia;
	w.rest = p_rest;
	w.travel = p_travel;
	w.rate = p_spring;
	w.damping = p_damping;
	w.support = ObjectID();
	w.length = w.rest;
#ifdef TOOLS_ENABLED
	if (Engine::get_singleton()->is_editor_hint()) {
		update_gizmos();
	}
#endif
}

// Inspector edits and direct scene setup share validation. Store travel as a
// fraction of rest length so either property can be restored first on load.
void DriveOnVehicle3D::set_wheel_mount(int p_index, Vector3 p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, p_value, w.radius, w.inertia, w.rest, w.travel, w.rate, w.damping);
}

Vector3 DriveOnVehicle3D::get_wheel_mount(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, Vector3());
	return wheels[p_index].mount;
}

void DriveOnVehicle3D::set_wheel_radius(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, p_value, w.inertia, w.rest, w.travel, w.rate, w.damping);
}

real_t DriveOnVehicle3D::get_wheel_radius(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].radius;
}

void DriveOnVehicle3D::set_wheel_inertia(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, w.radius, p_value, w.rest, w.travel, w.rate, w.damping);
}

real_t DriveOnVehicle3D::get_wheel_inertia(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].inertia;
}

void DriveOnVehicle3D::set_rest_length(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, w.radius, w.inertia, p_value, p_value * (w.travel / w.rest), w.rate, w.damping);
}

real_t DriveOnVehicle3D::get_rest_length(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].rest;
}

void DriveOnVehicle3D::set_travel_fraction(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, w.radius, w.inertia, w.rest, p_value * w.rest, w.rate, w.damping);
}

real_t DriveOnVehicle3D::get_travel_fraction(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].travel / wheels[p_index].rest;
}

void DriveOnVehicle3D::set_spring_rate(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, w.radius, w.inertia, w.rest, w.travel, p_value, w.damping);
}

real_t DriveOnVehicle3D::get_spring_rate(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].rate;
}

void DriveOnVehicle3D::set_damper_rate(int p_index, real_t p_value) {
	ERR_FAIL_INDEX(p_index, 4);
	const Wheel &w = wheels[p_index];
	setup_wheel(p_index, w.mount, w.radius, w.inertia, w.rest, w.travel, w.rate, p_value);
}

real_t DriveOnVehicle3D::get_damper_rate(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].damping;
}

real_t DriveOnVehicle3D::get_tyre_pressure(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, 0);
	return wheels[p_index].psi;
}

void DriveOnVehicle3D::set_tyre_pressure(int p_index, real_t p_psi) {
	ERR_FAIL_INDEX(p_index, 4);
	ERR_FAIL_COND(!Math::is_finite(p_psi));
	wheels[p_index].psi = CLAMP(p_psi, 10, 55);
}

void DriveOnVehicle3D::set_drivetrain(real_t p_peak_nm, real_t p_ratio, real_t p_front_share) {
	ERR_FAIL_COND(!Math::is_finite(p_peak_nm + p_ratio + p_front_share));
	peak_torque = MAX(p_peak_nm, 0);
	reduction = CLAMP(p_ratio, -80, 80);
	front_share = CLAMP(p_front_share, 0, 1);
}

void DriveOnVehicle3D::set_water_body(real_t p_level, Vector3 p_flow_velocity) {
	ERR_FAIL_COND(!Math::is_finite(p_level) || !p_flow_velocity.is_finite());
	water_resource.unref();
	water_level = p_level;
	water_flow = p_flow_velocity;
}

void DriveOnVehicle3D::set_water_resource(const Ref<DriveOnWaterField> &p_field) {
	water_level = -10000;
	water_flow = Vector3();
	water_resource = p_field;
}

void DriveOnVehicle3D::set_water_field(const PackedVector4Array &p_samples, Vector2i p_size, Vector2 p_span) {
	ERR_FAIL_COND(p_size.x < 2 || p_size.y < 2 || int64_t(p_size.x) * p_size.y != p_samples.size());
	ERR_FAIL_COND(!p_span.is_finite() || p_span.x < 1 || p_span.y < 1);
	Ref<DriveOnWaterField> field;
	field.instantiate();
	field->set_grid_size(p_size);
	field->set_world_size(p_span);
	field->set_samples(p_samples);
	if (field->is_complete()) {
		set_water_resource(field);
	}
}

Vector4 DriveOnVehicle3D::sample_water(Vector3 p_world) const {
	if (water_resource.is_valid()) {
		return water_resource->sample_water(p_world);
	}
	return Vector4(water_flow.x, water_level, water_flow.z, water_level > -9000 ? 1 : -1);
}

void DriveOnVehicle3D::set_low_range_multiplier(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value) || p_value < 1 || p_value > 10);
	low_range_multiplier = p_value;
}

void DriveOnVehicle3D::set_hull_displacement_m3(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value) || p_value < 0);
	hull_displacement_m3 = p_value;
}

void DriveOnVehicle3D::set_front_anti_roll_n_m(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	front_anti_roll_n_m = CLAMP(p_value, 0, 40000);
}

void DriveOnVehicle3D::set_rear_anti_roll_n_m(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	rear_anti_roll_n_m = CLAMP(p_value, 0, 40000);
}

void DriveOnVehicle3D::set_engine_braking_nm(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	engine_braking_nm = CLAMP(p_value, 0, 400);
}

void DriveOnVehicle3D::set_speed_steer_falloff(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	speed_steer_falloff = CLAMP(p_value, 0, 0.2);
}

void DriveOnVehicle3D::set_steer_return_rate(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	steer_return_rate = CLAMP(p_value, 0.5, 10.0);
}

void DriveOnVehicle3D::set_grip_curve_sharpness(real_t p_value) {
	ERR_FAIL_COND(!Math::is_finite(p_value));
	grip_curve_sharpness = CLAMP(p_value, 0, 1.0);
}

// Apply the reaction impulses after road and brake impulses. Each spool
// conserves angular momentum even with unequal left/right wheel inertias.
// An open axle's carrier rotates at the arithmetic mean of its shafts.
void DriveOnVehicle3D::solve_locks(real_t p_dt) {
	const real_t before[] = { wheels[0].omega, wheels[1].omega, wheels[2].omega, wheels[3].omega };
	const bool locked[] = { front_diff_locked, rear_diff_locked };
	real_t inverse[2];
	for (int a = 0; a < 2; ++a) {
		Wheel &l = wheels[2 * a];
		Wheel &r = wheels[2 * a + 1];
		if (locked[a]) {
			inverse[a] = 1 / (l.inertia + r.inertia);
			const real_t common_speed = (l.omega * l.inertia + r.omega * r.inertia) * inverse[a];
			l.omega = r.omega = common_speed;
		} else {
			inverse[a] = 0.25 * (1 / l.inertia + 1 / r.inertia);
		}
	}
	if (center_diff_locked) {
		const real_t mismatch = (wheels[2].omega + wheels[3].omega - wheels[0].omega - wheels[1].omega) * 0.5;
		const real_t impulse = mismatch / (inverse[0] + inverse[1]);
		for (int i = 0; i < 4; ++i) {
			const int a = i / 2;
			wheels[i].omega += (a == 0 ? impulse : -impulse) * (locked[a] ? inverse[a] : 0.5 / wheels[i].inertia);
		}
	}
	for (int i = 0; i < 4; ++i) {
		Wheel &w = wheels[i];
		w.torque += (w.omega - before[i]) * w.inertia / p_dt;
	}
}

void DriveOnVehicle3D::set_inputs(real_t p_throttle, real_t p_brake, real_t p_steer, real_t p_handbrake) {
	ERR_FAIL_COND(!Math::is_finite(p_throttle + p_brake + p_steer + p_handbrake));
	throttle = CLAMP(p_throttle, 0, 1);
	brake = CLAMP(p_brake, 0, 1);
	steering = CLAMP(p_steer, -1, 1);
	handbrake = CLAMP(p_handbrake, 0, 1);
}

void DriveOnVehicle3D::reset_wheels() {
	lift_n = max_water_depth = 0;
	lod = 0;
	rack = 0;
	rpm = 850;
	set_inputs(0, 0, 0, 0);
	for (Wheel &w : wheels) {
		w.support = ObjectID();
		w.length = w.rest;
		w.load = w.omega = w.torque = w.angle = w.slip = w.grip = w.steer = 0;
		w.point = Vector3();
		w.flex = w.patch_length = w.patch_width = 0;
		w.normal = Vector3();
		w.speed = w.wetness = w.immersion = 0;
		w.forward = Vector3();
		w.contact = false;
	}
}

Transform3D DriveOnVehicle3D::get_wheel_pose(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, Transform3D());
	const Wheel &w = wheels[p_index];
	return Transform3D(Basis(Vector3(0, 1, 0), w.steer) * Basis(Vector3(1, 0, 0), -w.angle), w.mount - Vector3(0, w.length, 0));
}

Dictionary DriveOnVehicle3D::get_wheel_state(int p_index) const {
	ERR_FAIL_INDEX_V(p_index, 4, Dictionary());
	const Wheel &w = wheels[p_index];
	Dictionary d;
	d["lod"] = lod;
	d["pressure_psi"] = w.psi;
	d["deflection_m"] = w.flex;
	d["patch_length_m"] = w.patch_length;
	d["patch_width_m"] = w.patch_width;
	d["loaded_radius_m"] = w.radius - w.flex;
	d["contact_normal"] = w.normal;
	d["contact"] = w.contact;
	d["contact_point"] = w.point;
	d["compression_m"] = w.rest - w.length;
	d["load_n"] = w.load;
	d["speed_rad_s"] = w.omega;
	d["slip_m_s"] = w.slip;
	d["patch_speed"] = w.speed;
	d["wheel_forward"] = w.forward;
	d["soil_wet"] = w.wetness;
	d["immersion"] = w.immersion;
	d["coating"] = w.coating;
	d["drive_nm"] = w.torque;
	d["friction"] = w.grip;
	return d;
}

static real_t approach(real_t p_from, real_t p_to, real_t p_limit) {
	return p_from + CLAMP(p_to - p_from, -p_limit, p_limit);
}

void DriveOnVehicle3D::_body_state_changed(PhysicsDirectBodyState3D *p_state) {
	RigidBody3D::_body_state_changed(p_state);
	if (Engine::get_singleton()->is_editor_hint() || is_freeze_enabled() || !is_inside_tree()) {
		return;
	}
	DriveOnProfile::Timer timer(DriveOnProfile::TYRES);
	const real_t dt = p_state->get_step();
	PhysicsDirectSpaceState3D *space = p_state->get_space_state();
	if (!space || dt <= 0) {
		return;
	}

	const Transform3D frame = p_state->get_transform();
	// Opt in per scene. Keep the focus vehicle and unconfigured worlds at full fidelity.
	// Cache the group lookup for 15 physics ticks instead of scanning every 120 Hz step.
	const uint64_t cur_tick = Engine::get_singleton()->get_physics_frames();
	Node3D *focus = nullptr;
	if (focus_cache_tick == 0 || cur_tick - focus_cache_tick >= 15) {
		focus = Object::cast_to<Node3D>(get_tree()->get_first_node_in_group(SNAME("driveon_player")));
		focus_cache = focus ? focus->get_instance_id() : ObjectID();
		focus_cache_tick = cur_tick;
	} else if (focus_cache.is_valid()) {
		focus = Object::cast_to<Node3D>(ObjectDB::get_instance(focus_cache));
	}
	if (focus && focus != this && focus->is_inside_tree() && focus->get_world_3d() == get_world_3d()) {
		const real_t d2 = frame.origin.distance_squared_to(focus->get_global_position());
		const int outer = lod == 2 ? 110 : 120;
		const int inner = lod == 0 ? 45 : 40;
		lod = d2 > outer * outer ? 2 : (d2 > inner * inner ? 1 : 0);
	} else {
		lod = 0;
	}
	if (DriveOnProfile::active) {
		DriveOnProfile::active->tiers[lod]++;
	}
	const Vector3 up = frame.basis.get_column(1);
	const Vector3 com = frame.origin + p_state->get_center_of_mass();
	const Vector3 linear = p_state->get_linear_velocity();
	const Vector3 angular = p_state->get_angular_velocity();
	const real_t inv_mass = p_state->get_inverse_mass();
	const Basis inv_inertia = p_state->get_inverse_inertia_tensor();
	PhysicsDirectSpaceState3D::RayParameters ray;
	ray.exclude.insert(get_rid());
	ray.collision_mask = get_collision_mask();

	// Signed overall gear ratio, with an idle clutch, soft rev limiter, and optional engine braking.
	const real_t front_speed = (wheels[0].omega + wheels[1].omega) * 0.5;
	const real_t rear_speed = (wheels[2].omega + wheels[3].omega) * 0.5;
	const real_t ratio = reduction * (low_range_enabled ? low_range_multiplier : 1);
	const real_t shaft_speed = (front_speed * front_share + rear_speed * (1 - front_share)) * ratio;
	rpm = MAX(850, Math::abs(shaft_speed) * 60 / Math::TAU);
	const real_t curve = CLAMP(0.7 + (rpm - 850) / 7200, 0, 1) * CLAMP((5600 - rpm) / 1050, 0, 1);
	real_t drive = peak_torque * curve * throttle * ratio * 0.88;
	if (engine_braking_nm > 0 && Math::abs(ratio) > 0.01 && throttle < 0.08 && rpm > 950) {
		const real_t off_throttle = (0.08 - throttle) / 0.08;
		const real_t brake_load = CLAMP((rpm - 950) / 4200, 0, 1);
		const real_t drag_dir = shaft_speed > 0 ? -1.0 : 1.0;
		drive += drag_dir * engine_braking_nm * off_throttle * brake_load * Math::abs(ratio) * 0.35;
	}
	const real_t fwd_speed = Math::abs(linear.dot(-frame.basis.get_column(2)));
	const real_t max_lock = 0.56 / (1 + fwd_speed * speed_steer_falloff);
	const real_t steer_target = steering * max_lock;
	const bool returning = Math::abs(steer_target) < Math::abs(rack) || (steer_target * rack < 0);
	rack = approach(rack, steer_target, (returning ? steer_return_rate : 1.65) * dt);
	const real_t wheelbase = Math::abs(wheels[2].mount.z - wheels[0].mount.z);
	const real_t turn = Math::tan(rack);
	const real_t gravity = Math::abs(p_state->get_total_gravity().y);
	lift_n = 0;
	max_water_depth = 0;
	for (int i = 0; i < 4; ++i) {
		Wheel &w = wheels[i];
		const real_t share = i < 2 ? front_share : 1 - front_share;
		w.steer = (i < 2 && wheelbase > 0.1) ? Math::atan(turn / MAX(0.4, 1 + w.mount.x * turn / wheelbase)) : 0;
		w.torque = drive * share * 0.5;
		// Each open axle receives equal wheel torques. Brake impulses may stop
		// the wheel but must never reverse it, even in mid-air.
		w.omega += w.torque * dt / w.inertia;
		w.omega *= 1 / (1 + dt * 0.08);
		const real_t brake_nm = brake * (i < 2 ? 2900 : 2150) + (i >= 2 ? handbrake * 3100 : 0);
		const real_t brake_step = brake_nm * dt / w.inertia;
		const real_t reserve = MAX(0, brake_step - Math::abs(w.omega));
		w.omega = approach(w.omega, 0, brake_step);
		const Vector3 mount = frame.xform(w.mount);
		const Vector3 heading = (-frame.basis.get_column(2)).rotated(up, w.steer);
		// Three chords approximate the rolling envelope over stair edges and rocks.
		// After losing support, let the unloaded spring extend against the
		// damper instead of teleporting the hub straight to full droop.
		const real_t rebound = w.damping > 0 ? Math::exp(-dt * w.rate / w.damping) : 0;
		real_t length = w.rest - (w.rest - w.length) * rebound;
		w.speed = w.wetness = w.immersion = 0;
		w.forward = Vector3();
		w.contact = false;
		w.load = w.slip = w.grip = 0;
		w.point = Vector3();
		w.flex = w.patch_length = w.patch_width = 0;
		w.normal = Vector3();
		PhysicsDirectSpaceState3D::RayResult hit;
		// Distant vehicles still integrate every tick. Stagger static ground
		// queries across wheels and intersect the current suspension with the
		// last support plane for at most three ticks. Never cache a miss.
		const uint64_t tick = Engine::get_singleton()->get_physics_frames();
		if (lod == 2 && w.support.is_valid() && tick - w.sample_tick < 4 && (tick & 3) != uint64_t(i) &&
				w.sample_mount.distance_squared_to(mount) < 0.36 && w.plane_up.dot(up) > 0.7) {
			StaticBody3D *body = Object::cast_to<StaticBody3D>(ObjectDB::get_instance(w.support));
			if (body && body->is_inside_tree() && body->get_global_transform() == w.support_pose &&
					(body->get_collision_layer() & ray.collision_mask) && body->get_world_3d() == get_world_3d()) {
				const real_t distance = (mount - w.plane_point).dot(w.plane_up) / w.plane_up.dot(up);
				if (distance >= 0 && distance <= length + w.radius) {
					hit.position = mount - up * distance;
					hit.normal = w.plane_up;
					hit.collider = body;
					length = distance - w.radius;
					w.contact = true;
				}
			}
		}
		if (!w.contact) {
			w.support = ObjectID();
		}
		// Centre, rolling chords, then both shoulders. Recess shoulder
		// support slightly so a level road retains the centre contact.
		const Vector3 axle = heading.cross(up);
		const int extent = lod == 0 ? 2 : 0;
		const int first_ray = w.contact ? extent + 1 : 0;
		for (int j = first_ray; j <= extent * 2; ++j) {
			const real_t side = (j & 1) ? -1 : 1;
			const bool shoulder = j > 2;
			const real_t chord = w.radius * (j == 0 ? 1.0 : (shoulder ? 0.99 : 0.80));
			ray.from = mount;
			if (j != 0) {
				ray.from += (shoulder ? axle * 0.275 : heading * 0.60) * (side * w.radius);
			}
			// A soil update groups several tyre steps. Cast to full droop
			// so we can distinguish that settling surface from a cliff.
			ray.to = ray.from - up * (w.rest + chord);
			PhysicsDirectSpaceState3D::RayResult result;
			if (DriveOnProfile::active) {
				DriveOnProfile::active->rays++;
			}
			if (!space->intersect_ray(ray, result) || up.dot(result.normal) < 0.28) {
				continue;
			}
			const real_t candidate = (ray.from - result.position).dot(up) - chord;
			real_t reach = length;
			if (!w.contact && Object::cast_to<DriveOnMud3D>(result.collider)) {
				// Use the spring's free extension over one collision batch.
				// Require an actual contact within travel; never bridge a gap.
				const real_t decay = w.damping > 0 ? Math::exp(-MAX(dt, real_t(1.0 / 30.0)) * w.rate / w.damping) : 0;
				reach = w.rest - (w.rest - w.length) * decay;
			}
			if (candidate <= reach) {
				if (lod == 2) {
					StaticBody3D *body = Object::cast_to<StaticBody3D>(result.collider);
					if (body && body->get_constant_linear_velocity().is_zero_approx() && body->get_constant_angular_velocity().is_zero_approx()) {
						w.support = body->get_instance_id();
						w.sample_tick = tick;
						w.plane_point = result.position;
						w.plane_up = result.normal;
						w.sample_mount = mount;
						w.support_pose = body->get_global_transform();
					}
				}
				hit = result;
				length = candidate;
				w.contact = true;
			}
		}
		w.length = CLAMP(length, w.rest - w.travel, w.rest);
		if (w.contact) {
			w.point = hit.position;
			const Vector3 lever = hit.position - com;
			Vector3 velocity = linear + angular.cross(lever);
			PhysicsBody3D *ground = Object::cast_to<PhysicsBody3D>(hit.collider);
			if (ground) {
				velocity -= ground->get_linear_velocity() + ground->get_angular_velocity().cross(hit.position - ground->get_global_position());
			}
			const Vector3 normal = hit.normal;
			// Radial carcass in series with the suspension. Solve the two
			// springs together instead of lowering the displayed hub after the fact.
			DriveOnMud3D *mud = Object::cast_to<DriveOnMud3D>(ground);
			w.normal = normal;
			const real_t alignment = MAX(0.5, normal.dot(up));
			const real_t closure = MAX(0, w.rest - length);
			const real_t stiffness = (54000 + 5100 * w.psi) * (w.radius / 0.4) * (mud ? 1.12 : 1.0);
			const real_t damper = w.damping * velocity.dot(normal) / alignment;
			const real_t spring_load = (w.rate * closure - damper) / (1 + w.rate / (stiffness * alignment));
			const real_t max_flex = MIN(w.radius * 0.17, closure * alignment);
			w.flex = CLAMP(spring_load / stiffness, 0, max_flex);
			const real_t compression = closure - w.flex / alignment;
			w.length = w.rest - MIN(compression, w.travel);
			const real_t bottom = MAX(0, compression - w.travel);
			w.load = CLAMP(w.rate * (compression + 3 * bottom) - damper, 0, 5 * w.travel * w.rate);
			const real_t rolling_radius = w.radius - w.flex;
			if (w.load > 0) {
				w.patch_length = 2 * Math::sqrt(MAX(0, w.flex * (2 * w.radius - w.flex)));
				w.patch_width = 0.64 * w.radius + 0.55 * w.flex;
			}
			const real_t normal_j = w.load * dt;
			const Vector3 lateral = heading.cross(normal).normalized();
			const Vector3 forward = normal.cross(lateral);
			const real_t speed = velocity.dot(forward);
			const real_t side_speed = velocity.dot(lateral);
			w.speed = speed;
			w.forward = forward;
			w.slip = w.omega * rolling_radius - speed;
			// A braked wheel can hold at zero until the road impulse exceeds
			// its remaining caliper capacity. Free wheels gain angular momentum.
			const Vector3 long_arm = lever.cross(forward);
			const Vector3 lat_arm = lever.cross(lateral);
			const real_t long_inv = inv_mass + long_arm.dot(inv_inertia.xform(long_arm));
			const real_t lat_inv = inv_mass + lat_arm.dot(inv_inertia.xform(lat_arm));
			const real_t rotor_inv = rolling_radius * rolling_radius / w.inertia;
			const real_t hold_j = reserve * w.inertia / rolling_radius;
			// A locked tyre reacts to the upcoming gravity step as well as
			// existing slip. Still limited by brake torque and available grip.
			const bool holding = reserve > 0 && Math::abs(speed) < 0.25;
			const Vector3 gravity_step = holding ? p_state->get_total_gravity() * dt : Vector3();
			const real_t target_slip = w.slip - gravity_step.dot(forward);
			const real_t lock_j = target_slip / MAX(4 * inv_mass, long_inv);
			real_t traction = CLAMP(lock_j, -hold_j, hold_j);
			traction += (target_slip - traction * MAX(4 * inv_mass, long_inv)) / (long_inv + rotor_inv);
			const real_t corner = -(side_speed + gravity_step.dot(lateral)) * (holding && Math::abs(side_speed) < 0.25 ? 1 : MIN(1, dt * 32)) / MAX(4 * inv_mass, lat_inv);
			w.grip = 1;
			real_t sink_drag = 0;
			if (mud) {
				const Vector2 response = mud->press_tyre(hit.position, forward, w.patch_width, w.patch_length, w.load, speed, w.slip, side_speed, lod == 0 ? dt : 0, w.radius);
				w.grip = response.x;
				const Vector3 surface = mud->soil_at(hit.position);
				w.wetness = surface.x;
				w.immersion = surface.y;
				if (w.load > 10 && w.wetness > 0.40 && !mud->has_open_water(hit.position) && Math::abs(w.slip) > 0.8) {
					const real_t cut = MIN(1, mud->get_rut_depth(hit.position) / 0.08);
					const real_t pickup = (w.wetness - 0.40) * MIN(15, Math::abs(w.slip) - 0.8) * (0.80 + 0.24 * cut);
					w.coating += (1 - w.coating) * MIN(1, pickup * dt);
				}
				// Passive ploughing drag opposes the chassis, never the rotor.
				// Bound it by the impulse that would arrest the contact patch.
				const real_t drag = response.y * normal_j;
				sink_drag = CLAMP(speed / MAX(4 * inv_mass, long_inv), -drag, drag);
			} else if (hit.collider && hit.collider->has_meta(SNAME("tyre_grip"))) {
				w.grip = CLAMP(real_t(hit.collider->get_meta(SNAME("tyre_grip"))), 0.02, 2.0);
			}
			if (!mud && hit.collider && hit.collider->has_meta(SNAME("ford_level"))) {
				w.immersion = MAX(0, real_t(hit.collider->get_meta(SNAME("ford_level"))) - hit.position.y);
			}
			// Combined longitudinal and lateral demand shares one friction circle.
			// When grip_curve_sharpness > 0, tires peak smoothly and drop gently
			// into dynamic slide grip past peak demand instead of hitting a flat wall.
			const real_t limit = w.grip * normal_j;
			const real_t demand = Math::sqrt(traction * traction + corner * corner);
			real_t scale = 1;
			if (demand > 0) {
				if (grip_curve_sharpness > 0 && !holding && limit > 0) {
					const real_t ratio_d = demand / limit;
					const real_t shaped = ratio_d / (1 + grip_curve_sharpness * 0.14 * MAX(0, ratio_d - 0.85));
					const real_t slide_cap = limit * (1 - grip_curve_sharpness * 0.18 * CLAMP((ratio_d - 1.0) / 1.4, 0, 1));
					scale = MIN(slide_cap, shaped * limit) / demand;
				} else {
					scale = MIN(1, limit / demand);
				}
			}
			traction *= scale;
			const Vector3 impulse = normal * normal_j + forward * (traction - sink_drag) + lateral * (corner * scale);
			w.omega = approach(w.omega - traction * rolling_radius / w.inertia, 0, reserve);
			p_state->apply_impulse(impulse, hit.position - frame.origin);
			RigidBody3D *other = Object::cast_to<RigidBody3D>(ground);
			if (other && !other->is_freeze_enabled()) {
				other->apply_impulse(-impulse, hit.position - other->get_global_position());
			}
		}
		// Water continues supporting the rig between contacts and over deep pools.
		// Use separate tyre and sprung mass samples for asymmetric entry and roll.
		if (water_resource.is_valid() || water_level > -9000) {
			auto displace = [&](const Vector3 &center, real_t radius, bool tyre) {
				const Vector4 water = sample_water(center);
				if (water.w <= 0 || center.y - radius >= water.y) {
					return;
				}
				const real_t depth = MIN(2 * radius, water.y - center.y + radius);
				const real_t t = depth / (2 * radius);
				// Smooth circular-section approximation for the sealed tyre.
				const real_t fill = tyre ? t * t * (3 - 2 * t) : t;
				const real_t volume = tyre ? 1.34 * radius * radius * radius : hull_displacement_m3 * 0.25;
				const real_t area = tyre ? 1.60 * radius * radius : 0.48;
				if (tyre) {
					w.immersion = MAX(w.immersion, depth);
					max_water_depth = MAX(max_water_depth, depth);
				}
				const Vector3 point = center - Vector3(0, radius - depth * 0.5, 0);
				const Vector3 relative = linear + angular.cross(point - com) - Vector3(water.x, 0, water.z);
				const real_t lift = 1000 * gravity * volume * fill;
				lift_n += lift;
				// Bound the drag impulse to the local effective mass even at high
				// entry speeds. Transverse flow sees more projected side area.
				const Vector3 side = frame.basis.get_column(0);
				const Vector3 drag_dir = relative + side * (relative.dot(side) * 0.45);
				const real_t scale = MIN(500 * area * fill * relative.length() * dt, 0.06 / MAX(inv_mass, 0.00001));
				p_state->apply_impulse(Vector3(0, lift * dt, 0) - drag_dir * scale, point - frame.origin);
			};
			displace(frame.xform(w.mount - Vector3(0, w.length, 0)), w.radius, true);
			// Only sealed drivetrain and body volume counts on an open cage.
			const Vector3 corner(w.mount.x * 0.64, 0.24, w.mount.z * 0.62);
			displace(frame.xform(corner), 0.39, false);
		}
		if (w.immersion > 0 && w.coating > 0) {
			const real_t fraction = MIN(1, w.immersion / (2 * w.radius));
			w.coating *= Math::exp(-dt * fraction * Math::abs(w.omega) * 0.48);
		}
	}
	// Native anti-roll bars (swaybars): transfer vertical load across each axle
	// proportionally to left/right compression difference.
	const real_t arb_rates[2] = { front_anti_roll_n_m, rear_anti_roll_n_m };
	for (int a = 0; a < 2; ++a) {
		if (arb_rates[a] <= 0) {
			continue;
		}
		const Wheel &l = wheels[2 * a];
		const Wheel &r = wheels[2 * a + 1];
		if (!l.contact || !r.contact) {
			continue;
		}
		const real_t comp_l = l.rest - l.length;
		const real_t comp_r = r.rest - r.length;
		const real_t force = CLAMP((comp_l - comp_r) * arb_rates[a], -18000, 18000);
		// Equal-and-opposite pure roll couple so net vertical force is zero.
		p_state->apply_impulse(up * (force * dt), frame.xform(l.mount) - frame.origin);
		p_state->apply_impulse(up * (-force * dt), frame.xform(r.mount) - frame.origin);
	}
	if (front_diff_locked || rear_diff_locked || center_diff_locked) {
		solve_locks(dt);
	}
	for (Wheel &w : wheels) {
		w.angle = Math::fposmod(w.angle + dt * w.omega, real_t(Math::TAU));
	}
}
