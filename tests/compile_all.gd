extends SceneTree

# Загрузить все скрипты проекта: в строгом режиме предупреждения становятся ошибками
func _initialize() -> void:
	var count: int = 0
	for path in _scripts("res://"):
		var script: Script = load(path)
		count += 1
		if script == null or not script.can_instantiate() and not path.ends_with("pixel_button.gd"):
			print("PROBLEM ", path)
	print("checked ", count)
	quit()

func _scripts(dir: String) -> Array[String]:
	var found: Array[String] = []
	for sub in DirAccess.get_directories_at(dir):
		if sub.begins_with(".") or sub in ["addons", "tools", "tests"]:
			continue
		found.append_array(_scripts(dir.path_join(sub)))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			found.append(dir.path_join(file))
	return found
