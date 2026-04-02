## 故乡来信 — Seed 常量
## 种子数据常量（用于离线回退与默认值）
extends Node

# ─── 默认家乡输入 ───
var DEFAULT_HOMETOWN_INPUT := {
	"province": "湖南省",
	"city": "郴州市",
	"county": "资兴市",
}

# ─── 每日行动选择 ───
var DEFAULT_DAILY_CHOICES: Array[Dictionary] = [
	{"id": "look-lake", "label": "去湖边看看", "prompt": "替我去湖边站一会儿，听听风和水声。", "effectTag": "lake"},
	{"id": "visit-school", "label": "走小学那条路", "prompt": "替我走一遍放学时常走的那条路。", "effectTag": "school"},
	{"id": "bring-umbrella", "label": "带上伞", "prompt": "今天把伞带上，雨来了也不要急。", "effectTag": "umbrella"},
	{"id": "bring-camera", "label": "带旧相机", "prompt": "带着旧相机，把今天的光记下来。", "effectTag": "camera"},
	{"id": "bring-snack", "label": "带点小零食", "prompt": "口袋里装一点零食，路过小店时慢慢吃。", "effectTag": "snack"},
	{"id": "leave-message", "label": "留一句话", "prompt": "我在外面很好，也还是会想起这里。", "effectTag": "message"},
	{"id": "fly-kite", "label": "带风筝去", "prompt": "如果风合适，就去空一点的地方把风筝放起来。", "effectTag": "kite"},
	{"id": "bring-notebook", "label": "带上笔记本", "prompt": "把想起来的小事记在本子里。", "effectTag": "notebook"},
]

# ─── 默认已解析家乡上下文 ───
var DEFAULT_RESOLVED_CONTEXT := {
	"input": DEFAULT_HOMETOWN_INPUT,
	"hometownName": "湖南郴州资兴",
	"geographicIdentity": "湘南山水之间的小城，湖雾与街灯并存",
	"landmarks": ["东江湖", "老街", "小学门口的路", "沿湖堤岸", "巷口小店", "桥边夜色"],
	"cultureKeywords": ["湘南", "湖雾", "烟火气", "小城方言", "放学铃声", "街边粉面"],
	"sceneryTraits": ["蓝天很亮", "湖边风轻", "树很绿", "街道不宽但熟悉", "山水近人"],
	"customs": ["喜欢用熟人称呼打招呼", "早餐热乎简简单单", "白天爱在街边慢慢走"],
	"atmosphereStyle": ["清爽", "明亮", "夏天的小城日常"],
	"seedMatched": true,
}

# ─── 默认家乡档案（完整） ───
var DEFAULT_HOMETOWN_PROFILE := {
	"hometownName": "湖南郴州资兴",
	"province": "湖南省",
	"city": "郴州市",
	"county": "资兴市",
	"shortDescription": "这是一座有湖、有老街、有放学路的小城。夏天的时候树很绿，天很亮，很多普通日子都会被记很久。",
	"atmosphereKeywords": ["夏天", "小城白天", "树影", "蓝天", "街边日常", "轻松"],
	"landmarks": ["东江湖", "老街", "沿湖步道", "小学门前", "小店门口", "河桥尽头"],
	"placesForDailyScenes": [
		{"name": "东江湖白天", "kind": "lake", "description": "太阳出来以后，湖边风很轻，栏杆摸起来还有一点凉。", "unlockHint": "总会在天气好的时候想去。"},
		{"name": "老街中午", "kind": "street", "description": "中午的老街不吵，店门口会有人坐着吃粉。", "unlockHint": "白天最容易路过这里。"},
		{"name": "小学放学路", "kind": "school", "description": "放学以后树影很长，走到转角就能看见熟悉的小路。", "unlockHint": "选择与童年有关的行动可解锁。"},
		{"name": "小店门口", "kind": "shop", "description": "玻璃门上有手印，冰柜一直响，门口总有人停一下。", "unlockHint": "带点零食时更容易遇见。"},
		{"name": "湖边树下", "kind": "lake", "description": "天气热的时候，坐在树下看湖面会很舒服。", "unlockHint": "偏爱湖边会更早出现。"},
		{"name": "小城午后", "kind": "town", "description": "太阳有点晒，但街上还是慢慢的，像一整个普通又舒服的下午。", "unlockHint": "连续几天进入游戏后解锁。"},
		{"name": "桥边白天", "kind": "bridge", "description": "桥上风大一点，栏杆边能看见亮亮的水面。", "unlockHint": "天气好的白天常常会遇到。"},
		{"name": "旧巷转角", "kind": "alley", "description": "转角有旧墙和树影，夏天的时候总有人在这里说话。", "unlockHint": "留下一句话时更容易触发。"},
	],
	"localCulture": [
		"湘南口味偏鲜辣，街边粉面和小炒都带着家常热气。",
		"方言里常带一点软糯的尾音，像熟人之间随口说出来的话。",
		"湖与城靠得很近，白天能看见亮水面、树影和慢慢走路的人。",
	],
	"dialectHints": ["莫急，慢慢来。", "去哪里咯。", "今天有点热。", "吃了没。"],
	"postcardThemes": [
		"今天又去湖边了", "放学以后", "老街中午", "树下坐了一会儿", "桥上的风",
		"小店门口", "有人用方言打招呼", "中午那碗粉", "天很蓝", "沿街慢慢走",
	],
	"visualStyleHints": ["bright summer daytime", "small town in southern China", "lake side", "pixel art 2D RPG", "light and fresh atmosphere", "daily life scene", "soft sunlight", "gentle breeze"],
	"memoryTags": ["东江湖", "老街", "小学", "方言", "小城烟火", "湖边风", "冰柜", "旧巷"],
}

