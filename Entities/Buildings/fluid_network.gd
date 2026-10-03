class_name FluidNetwork
extends RefCounted

# Соединённые трубы: общий запас жидкостей (пока вода и пар). Каждая труба вмещает
# PIPE_CAPACITY каждой жидкости. Сеть сама ничего не качает: насос кладёт воду,
# котёл берёт воду и кладёт пар, турбина берёт пар

const PIPE_CAPACITY: float = 50.0
# Сколько Дж в единице пара: котёл в 120 Вт делает 12 пара в секунду, турбине в 120 Вт столько и нужно
const STEAM_ENERGY: float = 10.0
const FLUID_COLORS: Dictionary[String, Color] = {"Water": Color("3f8fe0"), "Steam": Color("e8ecf2")}

var pipes: Array[Pipe] = []
var members: Array[Building] = []
var fluids: Dictionary[String, float] = {}
# Сколько каждой жидкости положили в трубы и забрали из них за последнюю секунду
var in_rate: Dictionary[String, float] = {}
var out_rate: Dictionary[String, float] = {}
var counted_in: Dictionary[String, float] = {}
var counted_out: Dictionary[String, float] = {}
var count_time: float = 0.0

func update(delta: float) -> void:
	count_time += delta
	if count_time < 1.0:
		return
	for fluid in FLUID_COLORS:
		in_rate[fluid] = counted_in.get(fluid, 0.0) / count_time
		out_rate[fluid] = counted_out.get(fluid, 0.0) / count_time
	counted_in.clear()
	counted_out.clear()
	count_time = 0.0

func get_capacity() -> float:
	return pipes.size() * PIPE_CAPACITY

func get_amount(fluid: String) -> float:
	return fluids.get(fluid, 0.0)

func put(fluid: String, amount: float) -> float:
	var added: float = clampf(amount, 0.0, get_capacity() - get_amount(fluid))
	fluids[fluid] = get_amount(fluid) + added
	counted_in[fluid] = counted_in.get(fluid, 0.0) + added
	return added

func take(fluid: String, amount: float) -> float:
	var taken: float = clampf(amount, 0.0, get_amount(fluid))
	fluids[fluid] = get_amount(fluid) - taken
	counted_out[fluid] = counted_out.get(fluid, 0.0) + taken
	return taken

# Запас живёт в трубах: перед пересборкой сетей и сохранением раздаём его поровну
func store_to_pipes() -> void:
	for pipe in pipes:
		pipe.fluids.clear()
		for fluid in fluids:
			pipe.fluids[fluid] = fluids[fluid] / pipes.size()

# Запас и поток каждой жидкости: «Water 120 / 300   +30/s  -12/s»
func get_summary() -> String:
	var lines: PackedStringArray = []
	for fluid in FLUID_COLORS:
		lines.append("%s %d / %d   +%d/s  -%d/s" % [fluid, roundi(get_amount(fluid)), roundi(get_capacity()), roundi(in_rate.get(fluid, 0.0)), roundi(out_rate.get(fluid, 0.0))])
	return "\n".join(lines)
