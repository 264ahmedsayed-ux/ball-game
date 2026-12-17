extends SceneTree
## Bisects the headless "Parameter m is null / mesh_get_surface_count" teardown error.
## Run: Godot --headless --path . -s tests/teardown_probe.gd -- <mode>
##   assets | env_meshes | arraymesh | multimesh | fx | env_art | main
func _initialize() -> void:
	var mode := OS.get_cmdline_user_args()[0]
	var keep: Array = []
	match mode:
		"arraymesh":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p in [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)]:
				st.add_vertex(p)
			keep.append(st.commit())
		"env_meshes":
			keep.append(EnvMeshes.island(1))
			keep.append(EnvMeshes.mine())
		"multimesh":
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = BoxMesh.new()
			mm.instance_count = 4
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			root.add_child(n)
		"batch_array":
			var b := InstanceBatch.new()
			root.add_child(b)
			b.setup(EnvMeshes.island(1), null, 4)
			b.alloc()
		"batch_box":
			var b := InstanceBatch.new()
			root.add_child(b)
			b.setup(BoxMesh.new(), null, 4)
			b.alloc()
		"mmi_array":
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = EnvMeshes.island(1)
			mm.instance_count = 4
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			root.add_child(n)
		"box_mi":
			var mi := MeshInstance3D.new()
			mi.mesh = BoxMesh.new()
			root.add_child(mi)
		"plane_free":
			var mi := MeshInstance3D.new()
			mi.mesh = PlaneMesh.new()
			root.add_child(mi)
			await process_frame
			mi.free()
		"plane_mat":
			var mi := MeshInstance3D.new()
			mi.mesh = PlaneMesh.new()
			mi.material_override = StandardMaterial3D.new()
			root.add_child(mi)
		"plane":
			var mi := MeshInstance3D.new()
			mi.mesh = PlaneMesh.new()
			root.add_child(mi)
		"assets":
			var a := GameAssets.new()
			a.build()
			keep.append(a)
		"fx":
			var a := GameAssets.new()
			a.build()
			var fx := Fx.new()
			root.add_child(fx)
			fx.setup(RandomNumberGenerator.new(), a)
		"env_art":
			var a := GameAssets.new()
			a.build()
			var e := EnvironmentArt.new()
			root.add_child(e)
			e.setup(a, RandomNumberGenerator.new())
		"main":
			root.add_child(load("res://main.tscn").instantiate())
	await process_frame
	await process_frame
	quit()