# ─── 每日事件种子（fallback 文案） ───
var DAILY_EVENT_SEEDS: Array[String] = [
	"中午又去湖边站了一会儿，风不大，水面一直很亮。",
	"老街那家小店今天还是开着，门口坐了两个人在聊天。",
	"放学那条路树影很长，我走得慢了一点。",
	"湖边有人在拍照，我就站旁边看了一会儿。",
	"巷口有人用方言喊我，我回头的时候差点笑出来。",
	"中午有点热，我在树下坐了挺久。",
	"桥边风比街上大一点，站一会儿就凉快了。",
	"突然下了一阵小雨，还好今天带了伞。",
	"路过小店的时候，我买了一个以前常吃的东西。",
	"下午天很蓝，窗边那块光照了很久。",
	"今天街上挺安静的，大家都走得不快。",
	"湖边石阶还是有点潮，我坐着听了一会儿人说话。",
	"小学门口散场以后，我又沿着那条路走回去了。",
	"巷子里有饭菜香，我在路口站了一下。",
	"下午风舒服一点，老街门口有人坐着聊天。",
]

# ─── 明信片主题种子 ───
var POSTCARD_THEME_SEEDS: Array[String] = [
	"今天又去湖边了",
	"中午路过老街",
	"我走了那条老路",
	"今天有点热",
	"桥边风挺舒服",
	"巷口又遇到熟人",
	"我看了小学门口",
	"小店还开着",
	"东江湖今天很亮",
	"刚好听见一句方言",
]

# ─── 天气 / 季节 / 时段 / 心情种子 ───
var WEATHERS: Array[String] = ["晴", "有风", "微热", "刚下过一点雨", "云很白"]
var SEASONS: Array[String] = ["春末", "初夏", "盛夏", "夏末"]
var TIMES_OF_DAY: Array[String] = ["上午", "中午", "下午", "下午"]
var MOODS: Array[String] = ["挺放松的", "有点想你", "心情不错", "安安静静的"]

# ─── 明信片正文种子（fallback） ───
var POSTCARD_BODY_SEEDS: Array[String] = [
	"今天去湖边了。\n水有点凉。\n我没下去。\n站了一会就回来了。",
	"中午路过老街。\n我去小店门口看了下。\n里面人不多。\n我就走了。",
	"今天经过小学门口。\n刚好有人放学。\n我走得慢一点。\n又多看了一会。",
	"湖边树下很凉快。\n我坐了一下。\n旁边有人说话。\n我一直在听。",
	"下午有点热。\n我在路口买了吃的。\n拿着走了一段。\n差点掉地上。",
	"刚刚走到桥边。\n风比街上大。\n我站了一会儿。\n头发都乱了。",
	"巷口有人说方言。\n我一下就听出来了。\n他声音挺大。\n我回头看了看。",
	"我去小店买东西了。\n冰柜还是很响。\n我拿了以前常吃的那个。\n味道还是差不多。",
]
