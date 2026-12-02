extends RefCounted
## Leitura de arquivos JSON de data/. Devolve {} se o arquivo faltar ou estiver inválido.


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Arquivo não encontrado: %s" % path)
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("JSON inválido em: %s" % path)
		return {}
	return data
