/** Astro `BASE_URL` with a trailing slash, except for `/`. */
export function siteBase(): string {
  const raw = import.meta.env.BASE_URL || "/";
  if (raw === "/") return "/";
  return raw.endsWith("/") ? raw : `${raw}/`;
}
