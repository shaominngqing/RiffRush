import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// Static production hosts can forward the same /api path, including WebSocket upgrades.
const proxy = {
  '/api': {
    target: process.env.RIFF_API_TARGET || 'http://127.0.0.1:8080',
    changeOrigin: true,
    ws: true,
    rewrite: (path: string) => path.replace(/^\/api/, ''),
  },
}
export default defineConfig({
  plugins: [vue()],
  server: { host: '127.0.0.1', port: 5186, proxy, fs: { allow: ['.', '../mobile/assets'] } },
  preview: { proxy },
})
