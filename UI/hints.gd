extends Label

const DEFAULT_HINT: String = "LMB  break    F  use    R  turn    C  craft    Q  drop    X  dismantle    M  map    Esc  menu"
const MAP_HINT: String = "Map    M / Esc  back"
const BUILD_HINT: String = "LMB  place (hold to drag)    RMB / Esc  cancel"
const LINK_HINT: String = "    T  network"

var build_item: String = ""
var is_map_view: bool = false
var update_timer: float = 0.0

func _ready() -> void:
	text = DEFAULT_HINT
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.map_view_changed.connect(_on_map_view_changed)

# Подсказка про T появляется, только когда Network Link видит сеть
func _process(delta: float) -> void:
	update_timer += delta
	if update_timer >= 0.5:
		update_timer = 0.0
		_update_text()

func _on_build_mode_changed(item: String) -> void:
	build_item = item
	_update_text()

func _on_map_view_changed(is_open: bool) -> void:
	is_map_view = is_open
	_update_text()

func _update_text() -> void:
	if is_map_view:
		text = MAP_HINT
	elif build_item != "":
		var cable_hint: String = ""
		if GameManager.buildings.is_cable_item(build_item):
			cable_hint = "    X  remove cable"
		elif GameManager.buildings.is_pipe_item(build_item):
			cable_hint = "    X  remove pipe"
		elif GameManager.buildings.is_directional_item(build_item):
			cable_hint = "    R  turn"
		elif GameManager.buildings.is_mirror_item(build_item):
			cable_hint = "    R  flip"
		text = "Building: %s    %s%s" % [build_item, BUILD_HINT, cable_hint]
	elif GameManager.buildings and GameManager.buildings.get_linked_access_point():
		text = DEFAULT_HINT + LINK_HINT
	else:
		text = DEFAULT_HINT
