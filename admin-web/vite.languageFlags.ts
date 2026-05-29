import fs from 'node:fs'
import path from 'node:path'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { fileURLToPath } from 'node:url'
import type { Plugin, PreviewServer, ViteDevServer } from 'vite'

const __dirname = path.dirname(fileURLToPath(import.meta.url))

export const LANGUAGE_FLAGS_SRC = path.resolve(__dirname, '../api/assets/images/languages')
export const LANGUAGE_FLAGS_PUBLIC = path.resolve(__dirname, 'public/language-flags')

function serveLanguageFlags(req: IncomingMessage, res: ServerResponse, rootDir: string) {
  const reqPath = (req.url ?? '/').split('?')[0]
  const base = path.basename(reqPath)
  if (!base.endsWith('.png')) {
    res.statusCode = 404
    res.end()
    return
  }
  const file = path.join(rootDir, base)
  if (!file.startsWith(rootDir) || !fs.existsSync(file)) {
    res.statusCode = 404
    res.end()
    return
  }
  res.statusCode = 200
  res.setHeader('Content-Type', 'image/png')
  res.setHeader('Cache-Control', 'public, max-age=86400')
  fs.createReadStream(file).pipe(res)
}

function attachFlagsMiddleware(server: ViteDevServer | PreviewServer, rootDir: string) {
  server.middlewares.use('/language-flags', (req, res, next) => {
    try {
      serveLanguageFlags(req, res, rootDir)
    } catch {
      next()
    }
  })
}

function syncFlagsToPublic() {
  if (!fs.existsSync(LANGUAGE_FLAGS_SRC)) {
    return
  }
  fs.mkdirSync(LANGUAGE_FLAGS_PUBLIC, { recursive: true })
  for (const name of fs.readdirSync(LANGUAGE_FLAGS_SRC)) {
    if (!name.endsWith('.png')) continue
    fs.copyFileSync(path.join(LANGUAGE_FLAGS_SRC, name), path.join(LANGUAGE_FLAGS_PUBLIC, name))
  }
}

/** Serve teaching-language flags from repo api/assets (not deployed on Railway volume). */
export function languageFlagsPlugin(): Plugin {
  return {
    name: 'language-flags',
    configureServer(server) {
      attachFlagsMiddleware(server, LANGUAGE_FLAGS_SRC)
    },
    configurePreviewServer(server) {
      syncFlagsToPublic()
      attachFlagsMiddleware(server, LANGUAGE_FLAGS_PUBLIC)
    },
    buildStart() {
      syncFlagsToPublic()
    },
  }
}
