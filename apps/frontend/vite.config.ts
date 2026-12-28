import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [react()],
  // La estación de GLP va en un iframe que VERTEX lee: debe venir del mismo origen que la página
  server: { proxy: { '/api/gas': 'http://localhost:3200' } },
})
