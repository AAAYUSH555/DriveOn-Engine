#include "register_types.h"

#include "core/object/class_db.h"
#include "driveon_mud_3d.h"
#include "driveon_vehicle_3d.h"
#include "driveon_world.h"

#ifdef TOOLS_ENABLED
#include "driveon_vehicle_editor.h"
#endif

void initialize_driveon_vehicle_module(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_ABSTRACT_CLASS(DriveOnGridResource);
		GDREGISTER_CLASS(DriveOnGroundConfig);
		GDREGISTER_CLASS(DriveOnWaterField);
		GDREGISTER_CLASS(DriveOnVehicle3D);
		GDREGISTER_CLASS(DriveOnMud3D);
	}
#ifdef TOOLS_ENABLED
	if (p_level == MODULE_INITIALIZATION_LEVEL_EDITOR) {
		EditorPlugins::add_by_type<DriveOnVehicleEditorPlugin>();
	}
#endif
}

void uninitialize_driveon_vehicle_module(ModuleInitializationLevel p_level) {
}
