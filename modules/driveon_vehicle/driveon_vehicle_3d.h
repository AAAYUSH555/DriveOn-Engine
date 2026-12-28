#pragma once

#include "driveon_world.h"
#include "scene/3d/physics/rigid_body_3d.h"

// Four independent wheel stations in FL, FR, RL, RR order. Local -Z is forward.
class DriveOnVehicle3D : public RigidBody3D {
	GDCLASS(DriveOnVehicle3D, RigidBody3D);

	struct Wheel {
		Vector3 mount;
		Vector3 point;
		real_t radius = 0.4;
		real_t psi = 34;
		real_t flex = 0;
		real_t patch_length = 0;
		real_t patch_width = 0;
		Vector3 normal;
		real_t inertia = 2.4;
		real_t rest = 0.46;
		real_t length = 0.46;
		real_t travel = 0.32;
		real_t rate = 36000;
		real_t damping = 4200;
		real_t omega = 0;
		real_t angle = 0;
		real_t steer = 0;
		real_t load = 0;
		real_t slip = 0;
		real_t speed = 0;
		real_t wetness = 0;
		real_t immersion = 0;
		real_t coating = 0;
		Vector3 forward;
		real_t grip = 0;
		real_t torque = 0;
		ObjectID support;
		Transform3D support_pose;
		Vector3 plane_point;
		Vector3 plane_up;
		Vector3 sample_mount;
		uint64_t sample_tick = 0;
		bool contact = false;
	} wheels[4];

	int lod = 0;
	ObjectID focus_cache;
	uint64_t focus_cache_tick = 0;
	real_t throttle = 0;
	real_t brake = 0;
	real_t steering = 0;
	real_t handbrake = 0;
	real_t rack = 0;
	real_t peak_torque = 360;
	real_t reduction = 13.5;
	real_t front_share = 0.5;
	real_t rpm = 850;
	real_t water_level = -10000;
	Vector3 water_flow;
	Ref<DriveOnWaterField> water_resource;
	bool front_diff_locked = false;
	bool rear_diff_locked = false;
	bool center_diff_locked = false;
	bool low_range_enabled = false;
	real_t low_range_multiplier = 2.72;
	real_t hull_displacement_m3 = 0.74;
	real_t front_anti_roll_n_m = 0;
	real_t rear_anti_roll_n_m = 0;
	real_t engine_braking_nm = 0;
	real_t speed_steer_falloff = 0;
	real_t steer_return_rate = 2.6;
	real_t grip_curve_sharpness = 0;
	void solve_locks(real_t p_dt);
	real_t lift_n = 0;
	real_t max_water_depth = 0;

protected:
	static void _bind_methods();
	void _body_state_changed(PhysicsDirectBodyState3D *p_state) override;

public:
	DriveOnVehicle3D();
	void setup_wheel(int p_index, Vector3 p_mount, real_t p_radius, real_t p_inertia, real_t p_rest, real_t p_travel, real_t p_spring, real_t p_damping);
	void set_tyre_pressure(int p_index, real_t p_psi);
	void set_drivetrain(real_t p_peak_nm, real_t p_ratio, real_t p_front_share);
	void set_wheel_mount(int p_index, Vector3 p_value);
	Vector3 get_wheel_mount(int p_index) const;
	void set_wheel_radius(int p_index, real_t p_value);
	real_t get_wheel_radius(int p_index) const;
	void set_wheel_inertia(int p_index, real_t p_value);
	real_t get_wheel_inertia(int p_index) const;
	void set_rest_length(int p_index, real_t p_value);
	real_t get_rest_length(int p_index) const;
	void set_travel_fraction(int p_index, real_t p_value);
	real_t get_travel_fraction(int p_index) const;
	void set_spring_rate(int p_index, real_t p_value);
	real_t get_spring_rate(int p_index) const;
	void set_damper_rate(int p_index, real_t p_value);
	real_t get_damper_rate(int p_index) const;
	real_t get_tyre_pressure(int p_index) const;
	void set_peak_torque_nm(real_t p_value) { set_drivetrain(p_value, reduction, front_share); }
	real_t get_peak_torque_nm() const { return peak_torque; }
	void set_gear_reduction(real_t p_value) { set_drivetrain(peak_torque, p_value, front_share); }
	real_t get_gear_reduction() const { return reduction; }
	void set_front_torque_share(real_t p_value) { set_drivetrain(peak_torque, reduction, p_value); }
	real_t get_front_torque_share() const { return front_share; }
	void set_front_diff_locked(bool p_value) { front_diff_locked = p_value; }
	bool get_front_diff_locked() const { return front_diff_locked; }
	void set_rear_diff_locked(bool p_value) { rear_diff_locked = p_value; }
	bool get_rear_diff_locked() const { return rear_diff_locked; }
	void set_center_diff_locked(bool p_value) { center_diff_locked = p_value; }
	bool get_center_diff_locked() const { return center_diff_locked; }
	void set_low_range_enabled(bool p_value) { low_range_enabled = p_value; }
	bool get_low_range_enabled() const { return low_range_enabled; }
	void set_low_range_multiplier(real_t p_value);
	real_t get_low_range_multiplier() const { return low_range_multiplier; }
	void set_hull_displacement_m3(real_t p_value);
	real_t get_hull_displacement_m3() const { return hull_displacement_m3; }
	void set_front_anti_roll_n_m(real_t p_value);
	real_t get_front_anti_roll_n_m() const { return front_anti_roll_n_m; }
	void set_rear_anti_roll_n_m(real_t p_value);
	real_t get_rear_anti_roll_n_m() const { return rear_anti_roll_n_m; }
	void set_engine_braking_nm(real_t p_value);
	real_t get_engine_braking_nm() const { return engine_braking_nm; }
	void set_speed_steer_falloff(real_t p_value);
	real_t get_speed_steer_falloff() const { return speed_steer_falloff; }
	void set_steer_return_rate(real_t p_value);
	real_t get_steer_return_rate() const { return steer_return_rate; }
	void set_grip_curve_sharpness(real_t p_value);
	real_t get_grip_curve_sharpness() const { return grip_curve_sharpness; }
	void set_water_resource(const Ref<DriveOnWaterField> &p_field);
	Ref<DriveOnWaterField> get_water_resource() const { return water_resource; }
	void set_water_body(real_t p_level, Vector3 p_flow_velocity);
	void set_water_field(const PackedVector4Array &p_samples, Vector2i p_size, Vector2 p_span);
	Vector4 sample_water(Vector3 p_world) const;
	real_t get_water_lift() const { return lift_n; }
	real_t get_max_water_depth() const { return max_water_depth; }
	void set_inputs(real_t p_throttle, real_t p_brake, real_t p_steer, real_t p_handbrake);
	void reset_wheels();
	Transform3D get_wheel_pose(int p_index) const;
	Dictionary get_wheel_state(int p_index) const;
	real_t get_engine_rpm() const { return rpm; }
};
