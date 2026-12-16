class_name SkinCatalog
extends RefCounted
## Character-only skin catalog and runtime palette-swap cache.
##
## "default" returns the original survivor_frames.tres and icon_survivor.png
## untouched. All other skins remap jacket, scarf/accent, and lower-gear hues
## while preserving dark outlines, bright highlights, hair, and natural skin
## tones, then cache the generated SpriteFrames and portrait textures statically.

const DEFAULT_SKIN_ID: String = "default"

const DEFAULT_FRAMES: SpriteFrames = preload("res://resources/player/survivor_frames.tres")
const DEFAULT_PORTRAIT: Texture2D = preload("res://assets/sprites/icon_survivor.png")
const SURVIVOR_SHEET: Texture2D = preload("res://assets/sprites/survivor_sheet.png")

const FRAME_SIZE: int = 68
const SHEET_COLS: int = 4

const ANIM_DEFS: Array[Dictionary] = [
	{"name": &"idle", "row": 0, "fps": 6.0},
	{"name": &"run_down", "row": 1, "fps": 8.0},
	{"name": &"run_up", "row": 2, "fps": 8.0},
	{"name": &"run_left", "row": 3, "fps": 8.0},
	{"name": &"run_right", "row": 4, "fps": 8.0},
]

const SKINS: Array[Dictionary] = [
	{
		"id": "default",
		"name": "SURVIVOR",
		"cost": 0,
		"description": "Classic wasteland jacket and field gear.",
		"palette": {},
	},
	{
		"id": "hazmat",
		"name": "HAZMAT OPS",
		"cost": 5,
		"description": "High-vis hazard yellow jacket & dark slate gear.",
		"palette": {
			"jacket_dark": Color("#9c7608"),
			"jacket_mid": Color("#e8be1c"),
			"jacket_light": Color("#fff066"),
			"accent_dark": Color("#242c36"),
			"accent_mid": Color("#3d4a59"),
			"accent_light": Color("#607287"),
			"gear_tint": Color("#303a47"),
			"gear_strength": 0.45,
		},
	},
	{
		"id": "arctic",
		"name": "ARCTIC RECON",
		"cost": 10,
		"description": "Crisp winter white & ice-blue coat.",
		"palette": {
			"jacket_dark": Color("#6b99c4"),
			"jacket_mid": Color("#badcf5"),
			"jacket_light": Color("#f2f9ff"),
			"accent_dark": Color("#234d75"),
			"accent_mid": Color("#478ac4"),
			"accent_light": Color("#8ec9f5"),
			"gear_tint": Color("#5b7c9c"),
			"gear_strength": 0.45,
		},
	},
	{
		"id": "crimson",
		"name": "CRIMSON RAIDER",
		"cost": 15,
		"description": "Deep crimson jacket & gold trim.",
		"palette": {
			"jacket_dark": Color("#63101a"),
			"jacket_mid": Color("#b81f31"),
			"jacket_light": Color("#ed4c5c"),
			"accent_dark": Color("#8c610d"),
			"accent_mid": Color("#dba323"),
			"accent_light": Color("#ffe36e"),
			"gear_tint": Color("#3b232a"),
			"gear_strength": 0.40,
		},
	},
	{
		"id": "viper",
		"name": "SHADOW VIPER",
		"cost": 25,
		"description": "Dark charcoal stealth suit & emerald accents.",
		"palette": {
			"jacket_dark": Color("#1a2026"),
			"jacket_mid": Color("#2e3842"),
			"jacket_light": Color("#4d5c6b"),
			"accent_dark": Color("#0d5c3a"),
			"accent_mid": Color("#1bb873"),
			"accent_light": Color("#61f7b1"),
			"gear_tint": Color("#182126"),
			"gear_strength": 0.55,
		},
	},
	{
		"id": "golden",
		"name": "GOLDEN ACE",
		"cost": 40,
		"description": "Royal gold & bronze champion gear.",
		"palette": {
			"jacket_dark": Color("#8f5f0c"),
			"jacket_mid": Color("#e0a61f"),
			"jacket_light": Color("#ffe673"),
			"accent_dark": Color("#5c3214"),
			"accent_mid": Color("#a35b24"),
			"accent_light": Color("#d98b43"),
			"gear_tint": Color("#4f3822"),
			"gear_strength": 0.40,
		},
	},
]

