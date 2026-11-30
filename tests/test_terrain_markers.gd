extends SceneTree
const Factory = preload("res://scripts/ui/voxel_asset_factory.gd")
var checks: int = 0
var failures: int = 0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("TERRAIN_MARKERS FAIL: ",label)
func _initialize() -> void:
	var factory := Factory.new()
	var shapes: Array[String] = []
	for kind: int in [6,7,8,9]:
		var marker: MeshInstance3D=factory.terrain_marker(kind)
		var repeated: MeshInstance3D=factory.terrain_marker(kind)
		check(marker.mesh==repeated.mesh and marker.material_override==repeated.material_override,"shared mesh and material %d"%kind)
		check(marker.get_child_count()==0 and marker.mesh.get_surface_count()==1,"one surface with no label nodes %d"%kind)
		var extent: AABB=marker.mesh.get_aabb()
		check(extent.size.x<0.75 and extent.size.z<0.75 and extent.size.y<0.001,"symbol fits cell top %d"%kind)
		check(marker.mesh.surface_get_array_len(0)<=72,"triangle budget %d"%kind)
		check(marker.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no extra symbol shadow %d"%kind)
		var shape: String=var_to_bytes(marker.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]).hex_encode().sha256_text()
		check(not shapes.has(shape),"shape differs without color %d"%kind)
		shapes.append(shape)
		marker.free()
		repeated.free()
	print("TERRAIN_MARKERS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
