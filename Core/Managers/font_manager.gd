extends Node

# Весь текст интерфейса — пиксельный шрифт Monocraft (UI/Theme): стиль текста, стиль заголовка
# и тема для кнопок и полей ввода. В em у Monocraft 9 пикселей буквы, а интерфейс рисуется
# в масштабе 1280x720 и растягивается на экран (settings_manager.gd). Поэтому у текста размера 12
# пиксель буквы на 1920x1080 — ровно 2 пикселя экрана, а на 1280x720 — 1,33, и буквы неровные.
# Здесь размеры подгоняются под окно: пиксель буквы — целое число пикселей экрана, ближайшее
# к задуманному. Задуманные размеры — те, что сохранены в UI/Theme (их видно в редакторе)

signal sizes_changed

const PIXELS_PER_EM: float = 9.0
const THEME: Theme = preload("res://UI/Theme/ui_theme.tres")
const TEXT: LabelSettings = preload("res://UI/Theme/text.tres")
const TITLE: LabelSettings = preload("res://UI/Theme/title.tres")
# Заголовок поля ввода (имя сети) — тип в теме
const TITLE_LINE_EDIT: StringName = &"TitleLineEdit"

var base_text_size: int = 12
var base_title_size: int = 18
# Пиксель буквы в единицах интерфейса: по нему подбирают размер иконки в тексте
var text_pixel: float = base_text_size / PIXELS_PER_EM
var title_pixel: float = base_title_size / PIXELS_PER_EM

func _ready() -> void:
	base_text_size = TEXT.font_size
	base_title_size = TITLE.font_size
	get_window().size_changed.connect(_update_sizes)
	_update_sizes()

func _update_sizes() -> void:
	var window: Window = get_window()
	var scale: float = window.get_final_transform().get_scale().x
	# Свёрнутое окно
	if scale <= 0.0:
		return
	var text_pixels: int = maxi(roundi(base_text_size / PIXELS_PER_EM * scale), 1)
	# Заголовок всегда крупнее текста
	var title_pixels: int = maxi(roundi(base_title_size / PIXELS_PER_EM * scale), text_pixels + 1)
	# Буквы рисуются под масштаб окна. Но буква с пикселем чуть больше одного пикселя экрана
	# (1366x768) рисуется с потерями: тонкие столбцы пропадают, «d» становится «c».
	# Тогда шрифт рисуется как при 1280x720, а растягивается уже готовым: пара столбцов
	# выйдет на пиксель толще, зато ни один не пропадёт
	var raster_scale: float = scale
	if text_pixels == 1 and not is_equal_approx(scale, roundf(scale)):
		raster_scale = 1.0
	var oversampling: float = 0.0 if raster_scale == scale else raster_scale
	# Окно сообщает о смене и этой настройки — не меняем её зря, иначе зациклимся
	if window.oversampling_override != oversampling:
		window.oversampling_override = oversampling
	text_pixel = text_pixels / raster_scale
	title_pixel = title_pixels / raster_scale
	var text_size: int = _get_font_size(text_pixel)
	var title_size: int = _get_font_size(title_pixel)
	# Константу менять нельзя, а сам ресурс — можно
	var text_settings: LabelSettings = TEXT
	var title_settings: LabelSettings = TITLE
	var theme: Theme = THEME
	text_settings.font_size = text_size
	title_settings.font_size = title_size
	theme.default_font_size = text_size
	theme.set_font_size("font_size", TITLE_LINE_EDIT, title_size)
	sizes_changed.emit()

# Размер шрифта целый, поэтому на некоторых масштабах (2560x1440, 1600x900) пиксель буквы
# всё же чуть дробный. Округляем вверх: пусть изредка столбец буквы на пиксель шире, чем уже
func _get_font_size(pixel: float) -> int:
	return ceili(pixel * PIXELS_PER_EM - 0.01)
