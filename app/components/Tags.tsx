export function Tags({
  items,
  label,
}: {
  items: readonly string[];
  label?: string;
}) {
  return (
    <ul className="tags" aria-label={label}>
      {items.map((item) => (
        <li key={item} className="tag">
          {item}
        </li>
      ))}
    </ul>
  );
}
