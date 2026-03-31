import {
  DailyChoice,
  HometownInput,
  HometownProfile,
  ResolvedHometownContext,
} from "@/types";

export const DEFAULT_HOMETOWN_INPUT: HometownInput = {
  province: "湖南省",
  city: "郴州市",
  county: "资兴市",
};

export const DEFAULT_DAILY_CHOICES: DailyChoice[] = [
  { id: "look-lake", label: "去湖边看看", prompt: "替我去湖边站一会儿，听听风和水声。", effectTag: "lake" },
  { id: "visit-school", label: "走小学那条路", prompt: "替我走一遍放学时常走的那条路。", effectTag: "school" },
  { id: "bring-umbrella", label: "带上伞", prompt: "今天把伞带上，雨来了也不要急。", effectTag: "umbrella" },
  { id: "bring-camera", label: "带旧相机", prompt: "带着旧相机，把今天的光记下来。", effectTag: "camera" },
  { id: "bring-snack", label: "带点小零食", prompt: "口袋里装一点零食，路过小店时慢慢吃。", effectTag: "snack" },
  { id: "leave-message", label: "留一句话", prompt: "我在外面很好，也还是会想起这里。", effectTag: "message" },
  { id: "fly-kite", label: "带风筝去", prompt: "如果风合适，就去空一点的地方把风筝放起来。", effectTag: "kite" },
  { id: "bring-notebook", label: "带上笔记本", prompt: "把想起来的小事记在本子里。", effectTag: "notebook" },
];

export const DEFAULT_RESOLVED_CONTEXT: ResolvedHometownContext = {
  input: DEFAULT_HOMETOWN_INPUT,
  hometownName: "湖南郴州资兴",
  geographicIdentity: "湘南山水之间的小城，湖雾与街灯并存",
  landmarks: ["东江湖", "老街", "小学门口的路", "沿湖堤岸", "巷口小店", "桥边夜色"],
  cultureKeywords: ["湘南", "湖雾", "烟火气", "小城方言", "放学铃声", "街边粉面"],
  sceneryTraits: ["清晨有雾", "傍晚灯光偏暖", "湖风轻", "街道不宽但熟悉", "山水近人"],
  customs: ["喜欢用熟人称呼打招呼", "早餐热乎简简单单", "夜晚爱在街边慢慢走"],
  atmosphereStyle: ["温软", "克制", "带一点旧时光的颗粒感"],
  seedMatched: true,
};

export const DEFAULT_HOMETOWN_PROFILE: HometownProfile = {
  hometownName: "湖南郴州资兴",
  province: "湖南省",
  city: "郴州市",
  county: "资兴市",
  shortDescription:
    "这是一座把湖雾、老街、放学路和晚饭灯光揉在一起的小城。你离开之后，仍有一个模糊的年少身影留在那里，替你慢慢长大。",
  atmosphereKeywords: ["湖雾", "小城黄昏", "街灯", "方言余温", "慢慢走", "旧时光"],
  landmarks: ["东江湖", "老街", "沿湖步道", "小学门前", "晚市小店", "河桥尽头"],
  placesForDailyScenes: [
    { name: "东江湖晨雾", kind: "lake", description: "雾从水面慢慢起来，像一句还没说完的话。", unlockHint: "总会在清晨想起。" },
    { name: "老街傍晚", kind: "street", description: "招牌亮起来以后，老街开始有了回声。", unlockHint: "黄昏时最容易收到来信。" },
    { name: "小学放学路", kind: "school", description: "书包带子轻轻晃，脚步会自动走向熟悉的转角。", unlockHint: "选择与童年有关的行动可解锁。" },
    { name: "小店灯光", kind: "shop", description: "暖黄灯落在玻璃门上，零食架像还停在旧年。", unlockHint: "带点零食时更容易遇见。" },
    { name: "湖边清风", kind: "lake", description: "风比话更轻，吹过时像有人回应。", unlockHint: "偏爱湖边会更早出现。" },
    { name: "小城黄昏", kind: "town", description: "晚饭前的街道最像一封还没寄出的明信片。", unlockHint: "连续几天进入游戏后解锁。" },
    { name: "桥边夜色", kind: "bridge", description: "桥边站一会儿，水和灯都在往回看。", unlockHint: "晚上常常会遇到。" },
    { name: "旧巷转角", kind: "alley", description: "转角处总有人喊出熟悉的口音。", unlockHint: "留下一句话时更容易触发。" },
  ],
  localCulture: [
    "湘南口味偏鲜辣，街边粉面和小炒都带着家常热气。",
    "方言里常带一点软糯的尾音，像熟人之间留的余地。",
    "湖与城靠得很近，日常里有明显的水气、雾气和傍晚的回声。",
  ],
  dialectHints: ["莫急，慢慢来。", "去哪里咯。", "今朝风蛮轻。", "吃了没。"],
  postcardThemes: [
    "湖上晨雾",
    "放学以后",
    "老街灯亮",
    "口袋里的糖纸",
    "风从桥上过",
    "小店门口的停顿",
    "没说完的方言",
    "黄昏里的晚饭香",
    "旧相机里的湖",
    "沿街走回童年",
  ],
  visualStyleHints: ["像旧明信片", "暖棕与湖青", "轻微颗粒感", "手绘边缘", "留白", "柔焦人物"],
  memoryTags: ["东江湖", "老街", "小学", "方言", "小城烟火", "湖边风", "晚饭灯光", "旧巷"],
};

export const DAILY_EVENT_SEEDS = [
  "早晨的湖面起了雾，ta 站在栏杆边上，把手缩进袖口里。",
  "老街刚亮灯的时候，ta 在熟悉的小店门口停了一下。",
  "放学路边的树影很长，ta 走得慢，像怕惊动什么。",
  "湖边有一阵风，把旧日子的边角吹得更清楚了一点。",
  "巷口有人用方言打招呼，ta 回头时像看见了更早以前的你。",
  "晚饭前的街道有热气，ta 帮你把想念收进一盏暖灯里。",
  "小桥边的水声不大，刚好能盖住一点难过。",
  "雨点落下来时，伞面像一封被轻轻敲响的信。",
  "小店冰柜嗡嗡响着，ta 挑了一样你小时候会买的零食。",
  "黄昏把窗框染成旧照片的颜色，ta 站在里面向你挥了挥手。",
  "今天的小城很安静，像在为一封还没写完的信留出空白。",
  "湖边石阶有点潮，ta 坐了一会儿，听远处有人说笑。",
  "小学门口散场以后，ta 把书包带重新理了一下。",
  "巷子里飘来饭菜香，ta 忽然想起你总爱绕路多看一眼天色。",
  "天暗得很慢，老街的招牌一个个亮起来，像有人替你记得。"
];

export const POSTCARD_THEME_SEEDS = [
  "雾还没散的时候",
  "给你留的一阵湖风",
  "今天走了那条老路",
  "黄昏把小城抱了一下",
  "桥边的灯已经亮了",
  "巷口有人喊了你的名字",
  "我替你看了一眼小学门口",
  "傍晚的小店还认得你",
  "东江湖今天很轻",
  "把方言装进了信里"
];
