class_name ErrorLog
extends Logger
## Registro de falhas: guarda os erros do jogo em user://erros.log, sem
## enviar nada para fora do aparelho. Também percebe quando o jogo fechou
## sozinho na sessão anterior. O jogador pode copiar o relatório em Ajustes.

const PATH := "user://erros.log"
const OPEN_FLAG := "user://sessao_aberta"
const MAX_LINES := 300

static var _mutex := Mutex.new()
static var _writing := false


## Chamar no início do jogo.
static func start() -> ErrorLog:
	if FileAccess.file_exists(OPEN_FLAG):
		write("O jogo fechou de forma inesperada na sessão anterior.")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OPEN_FLAG))
	var f := FileAccess.open(OPEN_FLAG, FileAccess.WRITE)
	if f:
		f.store_string(str(Time.get_unix_time_from_system()))
	var logger := ErrorLog.new()
	OS.add_logger(logger)
	return logger


## Chamar quando o jogo fecha ou vai para o fundo (o Android pode encerrar
## apps em segundo plano, e isso não é falha).
static func stop() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OPEN_FLAG))


## Chamar quando o jogo volta para a frente.
static func resume() -> void:
	var f := FileAccess.open(OPEN_FLAG, FileAccess.WRITE)
	if f:
		f.store_string(str(Time.get_unix_time_from_system()))


static func write(text: String) -> void:
	if _writing:
		return
	_mutex.lock()
	_writing = true
	var lines := read_lines()
	lines.append("%s  %s" % [Time.get_datetime_string_from_system(false, true), text.strip_edges()])
	if lines.size() > MAX_LINES:
		lines = lines.slice(lines.size() - MAX_LINES)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
	_writing = false
	_mutex.unlock()


static func read_lines() -> PackedStringArray:
	if not FileAccess.file_exists(PATH):
		return PackedStringArray()
	var txt := FileAccess.get_file_as_string(PATH).strip_edges()
	return PackedStringArray() if txt == "" else txt.split("\n")


static func count() -> int:
	return read_lines().size()


static func clear() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Relatório para copiar e mandar: versão, aparelho e os últimos erros.
static func report(last := 60) -> String:
	var head := "Jade Lantern %s · %s %s · %s · %s" % [
		ProjectSettings.get_setting("application/config/version", "?"), OS.get_name(), OS.get_version(),
		OS.get_model_name(), RenderingServer.get_video_adapter_name()]
	var lines := read_lines()
	if lines.size() > last:
		lines = lines.slice(lines.size() - last)
	return head + "\n" + ("\n".join(lines) if not lines.is_empty() else "(sem erros)")


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_WARNING:
		return
	var what := rationale if rationale != "" else code
	write("ERRO %s (%s:%d %s)" % [what, file.get_file(), line, function])


func _log_message(_message: String, _error: bool) -> void:
	pass
