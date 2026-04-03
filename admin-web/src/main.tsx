import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { QueryClientProvider } from '@tanstack/react-query'
import './index.css'
import './themes.css'
import './lib/chartSetup'
import { bootstrapTheme } from './lib/theme'
import { queryClient } from './lib/queryClient'
import App from './App.tsx'

bootstrapTheme()

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <App />
    </QueryClientProvider>
  </StrictMode>,
)
