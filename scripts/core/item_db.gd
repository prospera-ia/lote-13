extends RefCounted
## Carrega o banco de itens e os perfis de dono a partir dos arquivos JSON em data/.
## Lógica pura, sem depender de cena: pode ser usada em testes sem abrir o jogo.

const DEFAULT_ITEMS_PATH := "res://data/items.json"
const DEFAULT_PROFILES_PATH := "res://data/owner_profiles.json"

var items: Array = []
var profiles: Dictionary = {}
var _items_by_tag: Dictionary = {}


func load_from(items_path: String = DEFAULT_ITEMS_PATH, profiles_path: String = DEFAULT_PROFILES_PATH) -> bool:
	var items_data = _read_json(items_path)
	var profiles_data = _read_json(profiles_path)
	if items_data == null or profiles_data == null:
		return false
	items = items_data.get("items", [])
	profiles.clear()
	for profile in profiles_data.get("profiles", []):
		profiles[profile["id"]] = profile
	_index_by_tag()
	return not items.is_empty() and not profiles.is_empty()


func items_with_tag(tag: String) -> Array:
	return _items_by_tag.get(tag, [])


func get_profile(profile_id: String) -> Dictionary:
	return profiles.get(profile_id, {})


func _index_by_tag() -> void:
	_items_by_tag.clear()
	for item in items:
		for tag in item.get("tags", []):
			if not _items_by_tag.has(tag):
				_items_by_tag[tag] = []
			_items_by_tag[tag].append(item)


func _read_json(path: String):
	if not FileAccess.file_exists(path):
		push_error("Arquivo não encontrado: %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("JSON inválido em: %s" % path)
		return null
	return data
