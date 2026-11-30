class_name JsonUtil
extends RefCounted
## JSON 데이터 파일 읽기 도우미.


## 파일을 읽어 파싱한 결과를 돌려준다. 실패하면 빈 Dictionary를 돌려주고 에러를 남긴다.
static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("데이터 파일이 없습니다: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("%s:%d JSON 파싱 오류: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	return json.data
