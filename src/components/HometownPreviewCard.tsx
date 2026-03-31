import { HometownProfile } from "@/types";

export function HometownPreviewCard({ profile }: { profile: HometownProfile }) {
  return (
    <div className="paper-panel rounded-[28px] p-6">
      <div className="flex flex-col gap-5 lg:flex-row lg:justify-between">
        <div className="max-w-2xl">
          <p className="text-sm text-dusk-500">{profile.province} / {profile.city} / {profile.county}</p>
          <h3 className="mt-2 font-serifCn text-3xl text-dusk-800">{profile.hometownName}</h3>
          <p className="mt-4 leading-7 text-dusk-700">{profile.shortDescription}</p>
        </div>
        <div className="window-frame grain min-h-64 flex-1 rounded-[30px] p-6 text-amber-50">
          <div className="absolute inset-x-0 bottom-0 h-28 bg-gradient-to-t from-dusk-900/45 to-transparent" />
          <div className="relative z-10">
            <p className="text-xs uppercase tracking-[0.24em] text-amber-100/80">Window Preview</p>
            <p className="mt-3 max-w-sm text-sm leading-6 text-amber-50/90">
              一个模糊、性别中性的年少身影站在窗里。雾、街灯和放学路会在这里轮流出现。
            </p>
          </div>
          <div className="absolute bottom-14 left-1/2 h-40 w-20 -translate-x-1/2 rounded-full bg-dusk-900/55 blur-[2px]" />
        </div>
      </div>

      <div className="mt-6 grid gap-4 md:grid-cols-2 xl:grid-cols-4">
        <div>
          <p className="text-sm text-dusk-500">氛围</p>
          <div className="mt-2 flex flex-wrap gap-2">
            {profile.atmosphereKeywords.map((keyword) => (
              <span key={keyword} className="rounded-full bg-dusk-100 px-3 py-1 text-sm text-dusk-700">
                {keyword}
              </span>
            ))}
          </div>
        </div>
        <div>
          <p className="text-sm text-dusk-500">地点</p>
          <ul className="mt-2 space-y-2 text-sm text-dusk-700">
            {profile.placesForDailyScenes.slice(0, 4).map((place) => (
              <li key={place.name}>{place.name}</li>
            ))}
          </ul>
        </div>
        <div>
          <p className="text-sm text-dusk-500">地方线索</p>
          <ul className="mt-2 space-y-2 text-sm text-dusk-700">
            {profile.localCulture.slice(0, 3).map((culture) => (
              <li key={culture}>{culture}</li>
            ))}
          </ul>
        </div>
        <div>
          <p className="text-sm text-dusk-500">明信片主题</p>
          <div className="mt-2 flex flex-wrap gap-2">
            {profile.postcardThemes.slice(0, 6).map((theme) => (
              <span key={theme} className="rounded-full bg-lake-100 px-3 py-1 text-sm text-lake-700">
                {theme}
              </span>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
