import { readonly, ref } from 'vue'

export interface User { id: string; email: string; fullName: string; role: 'ADMIN' | 'TECH' | 'USER' }
const user = ref<User | null>(null)
const notice = ref('')
const revision = ref(0)
let token = ''
let expiresAt = 0
let timer: ReturnType<typeof setTimeout> | undefined
export const session = { user: readonly(user), notice: readonly(notice), revision: readonly(revision) }

export function logout(message = '') {
  clearTimeout(timer)
  token = ''; expiresAt = 0; user.value = null; notice.value = message; revision.value++
}
export async function login(email: string, password: string, signal: AbortSignal) {
  const current = revision.value
  const response = await fetch('/api/auth/login', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }), signal,
  })
  if (!response.ok) throw new Error(response.status === 401
    ? 'Email hoặc mật khẩu không đúng, hoặc tài khoản đã bị khóa.' : 'Không thể đăng nhập. Vui lòng kiểm tra thông tin và thử lại.')
  const data = await response.json()
  if (signal.aborted || current !== revision.value) throw new DOMException('Cancelled', 'AbortError')
  if (!data.accessToken || !data.user || !['ADMIN', 'TECH', 'USER'].includes(data.user.role)
    || !Number.isFinite(data.expiresIn) || data.expiresIn <= 0) throw new Error('Phản hồi đăng nhập không hợp lệ.')
  clearTimeout(timer)
  token = data.accessToken; expiresAt = Date.now() + data.expiresIn * 1000
  notice.value = ''; user.value = data.user; revision.value++
  timer = setTimeout(() => logout('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'), Math.min(data.expiresIn * 1000, 2147483647))
}

export async function apiFetch(path: string, options: RequestInit = {}) {
  if (!path.startsWith('/api/')) throw new Error('Đường dẫn API không hợp lệ.')
  if (!token || Date.now() >= expiresAt) {
    logout('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.')
    throw new Error('Vui lòng đăng nhập lại.')
  }
  const current = revision.value
  const headers = new Headers(options.headers)
  headers.set('Authorization', `Bearer ${token}`)
  const response = await fetch(path, { ...options, headers, redirect: 'error' })
  if (current !== revision.value) throw new DOMException('Session changed', 'AbortError')
  if (response.status === 401) {
    logout('Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.')
    throw new Error('Vui lòng đăng nhập lại.')
  }
  if (response.status === 403) throw new Error('Bạn không có quyền thực hiện thao tác này với tài nguyên đã chọn.')
  return response
}
