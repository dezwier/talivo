import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const src = path.resolve(__dirname, '../../api/assets/images/languages')
const dest = path.resolve(__dirname, '../public/language-flags')

if (!fs.existsSync(src)) {
  console.warn(`language flags source missing: ${src}`)
  process.exit(0)
}

fs.mkdirSync(dest, { recursive: true })
let count = 0
for (const name of fs.readdirSync(src)) {
  if (!name.endsWith('.png')) continue
  fs.copyFileSync(path.join(src, name), path.join(dest, name))
  count += 1
}
console.log(`Synced ${count} language flags to public/language-flags/`)
