import { DEFAULT_DAILY_CHOICES } from "@/data/seed";
import { readJsonFile, writeJsonFile } from "@/lib/storage";
import { generatePostcardImage } from "@/services/imageModel";
import { getSettings } from "@/services/settingsService";
import { generateDailyScene, generatePostcardText } from "@/services/textModel";
import {
  DailyChoice,
  DailyState,
  GeneratedDailyPackage,
  HometownProfile,
  PlayerProfile,
  Postcard,
} from "@/types";

const PLAYER_FILE = "player.json";

export async function getPlayerProfile() {
  return readJsonFile<PlayerProfile | null>(PLAYER_FILE, null);
}

export async function savePlayerProfile(profile: PlayerProfile) {
  await writeJsonFile(PLAYER_FILE, profile);
  return profile;
}

export async function initializeGame(params: {
  hometownInput: PlayerProfile["hometownInput"];
  hometownProfile: HometownProfile;
}) {
  const profile: PlayerProfile = {
    hometownInput: params.hometownInput,
    hometownProfile: params.hometownProfile,
    currentDay: 0,
    preferences: {
      favoritePlaces: [],
      chosenItems: [],
    },
    unlockedPlaces: params.hometownProfile.placesForDailyScenes.slice(0, 3).map((place) => place.name),
    collectedPostcards: [],
  };

  await savePlayerProfile(profile);
  return profile;
}

function buildPostcardId(dayIndex: number) {
  return `postcard-${dayIndex}-${Date.now()}`;
}

function updatePreferenceState(player: PlayerProfile, action?: DailyChoice) {
  if (!action) return player.preferences;

  const chosenItems = player.preferences.chosenItems.slice(-5);
  chosenItems.push(action.label);
  const favoritePlaces =
    action.effectTag === "lake" || action.effectTag === "school"
      ? Array.from(new Set([...player.preferences.favoritePlaces, action.label]))
      : player.preferences.favoritePlaces;

  return {
    ...player.preferences,
    chosenItems,
    favoritePlaces,
    lastMessage: action.effectTag === "message" ? action.prompt : player.preferences.lastMessage,
  };
}

function unlockPlaces(player: PlayerProfile, dayIndex: number, action?: DailyChoice) {
  const unlocked = new Set(player.unlockedPlaces);
  const available = player.hometownProfile.placesForDailyScenes;

  available.slice(0, Math.min(available.length, 3 + Math.floor(dayIndex / 2))).forEach((place) => {
    unlocked.add(place.name);
  });

  if (action?.effectTag === "school") {
    const match = available.find((place) => place.kind === "school");
    if (match) unlocked.add(match.name);
  }

  if (action?.effectTag === "lake") {
    available.filter((place) => place.kind === "lake").forEach((place) => unlocked.add(place.name));
  }

  return Array.from(unlocked);
}

export async function simulateNextDay(actionId?: string): Promise<GeneratedDailyPackage> {
  const player = await getPlayerProfile();

  if (!player) {
    throw new Error("还没有初始化游戏。");
  }

  const dayIndex = player.currentDay + 1;
  const action = DEFAULT_DAILY_CHOICES.find((choice) => choice.id === actionId);
  const settings = await getSettings();

  const dailyText = await generateDailyScene({
    settings: settings.textModel,
    profile: player.hometownProfile,
    dayIndex,
    action,
    lastMessage: player.preferences.lastMessage,
  });

  const postcardText = await generatePostcardText({
    settings: settings.textModel,
    profile: player.hometownProfile,
    currentPlace: dailyText.currentPlace,
    mood: dailyText.mood,
    weather: dailyText.weather,
    timeOfDay: dailyText.timeOfDay,
    eventSummary: dailyText.eventSummary,
    imagePrompt: dailyText.imagePrompt,
  });

  const imageResult = await generatePostcardImage(settings.imageModel, postcardText.imagePrompt);
  const postcardId = buildPostcardId(dayIndex);

  const postcard: Postcard = {
    id: postcardId,
    title: postcardText.title,
    body: postcardText.body,
    place: dailyText.currentPlace,
    mood: dailyText.mood,
    timeOfDay: dailyText.timeOfDay,
    weather: dailyText.weather,
    tags: postcardText.tags,
    imagePrompt: postcardText.imagePrompt,
    imageUrl: imageResult.imageUrl,
    createdAt: new Date().toISOString(),
  };

  const dailyState: DailyState = {
    dayIndex,
    weather: dailyText.weather,
    season: dailyText.season,
    timeOfDay: dailyText.timeOfDay,
    currentPlace: dailyText.currentPlace,
    mood: dailyText.mood,
    eventSummary: dailyText.eventSummary,
    playerAction: action,
    postcardId,
    culturalSnippet: dailyText.culturalSnippet,
    imagePrompt: postcardText.imagePrompt,
    timestamp: new Date().toISOString(),
  };

  const updatedPlayer: PlayerProfile = {
    ...player,
    currentDay: dayIndex,
    latestDaily: dailyState,
    preferences: updatePreferenceState(player, action),
    unlockedPlaces: unlockPlaces(player, dayIndex, action),
    collectedPostcards: [postcard, ...player.collectedPostcards].slice(0, 30),
  };

  await savePlayerProfile(updatedPlayer);

  return {
    dailyState,
    postcard,
  };
}