static var _frames_cache: Dictionary = {}
static var _portrait_cache: Dictionary = {}
static var _sheet_cache: Dictionary = {}


static func get_all_skins() -> Array[Dictionary]:
	return SKINS


static func get_skin_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry in SKINS:
		ids.append(str(entry["id"]))
	return ids


static func has_skin(skin_id: String) -> bool:
	for entry in SKINS:
		if str(entry["id"]) == skin_id:
			return true
	return false


static func get_skin(skin_id: String) -> Dictionary:
	for entry in SKINS:
		if str(entry["id"]) == skin_id:
			return entry
	return SKINS[0]


static func get_cost(skin_id: String) -> int:
	return int(get_skin(skin_id).get("cost", 0))


static func get_sprite_frames(skin_id: String) -> SpriteFrames:
	var resolved_id: String = skin_id if has_skin(skin_id) else DEFAULT_SKIN_ID
	if resolved_id == DEFAULT_SKIN_ID:
		return DEFAULT_FRAMES
	if _frames_cache.has(resolved_id):
		return _frames_cache[resolved_id] as SpriteFrames

	var sheet_tex: Texture2D = _get_sheet_texture(resolved_id)
	if sheet_tex == null:
		return DEFAULT_FRAMES

	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")

	for anim_def in ANIM_DEFS:
		var anim_name: StringName = anim_def["name"]
		var row: int = int(anim_def["row"])
		var fps: float = float(anim_def["fps"])
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, fps)
		frames.set_animation_loop(anim_name, true)
		for col in range(SHEET_COLS):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet_tex
			atlas.region = Rect2(
				float(col * FRAME_SIZE),
				float(row * FRAME_SIZE),
				float(FRAME_SIZE),
				float(FRAME_SIZE)
			)
			frames.add_frame(anim_name, atlas, 1.0)

	_frames_cache[resolved_id] = frames
	return frames


static func get_portrait_texture(skin_id: String) -> Texture2D:
	var resolved_id: String = skin_id if has_skin(skin_id) else DEFAULT_SKIN_ID
	if resolved_id == DEFAULT_SKIN_ID:
		return DEFAULT_PORTRAIT
	if _portrait_cache.has(resolved_id):
		return _portrait_cache[resolved_id] as Texture2D

	var palette: Dictionary = get_skin(resolved_id).get("palette", {})
	var recolored: Texture2D = _recolor_texture(DEFAULT_PORTRAIT, palette, true)
	if recolored == null:
		return DEFAULT_PORTRAIT

	_portrait_cache[resolved_id] = recolored
	return recolored


## Where the face ends in each waking-up pose (the first is lying down). Scarf
## and boot colours only apply below it, so they never tint the skin.
const WAKE_FACE_BOTTOM: Array[int] = [164, 136, 112, 118, 85, 46]


## The cutscenes' detailed poses in the skin's colours, with where the face ends in
## each pose. Hair and trousers are left as is.
static func get_wake_texture(skin_id: String, source: Texture2D, face_bottoms: Array[int] = WAKE_FACE_BOTTOM) -> Texture2D:
	var palette: Dictionary = get_skin(skin_id).get("palette", {})
	return _recolor_texture(source, palette, false, face_bottoms)


static func _get_sheet_texture(skin_id: String) -> Texture2D:
	if _sheet_cache.has(skin_id):
		return _sheet_cache[skin_id] as Texture2D
	var palette: Dictionary = get_skin(skin_id).get("palette", {})
	var recolored: Texture2D = _recolor_texture(SURVIVOR_SHEET, palette, false)
	if recolored != null:
		_sheet_cache[skin_id] = recolored
	return recolored


