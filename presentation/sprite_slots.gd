class_name SpriteSlots
extends RefCounted

## Local-import sprite slots (names from the web slot list). Files live in
## user://sprites/<slot>.png on the player's machine, never in the repo;
## missing slots fall back to procedural actors.

const SLOTS := [
	"dragon", "dragon_fire", "dragon_frost", "dragon_bone", "dragon_green", "dragon_ancient",
	"ogre", "turtle", "bat", "ghost", "spider", "squirrel", "dino", "bee",
	"goblin", "goblin_shaman", "orc", "orc_shaman", "troll", "wolf",
	"skeleton", "zombie", "necromancer", "druid", "succubus", "villager",
	"vfx_fire", "vfx_frost", "vfx_lightning", "vfx_heal",
	"doll_body", "doll_head", "doll_armor", "doll_weapon", "doll_shield",
]
const LOCAL_DIR := "user://sprites"
static var _palettes_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}

static func local_path(slot: String) -> String:
	return LOCAL_DIR + "/" + slot + ".png"

static func has_local_sprite(slot: String) -> bool:
	return slot in SLOTS and FileAccess.file_exists(local_path(slot))

static func load_local_sprite(slot: String) -> Texture2D:
	if not has_local_sprite(slot):
		return null
	var image := Image.load_from_file(local_path(slot))
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)

## Map an enemy/NPC form to its local sprite slot ("" = procedural only).
static func slot_for_form(form: String) -> String:
	var normalized := form.to_lower().replace("-", "_").replace(" ", "_")
	if normalized in SLOTS:
		return normalized
	match normalized:
		"shaman":
			return "goblin_shaman"
		"human", "npc", "elder", "merchant":
			return "villager"
	return ""

## Owner/grade recolored local sprite. Exact path: indexed sidecar
## (<slot>.indices.json from extraction) through the human.pal owner
## table (band only) and/or the grade palette; fallback: procedural
## owner tint of the PNG. Cached per slot/owner/grade.
static func load_local_sprite_recolored(slot: String, owner: int, grade: int) -> Texture2D:
	var key := "%s|%d|%d" % [slot, owner, grade]
	if _texture_cache.has(key):
		return _texture_cache[key]
	var texture := _build_recolored(slot, owner, grade)
	_texture_cache[key] = texture
	return texture

static func _palettes() -> Dictionary:
	if not _palettes_cache.is_empty():
		return _palettes_cache
	var path := LOCAL_DIR + "/palettes.json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			_palettes_cache = parsed
	return _palettes_cache

static func _build_recolored(slot: String, owner: int, grade: int) -> Texture2D:
	var base := load_local_sprite(slot)
	if base == null:
		return null
	var want_owner := owner > 0
	var want_grade := grade > 1
	if not want_owner and not want_grade:
		return base
	var sidecar_path := LOCAL_DIR + "/" + slot + ".indices.json"
	if FileAccess.file_exists(sidecar_path):
		var sidecar: Variant = JSON.parse_string(FileAccess.get_file_as_string(sidecar_path))
		if typeof(sidecar) == TYPE_DICTIONARY and sidecar.has("indices"):
			var width := int(sidecar.get("width", 0))
			var height := int(sidecar.get("height", 0))
			var indices := PackedByteArray()
			for value in sidecar.get("indices", []):
				indices.append(int(value) & 0xff)
			var alpha: PackedByteArray = PackedByteArray()
			for value in sidecar.get("alpha", []):
				alpha.append(int(value) & 0xff)
			if width > 0 and height > 0 and indices.size() == width * height:
				var palettes := _palettes()
				var base_palette: Array = sidecar.get("base_palette", [])
				var grade_tables: Dictionary = palettes.get("grade", {})
				var grade_file: String = _rom_formats().grade_palette_file(grade)
				if want_grade and grade_tables.has(grade_file):
					base_palette = grade_tables[grade_file]
				var owner_palette: Array = []
				var owner_tables: Array = palettes.get("owner", [])
				if want_owner and not owner_tables.is_empty():
					owner_palette = owner_tables[((owner - 1) % 16 + 16) % 16]
				var rgba: PackedByteArray = _rom_formats().recolor_indexed(indices, alpha, base_palette, owner_palette)
				return ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba))
	if want_owner:
		var image := base.get_image()
		if image != null and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			var tinted: PackedByteArray = _rom_formats().tint_owner_rgba(image.get_data(), owner - 1)
			return ImageTexture.create_from_image(Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, tinted))
	return base

## Alpha-derived shadow (sheared silhouette) / contour textures for a
## local sprite, cached. Contour is our selection aid (the original
## brightened on hover instead — see docs/THIRD_PARTY_SOURCES.md).
static func silhouette_texture(slot: String, owner: int, grade: int, kind: String) -> Texture2D:
	var key := "%s|%d|%d|%s" % [slot, owner, grade, kind]
	if _texture_cache.has(key):
		return _texture_cache[key]
	var texture: Texture2D = null
	var base := load_local_sprite_recolored(slot, owner, grade)
	if base != null:
		var image := base.get_image()
		if image != null and not image.is_empty():
			image.convert(Image.FORMAT_RGBA8)
			var width := image.get_width()
			var height := image.get_height()
			var alpha: PackedByteArray = _rom_formats().alpha_from_rgba(image.get_data())
			if kind == "shadow":
				var rgba: PackedByteArray = _rom_formats().shadow_rgba_sheared(alpha, width, height)
				var out_width: int = rgba.size() / maxi(1, height * 4)
				texture = ImageTexture.create_from_image(Image.create_from_data(out_width, height, false, Image.FORMAT_RGBA8, rgba))
			else:
				var rgba2: PackedByteArray = _rom_formats().contour_rgba(alpha, width, height, Color8(250, 204, 21))
				texture = ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba2))
	_texture_cache[key] = texture
	return texture

## Lazy load: rom_formats preloads this file for the slot list, so a
## preload here would be a cycle.
static func _rom_formats() -> GDScript:
	return load("res://content/rom_formats.gd")
