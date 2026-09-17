/** Map the old marketing `/docs#…` hash to a canonical Talivo legal path. */
export function legalPathFromDocsHash(hash) {
  const h = String(hash || "")
    .replace(/^#/, "")
    .trim()
    .toLowerCase();
  if (h === "terms" || h === "terms-and-conditions") {
    return "/talivo/terms/";
  }
  return "/talivo/privacy/";
}
