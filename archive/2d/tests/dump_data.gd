extends SceneTree
## 모든 데이터 리소스의 값을 글로 쏟아 낸다. check_export.sh가 내보내기 전후를 비교할 때 쓴다.


func _initialize() -> void:
	for r: Resource in Db.STAGES + Db.HEROES + Db.MONSTERS:
		_dump(r, str(r.id))
	quit()


func _dump(value: Variant, at: String) -> void:
	if value is Resource and value.get_script() != null:
		for p: Dictionary in value.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_dump(value.get(p.name), "%s.%s" % [at, p.name])
	elif value is Array:
		print("%s: %d개" % [at, value.size()])
		for i in value.size():
			_dump(value[i], "%s[%d]" % [at, i])
	else:
		print("%s = %s" % [at, value.resource_path if value is Resource else value])