static func _recolor_texture(source_tex: Texture2D, palette: Dictionary, is_portrait: bool, face_bottoms: Array[int] = []) -> Texture2D:
	if source_tex == null or palette.is_empty():
		return source_tex
	var src_img: Image = source_tex.get_image()
	if src_img == null:
		return source_tex

	var img: Image = src_img.duplicate() as Image
	if img == null:
		return source_tex
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var jacket_dark: Color = palette["jacket_dark"]
	var jacket_mid: Color = palette["jacket_mid"]
	var jacket_light: Color = palette["jacket_light"]
	var accent_dark: Color = palette["accent_dark"]
	var accent_mid: Color = palette["accent_mid"]
	var accent_light: Color = palette["accent_light"]
	var gear_tint: Color = palette["gear_tint"]
	var gear_strength: float = float(palette.get("gear_strength", 0.4))

	var width: int = img.get_width()
	var height: int = img.get_height()
	var jacket_min_y: int = 23 if is_portrait else 20
	var scarf_min_y: int = 20 if is_portrait else 22
	var gear_min_y: int = 26 if is_portrait else 26

	if not face_bottoms.is_empty():
		jacket_min_y = 0
		gear_min_y = height

	for y in range(height):
		var local_y: int = y if is_portrait or not face_bottoms.is_empty() else (y % FRAME_SIZE)
		for x in range(width):
			if not face_bottoms.is_empty():
				scarf_min_y = face_bottoms[x * face_bottoms.size() / width]
			var px: Color = img.get_pixel(x, y)
			if px.a < 0.05:
				continue

			var v: float = px.v
			var s: float = px.s
			# Preserve dark pixel-art outlines and white highlights / cuffs / eyes.
			if v < 0.14 or (s < 0.14 and v > 0.68):
				continue

			var h: float = px.h

			# 1. Olive-green jacket (H ~ 39 deg..117 deg) — completely disjoint from face skin tones.
			if local_y >= jacket_min_y and h >= 0.108 and h <= 0.325 and s >= 0.15 and v <= 0.88:
				var t: float = clampf((v - 0.17) / 0.34, 0.0, 1.0)
				var remapped: Color = _sample_ramp(jacket_dark, jacket_mid, jacket_light, t)
				remapped.a = px.a
				img.set_pixel(x, y, remapped)
				continue

			# 2. Scarf / trim accents below face (darker warm brown, leaving bright peach hands/face untouched).
			if local_y >= scarf_min_y and (h <= 0.08 or h >= 0.92) and s >= 0.32 and v >= 0.16 and v <= 0.50:
				var t_acc: float = clampf((v - 0.16) / 0.32, 0.0, 1.0)
				var remapped_acc: Color = _sample_ramp(accent_dark, accent_mid, accent_light, t_acc)
				remapped_acc.a = px.a
				img.set_pixel(x, y, remapped_acc)
				continue

			# 3. Cool slate lower gear / pants (strictly below hair/head).
			if local_y >= gear_min_y and s <= 0.30 and v >= 0.16 and v <= 0.55 and h >= 0.35 and h <= 0.78:
				var lum: float = clampf(v / 0.36, 0.45, 1.35)
				var tinted := Color(
					clampf(gear_tint.r * lum, 0.0, 1.0),
					clampf(gear_tint.g * lum, 0.0, 1.0),
					clampf(gear_tint.b * lum, 0.0, 1.0),
					px.a
				)
				img.set_pixel(x, y, px.lerp(tinted, gear_strength))

	return ImageTexture.create_from_image(img)


static func _sample_ramp(dark: Color, mid: Color, light: Color, t: float) -> Color:
	if t <= 0.5:
		return dark.lerp(mid, t * 2.0)
	return mid.lerp(light, (t - 0.5) * 2.0)
