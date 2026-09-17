import { defineConfig } from "astro/config";
import tailwind from "@astrojs/tailwind";

function astroBase(raw) {
  const value = (raw || "").trim();
  if (!value || value === "/") return "/";
  return `/${value.replace(/^\/+|\/+$/g, "")}`;
}

export default defineConfig({
  site: process.env.PUBLIC_SITE_URL || "https://talivo.org",
  base: astroBase(process.env.PUBLIC_BASE_PATH),
  integrations: [tailwind({ applyBaseStyles: false })],
});
