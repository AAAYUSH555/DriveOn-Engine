#pragma once

#include "driveon_vehicle_3d.h"
#include "editor/plugins/editor_plugin.h"
#include "editor/scene/3d/node_3d_editor_plugin.h"

class DriveOnWheelGizmo : public EditorNode3DGizmoPlugin {
	GDCLASS(DriveOnWheelGizmo, EditorNode3DGizmoPlugin);

public:
	DriveOnWheelGizmo() {
		create_material("rest", Color(0.2, 0.84, 1.0), false, true);
		create_material("travel", Color(1.0, 0.65, 0.08), false, true);
	}
	bool has_gizmo(Node3D *p_node) override { return Object::cast_to<DriveOnVehicle3D>(p_node) != nullptr; }
	String get_gizmo_name() const override { return "DriveOn wheels"; }

	void redraw(EditorNode3DGizmo *p_gizmo) override {
		p_gizmo->clear();
		const DriveOnVehicle3D *car = Object::cast_to<DriveOnVehicle3D>(p_gizmo->get_node_3d());
		ERR_FAIL_NULL(car);
		Vector<Vector3> rest;
		Vector<Vector3> travel;
		for (int i = 0; i < 4; ++i) {
			const Vector3 mount = car->get_wheel_mount(i);
			const Vector3 drop(0, car->get_rest_length(i), 0);
			const Vector3 hub = mount - drop;
			const Vector3 stop = hub + drop * car->get_travel_fraction(i);
			const Vector3 tick(0.085, 0, 0);
			rest.push_back(mount - tick);
			rest.push_back(mount + tick);
			rest.push_back(mount);
			rest.push_back(hub);
			// Offset the stroke so both lengths remain legible in side view.
			const Vector3 offset(0, 0, 0.07);
			travel.push_back(hub);
			travel.push_back(hub + offset);
			travel.push_back(hub + offset);
			travel.push_back(stop + offset);
			travel.push_back(stop + offset);
			travel.push_back(stop - offset);
			const real_t radius = car->get_wheel_radius(i);
			Vector3 previous = hub + Vector3(0, radius, 0);
			for (int s = 1; s <= 24; ++s) {
				const real_t angle = Math::TAU * s / 24;
				const Vector3 point = hub + Vector3(0, Math::cos(angle), Math::sin(angle)) * radius;
				rest.push_back(previous);
				rest.push_back(point);
				previous = point;
			}
		}
		p_gizmo->add_lines(rest, get_material("rest", p_gizmo));
		p_gizmo->add_lines(travel, get_material("travel", p_gizmo));
	}
};

class DriveOnVehicleEditorPlugin : public EditorPlugin {
	GDCLASS(DriveOnVehicleEditorPlugin, EditorPlugin);

public:
	String get_plugin_name() const override { return "DriveOnVehicle"; }
	DriveOnVehicleEditorPlugin() {
		Ref<DriveOnWheelGizmo> plugin;
		plugin.instantiate();
		Node3DEditor::get_singleton()->add_gizmo_plugin(plugin);
	}
};
