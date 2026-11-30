class_name UpdateInfo
extends RefCounted
## GitHub Releases 응답 해석과 버전 비교 (네트워크와 무관한 순수 함수 → 테스트 가능).

const INSTALLER_SUFFIX := "_Setup.exe"
const CHECKSUMS_NAME := "SHA256SUMS.txt"


## "v1.2.3", "1.2", "1.2.3-beta" → [1, 2, 3]
static func parse_version(text: String) -> PackedInt32Array:
	var core := text.strip_edges().trim_prefix("v").trim_prefix("V").split("-")[0].split("+")[0]
	var out := PackedInt32Array([0, 0, 0])
	var parts := core.split(".")
	for i in mini(parts.size(), 3):
		out[i] = parts[i].to_int()
	return out


## a가 b보다 새 버전이면 true.
static func is_newer(a: String, b: String) -> bool:
	var va := parse_version(a)
	var vb := parse_version(b)
	for i in 3:
		if va[i] != vb[i]:
			return va[i] > vb[i]
	return false


## releases/latest 응답에서 업데이트 정보를 만든다. 현재보다 새 버전이 아니거나 형식이 맞지 않으면 빈 Dictionary.
## repo("소유자/저장소")의 Releases 주소가 아닌 다운로드 링크는 거부한다.
static func from_release(data: Variant, current_version: String, repo: String) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var release: Dictionary = data
	if release.get("draft", false) or release.get("prerelease", false):
		return {}
	var tag: String = str(release.get("tag_name", ""))
	if tag.is_empty() or not is_newer(tag, current_version):
		return {}

	var allowed_prefix := "https://github.com/%s/releases/download/" % repo
	var installer_name := ""
	var installer_url := ""
	var checksums_url := ""
	for asset: Variant in release.get("assets", []):
		if typeof(asset) != TYPE_DICTIONARY:
			continue
		var name: String = str(asset.get("name", ""))
		var url: String = str(asset.get("browser_download_url", ""))
		if not url.to_lower().begins_with(allowed_prefix.to_lower()):
			continue
		if name.ends_with(INSTALLER_SUFFIX):
			installer_name = name
			installer_url = url
		elif name == CHECKSUMS_NAME:
			checksums_url = url
	if installer_url.is_empty() or checksums_url.is_empty():
		return {}
	if installer_name.contains("/") or installer_name.contains("\\") or installer_name.contains(".."):
		return {}

	return {
		"version": tag.trim_prefix("v"),
		"notes": str(release.get("body", "")),
		"page_url": str(release.get("html_url", "https://github.com/%s/releases/latest" % repo)),
		"installer_name": installer_name,
		"installer_url": installer_url,
		"checksums_url": checksums_url,
	}


## "해시  파일명" 형식의 SHA256SUMS.txt에서 file_name의 해시(소문자)를 찾는다. 없으면 "".
static func find_checksum(text: String, file_name: String) -> String:
	for line in text.split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.size() >= 2 and parts[parts.size() - 1].trim_prefix("*") == file_name:
			var h := parts[0].to_lower()
			if h.length() == 64:
				return h
	return ""
