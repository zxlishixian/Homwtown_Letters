export interface HometownInput {
  province: string;
  city: string;
  county: string;
}

export interface HometownPlace {
  name: string;
  kind: string;
  description: string;
  unlockHint: string;
}

export interface HometownProfile {
  hometownName: string;
  province: string;
  city: string;
  county: string;
  shortDescription: string;
  atmosphereKeywords: string[];
  landmarks: string[];
  placesForDailyScenes: HometownPlace[];
  localCulture: string[];
  dialectHints: string[];
  postcardThemes: string[];
  visualStyleHints: string[];
  memoryTags: string[];
}

export interface DailyChoice {
  id: string;
  label: string;
  prompt: string;
  effectTag: string;
}

export interface DailyState {
  dayIndex: number;
  weather: string;
  season: string;
  timeOfDay: string;
  currentPlace: string;
  mood: string;
  eventSummary: string;
  playerAction?: DailyChoice;
  postcardId?: string;
  culturalSnippet?: string;
  imagePrompt?: string;
  timestamp: string;
}

export interface Postcard {
  id: string;
  title: string;
  body: string;
  place: string;
  mood: string;
  timeOfDay: string;
  weather: string;
  tags: string[];
  imagePrompt: string;
  imageUrl: string;
  createdAt: string;
}

export interface PlayerProfile {
  hometownInput: HometownInput;
  hometownProfile: HometownProfile;
  currentDay: number;
  preferences: {
    favoritePlaces: string[];
    chosenItems: string[];
    lastMessage?: string;
  };
  unlockedPlaces: string[];
  collectedPostcards: Postcard[];
  latestDaily?: DailyState;
}

export interface TextModelSettings {
  provider: string;
  baseUrl: string;
  apiKey: string;
  model: string;
  temperature?: number;
  maxTokens?: number;
  extraHeaders?: string;
}

export interface ImageModelSettings {
  provider: string;
  baseUrl: string;
  apiKey: string;
  model: string;
  imageSize?: string;
  quality?: string;
  style?: string;
}

export interface ModelSettings {
  textModel: TextModelSettings;
  imageModel: ImageModelSettings;
  updatedAt: string;
}

export interface ResolvedHometownContext {
  input: HometownInput;
  hometownName: string;
  geographicIdentity: string;
  landmarks: string[];
  cultureKeywords: string[];
  sceneryTraits: string[];
  customs: string[];
  atmosphereStyle: string[];
  seedMatched: boolean;
}

export interface GeneratedDailyPackage {
  dailyState: DailyState;
  postcard?: Postcard;
}

export interface ApiResult<T> {
  ok: boolean;
  data?: T;
  error?: string;
  detail?: string;
}
