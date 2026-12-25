<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import PasswordReset from './components/PasswordReset.vue'
import CatalogPage from './CatalogPage.vue'
import TicketPage from './components/TicketPage.vue'
import PartsPage from './components/PartsPage.vue'
import NotificationPage from './components/NotificationPage.vue'
import MaintenancePage from './components/MaintenancePage.vue'
import TicketWork from './components/TicketWork.vue'
import { login, logout, session } from './auth/session'
const { user, notice, revision } = session
const route = ref(location.hash.slice(1) || '/assets')
const resetRoute = computed(() => route.value.split('?')[0] || '/login')
const resetToken = computed(() => new URLSearchParams(route.value.split('?')[1] || '').get('token') || '')
const email = ref('')
const password = ref('')
const error = ref('')
const busy = ref(false)
let request: AbortController | undefined
const canManage = computed(() => user.value?.role === 'ADMIN' || user.value?.role === 'TECH')
function navigate(path: string) { location.hash = path; route.value = path }
function onHash() { route.value = location.hash.slice(1) || '/assets' }
window.addEventListener('hashchange', onHash)
watch(user, value => {
  password.value = ''; email.value = ''; error.value = ''
  if (!value && !['/forgot-password', '/reset-password'].includes(resetRoute.value)) { request?.abort(); history.replaceState(null, '', location.pathname + '#/login'); route.value = '/login' }
  else if (value) navigate('/assets')
}, { immediate: true })
async function submit() {
  if (busy.value) return
  busy.value = true; error.value = ''
  const controller = new AbortController(); request = controller
  const timeout = setTimeout(() => controller.abort(), 15000)
  try { await login(email.value, password.value, controller.signal) }
  catch (cause) { error.value = cause instanceof Error && cause.name !== 'AbortError' ? cause.message : 'Kết nối bị gián đoạn. Vui lòng thử lại.' }
  finally { clearTimeout(timeout); busy.value = false; password.value = '' }
}
onBeforeUnmount(() => { request?.abort(); window.removeEventListener('hashchange', onHash) })
</script>

<template>
  <header class="topbar">
    <span class="brand">Quản lý thiết bị</span>
    <nav v-if="user" class="account-nav" aria-label="Điều hướng tài khoản">
      <a href="#/assets">Danh mục</a>
      <a href="#/notifications">Hộp thư</a>
      <a href="#/tickets">Báo hỏng và phiếu của tôi</a>
      <a v-if="canManage" href="#/parts">Linh kiện và tồn kho</a><a v-if="canManage" href="#/manage">Chỉnh sửa thiết bị</a>
      <a v-if="canManage" href="#/work">{{user.role==='ADMIN'?'Phân công phiếu':'Phiếu được giao'}}</a>
      <a v-if="canManage" href="#/maintenance">Lịch bảo trì</a>
      <span>{{ user.fullName }} · {{ user.role }}</span>
      <button @click="logout('Bạn đã đăng xuất.')">Đăng xuất</button>
    </nav>
  </header>
  <PasswordReset v-if="resetRoute === '/forgot-password' || resetRoute === '/reset-password'" :key="route" :confirm="resetRoute === '/reset-password'" :token="resetToken" />
  <main v-else-if="!user" class="login-page">
    <section class="panel login-card" aria-labelledby="login-title">
      <h1 id="login-title">Đăng nhập</h1>
      <p>Đăng nhập để tra cứu và quản lý thiết bị theo quyền được cấp.</p>
      <p v-if="notice" role="status">{{ notice }}</p>
      <p v-if="error" role="alert">{{ error }}</p>
      <form @submit.prevent="submit">
        <label>Email<input v-model="email" type="email" autocomplete="username" required maxlength="254" :disabled="busy" /></label>
        <label>Mật khẩu<input v-model="password" type="password" autocomplete="current-password" required maxlength="72" :disabled="busy" /></label>
        <button type="submit" :disabled="busy">{{ busy ? 'Đang đăng nhập…' : 'Đăng nhập' }}</button>
      </form>
      <p><a href="#/forgot-password">Quên mật khẩu?</a></p>
    </section>
  </main>
  <main v-else-if="(route === '/manage' || route === '/work' || route === '/parts' || route === '/maintenance') && !canManage">
    <section class="panel denied" role="alert"><h1>Không đủ quyền truy cập</h1><p>Trang chỉnh sửa chỉ dành cho ADMIN và TECH.</p><a href="#/assets">Về danh mục</a></section>
  </main>
  <NotificationPage v-else-if="route === '/notifications'" :key="revision" />
  <MaintenancePage v-else-if="route === '/maintenance' && canManage" :key="revision" />
  <PartsPage v-else-if="route === '/parts' && canManage" :key="revision" /><TicketWork v-else-if="route === '/work' && canManage" :key="revision" />
  <TicketPage v-else-if="route === '/tickets'" :key="revision" />
  <CatalogPage v-else-if="route === '/assets' || route === '/manage'" :key="`${revision}-${route}`" :can-edit="route === '/manage' && canManage" />
  <main v-else><h1>Không tìm thấy trang</h1><a href="#/assets">Về danh mục</a></main>
</template>

<style>
.account-nav { display: flex; gap: 18px; align-items: center; flex-wrap: wrap; }
.account-nav a { color: white; }
.login-page { max-width: 520px; }
.login-card, .denied { padding: 32px; }
.login-card form { display: grid; gap: 22px; margin-top: 24px; }
.login-card [role="alert"] { color: #a33030; }
@media (max-width: 680px) { .topbar { align-items: start; flex-direction: column; } }
</style>
