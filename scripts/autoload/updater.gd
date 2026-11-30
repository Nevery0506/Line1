extends Node
## 자동 업데이트 (Autoload "Updater").
## 게임을 켜면 GitHub Releases에서 최신 버전을 확인하고, 새 버전이 있으면 UI에 알린다.
## 플레이어가 동의하면 설치 파일을 받아 SHA-256을 검증한 뒤 조용히 설치하고, 설치가 끝나면 게임이 다시 켜진다.
##
## 동작 조건: Windows로 내보낸(export) 빌드 + 프로젝트 설정 line1/updater/enabled = true
## 스팀판처럼 플랫폼이 업데이트를 맡는 경우에는 enabled를 false로 두고 내보낸다.

signal update_available(info: Dictionary)
signal download_progress(ratio: float)
signal update_failed(message: String)

const SETTING_ENABLED := "line1/updater/enabled"
const SETTING_REPO := "line1/updater/github_repo"
const INSTALLED_MARKER := "installed.txt"  ## 설치 프로그램이 함께 설치하는 표시 파일
const INSTALLER_ARGS := ["/SILENT", "/SP-", "/NOCANCEL", "/SUPPRESSMSGBOXES"]

var current_version: String = "0.0.0"
var latest: Dictionary = {}
var dismissed: bool = false   ## 이번 실행 중 "나중에"를 눌렀는지
var downloading: bool = false

var _checked := false
var _http: HTTPRequest


func _ready() -> void:
	current_version = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	_http.use_threads = true
	add_child(_http)


func _process(_delta: float) -> void:
	if downloading and _http.get_body_size() > 0:
		download_progress.emit(float(_http.get_downloaded_bytes()) / float(_http.get_body_size()))


func is_supported() -> bool:
	return bool(ProjectSettings.get_setting(SETTING_ENABLED, false)) \
			and OS.has_feature("windows") and OS.has_feature("template")


## 설치 프로그램으로 설치한 빌드인지 (압축판이면 false → 다운로드 페이지만 열어 준다)
func is_installed_build() -> bool:
	return FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join(INSTALLED_MARKER))


func repo() -> String:
	return str(ProjectSettings.get_setting(SETTING_REPO, ""))


## 실행당 한 번만 확인한다. 실패해도 조용히 넘어간다(오프라인 등).
func check_for_updates() -> void:
	if _checked or not is_supported() or repo().is_empty():
		return
	_checked = true
	var body := await _get_text("https://api.github.com/repos/%s/releases/latest" % repo())
	if body.is_empty():
		return
	var info := UpdateInfo.from_release(JSON.parse_string(body), current_version, repo())
	if info.is_empty():
		return
	latest = info
	update_available.emit(info)


func dismiss() -> void:
	dismissed = true


## 새 버전 설치. 설치판이면 받아서 설치하고 게임을 종료, 압축판이면 다운로드 페이지를 연다.
func download_and_install() -> void:
	if latest.is_empty() or downloading:
		return
	if not is_installed_build():
		OS.shell_open(latest["page_url"])
		return
	downloading = true

	var sums := await _get_text(latest["checksums_url"])
	var expected := UpdateInfo.find_checksum(sums, latest["installer_name"])
	if expected.is_empty():
		_fail("업데이트 파일의 검증 정보(SHA256SUMS.txt)를 가져오지 못했습니다.")
		return

	var dir := OS.get_user_data_dir().path_join("updates")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(latest["installer_name"])
	_http.download_file = path
	var err := _http.request(latest["installer_url"], _headers())
	if err != OK:
		_http.download_file = ""
		_fail("다운로드를 시작하지 못했습니다. (%s)" % error_string(err))
		return
	var result: Array = await _http.request_completed
	_http.download_file = ""
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		_fail("다운로드에 실패했습니다. 인터넷 연결을 확인해 주세요.")
		return

	if FileAccess.get_sha256(path).to_lower() != expected:
		DirAccess.remove_absolute(path)
		_fail("내려받은 파일이 손상되었거나 올바르지 않습니다. 다시 시도해 주세요.")
		return

	download_progress.emit(1.0)
	var pid := OS.create_process(path, INSTALLER_ARGS)
	if pid <= 0:
		_fail("설치 프로그램을 실행하지 못했습니다.")
		return
	get_tree().quit()  # 설치 프로그램이 파일을 덮어쓸 수 있도록 종료. 설치 후 게임이 다시 실행된다.


func _get_text(url: String) -> String:
	var err := _http.request(url, _headers())
	if err != OK:
		return ""
	var result: Array = await _http.request_completed
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		return ""
	return (result[3] as PackedByteArray).get_string_from_utf8()


func _headers() -> PackedStringArray:
	return PackedStringArray([
		"User-Agent: Line1-Game-Updater",
		"Accept: application/vnd.github+json",
	])


func _fail(message: String) -> void:
	downloading = false
	push_warning("[업데이트] " + message)
	update_failed.emit(message)
