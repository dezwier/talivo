import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import type { Plugin } from 'vite'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

export const LANGUAGE_FLAGS_SRC = path.resolve(__dirname, '../api/assets/images/languages')
export const LANGUAGE_FLAGS_PUBLIC = path.resolve(__dirname, 'public/language-flags')

export function syncLanguageFlagsToPublic(): void {
  if (!fs.existsSync(LANGUAGE_FLAGS_SRC)) {
    return
  }
  fs.mkdirSync(LANGUAGE_FLAGS_PUBLIC, { recursive: true })
  for (const name of fs.readdirSync(LANGUAGE_FLAGS_SRC)) {
    if (!name.endsWith('.png')) continue
    fs.copyFileSync(path.join(LANGUAGE_FLAGS_SRC, name), path.join(LANGUAGE_FLAGS_PUBLIC, name))
  }
}

/** Copy teaching-language flags into public/ so Vite serves /language-flags/*.png */
export function languageFlagsPlugin(): Plugin {
  return {
    name: 'language-flags',
    configureServer() {
      syncLanguageFlagsToPublic()
    },
    buildStart() {
      syncLanguageFlagsToPublic()
    },
  }
}
