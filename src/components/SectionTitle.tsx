export function SectionTitle({
  eyebrow,
  title,
  description,
}: {
  eyebrow: string;
  title: string;
  description?: string;
}) {
  return (
    <div className="mb-5">
      <p className="font-serifCn text-xs uppercase tracking-[0.24em] text-dusk-500">{eyebrow}</p>
      <h2 className="mt-2 font-serifCn text-2xl text-dusk-800">{title}</h2>
      {description ? <p className="mt-2 max-w-2xl text-sm leading-6 text-dusk-600">{description}</p> : null}
    </div>
  );
}
