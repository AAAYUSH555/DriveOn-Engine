#include "register_types.h"
#include "core/object/class_db.h"
#include "driveon_vehicle_3d.h"
#include "driveon_mud_3d.h"

void initialize_driveon_vehicle_module(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(DriveOnVehicle3D);
		GDREGISTER_CLASS(DriveOnMud3D);
	}
}

void uninitialize_driveon_vehicle_module(ModuleInitializationLevel p_level) {
}
