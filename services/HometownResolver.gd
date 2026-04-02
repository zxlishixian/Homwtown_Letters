## 本地家乡上下文解析器
## 根据省市县输入匹配预设或生成通用默认上下文
class_name HometownResolver

# 快速匹配表（已知家乡的预设数据）
static var _quick_knowledge: Dictionary = {
	"湖南省|郴州市|资兴市": SeedData.DEFAULT_RESOLVED_CONTEXT,
}


static func resolve(input: Dictionary) -> Dictionary:
	var province: String = str(input.get("province", SeedData.DEFAULT_HOMETOWN_INPUT.province)).strip_edges()
	var city: String = str(input.get("city", SeedData.DEFAULT_HOMETOWN_INPUT.city)).strip_edges()
	var county: String = str(input.get("county", SeedData.DEFAULT_HOMETOWN_INPUT.county)).strip_edges()

	if province == "":
		province = SeedData.DEFAULT_HOMETOWN_INPUT.province
	if city == "":
		city = SeedData.DEFAULT_HOMETOWN_INPUT.city
	if county == "":
		county = SeedData.DEFAULT_HOMETOWN_INPUT.county

	var normalized := {"province": province, "city": city, "county": county}
	var key := "%s|%s|%s" % [province, city, county]

	if _quick_knowledge.has(key):
		var matched: Dictionary = _quick_knowledge[key].duplicate(true)
		matched["input"] = normalized
		matched["hometownName"] = province.replace("省", "") + city.replace("市", "") + county
		matched["seedMatched"] = true
		return matched

	# 未匹配预设 → 生成通用默认值
	var hometown_name := province.replace("省", "") + city.replace("市", "") + county
	return {
		"input": normalized,
		"hometownName": hometown_name,
		"geographicIdentity": "%s所在的熟人社会与日常地景" % county,
		"landmarks": ["%s老街" % county, "%s学校附近" % county, "%s常见水岸或广场" % city],
		"cultureKeywords": ["家常烟火", "地方口音", "放学路", "晚饭灯光", "熟人问候"],
		"sceneryTraits": ["节奏偏慢", "黄昏感明显", "街巷易留下记忆", "天气和气味容易被记住"],
		"customs": ["遇见熟人会停下来问一句近况", "常在街边小店留下生活痕迹"],
		"atmosphereStyle": ["温软", "内敛", "带一点旧照片感"],
		"seedMatched": false,
	}
