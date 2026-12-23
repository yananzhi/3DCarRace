class_name ReplayVideoExport
extends Node
## Renders the replay with Godot's fixed-rate movie writer, then transcodes its
## video and mixed audio to MP4. Only the finished file reaches the chosen path.

signal encoding
signal finished(error: String)

const RENDER_ARG := "--render-replay-video"
const FPS := 30

var _scratch := ""
var _output := ""
var _mp4 := ""
var _encoder := ""
var _pid := -1
var _is_encoding := false

static func find_encoder() -> String:
	var windows := OS.get_name() == "Windows"
	var name := "ffmpeg.exe" if windows else "ffmpeg"
	var beside_game := OS.get_executable_path().get_base_dir().path_join(name)
	if FileAccess.file_exists(beside_game):
		return beside_game
	for entry in OS.get_environment("PATH").split(";" if windows else ":", false):
		var candidate := entry.strip_edges().trim_prefix('"').trim_suffix('"').path_join(name)
		if candidate.is_absolute_path() and FileAccess.file_exists(candidate):
			return candidate
	return ""

func start(path: String, request: Dictionary, frames: int, encoder: String) -> String:
	_output = path if path.get_extension().to_lower() == "mp4" else path + ".mp4"
	_encoder = encoder
	var id := ReplayStore.new_id("replay-video")
	_scratch = OS.get_temp_dir().path_join(id)
	if DirAccess.make_dir_recursive_absolute(_scratch) != OK:
		return "无法创建视频导出目录。"
	_mp4 = _output.get_base_dir().path_join("." + id + ".mp4")
	var request_path := _scratch.path_join("request.json")
	var file := FileAccess.open(request_path, FileAccess.WRITE)
	if file == null:
		return "无法保存导出设置。"
	file.store_string(JSON.stringify(request))
	file.close()
	var args := PackedStringArray()
	if OS.has_feature("editor"):
		args.append_array(PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]))
	args.append_array(PackedStringArray([
		"--resolution", "1280x720", "--position", "-30000,-30000",
		"--write-movie", _scratch.path_join("replay.avi"), "--fixed-fps", str(FPS),
		"--quit-after", str(frames), "--log-file", _scratch.path_join("render.log"),
		"--", RENDER_ARG, request_path,
	]))
	_pid = OS.create_process(OS.get_executable_path(), args)
	return "" if _pid > 0 else "无法启动回放渲染。"

func _process(_delta: float) -> void:
	if _pid <= 0 or OS.is_process_running(_pid):
		return
	var exit_code := OS.get_process_exit_code(_pid)
	_pid = -1
	if _is_encoding:
		if exit_code != 0 or not FileAccess.file_exists(_mp4):
			_done("MP4 编码失败。请检查 FFmpeg 是否支持 H.264 和 AAC。")
		elif DirAccess.rename_absolute(_mp4, _output) != OK:
			_done("无法写入所选文件。")
		else:
			_done("")
		return
	var avi := _scratch.path_join("replay.avi")
	if exit_code != 0 or not FileAccess.file_exists(avi) or not FileAccess.file_exists(_scratch.path_join("ready")):
		_done("回放视频渲染失败。")
		return
	_is_encoding = true
	_pid = OS.create_process(_encoder, PackedStringArray([
		"-nostdin", "-loglevel", "error", "-i", avi,
		"-map", "0:v:0", "-map", "0:a:0", "-c:v", "libx264", "-preset", "veryfast",
		"-crf", "21", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k",
		"-movflags", "+faststart", _mp4,
	]))
	if _pid > 0:
		encoding.emit()
	else:
		_done("无法启动 FFmpeg。")

func cancel() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	_cleanup()

func _done(error: String) -> void:
	_cleanup()
	finished.emit(error)

func _exit_tree() -> void:
	cancel()

func _cleanup() -> void:
	if not _mp4.is_empty() and FileAccess.file_exists(_mp4):
		DirAccess.remove_absolute(_mp4)
	if not _scratch.is_empty():
		for name in ["request.json", "replay.avi", "ready", "render.log"]:
			var path := _scratch.path_join(name)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(_scratch)
