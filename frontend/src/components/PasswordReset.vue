<script setup lang="ts">
import { onBeforeUnmount, ref } from 'vue'
import { logout } from '../auth/session'
const props = defineProps<{ confirm: boolean; token: string }>()
const email = ref(''), password = ref(''), repeated = ref('')
const error = ref(''), message = ref(''), busy = ref(false), done = ref(false)
let request: AbortController | undefined
async function submit() {
  if (busy.value || done.value) return
  error.value = ''; message.value = ''
  if (props.confirm && password.value !== repeated.value) { error.value = 'Hai mật khẩu chưa trùng khớp.'; return }
  if (props.confirm && new TextEncoder().encode(password.value).length > 72) { error.value = 'Mật khẩu tối đa 72 byte UTF-8.'; return }
  const controller = new AbortController(); request = controller
  const timer = setTimeout(() => controller.abort(), 15000)
  busy.value = true
  try {
    const response = await fetch(`/api/auth/password-reset/${props.confirm ? 'confirm' : 'request'}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, signal: controller.signal,
      body: JSON.stringify(props.confirm ? { token: props.token, password: password.value } : { email: email.value }),
    })
    const data = await response.json()
    if (!response.ok) throw new Error(data.message || 'Không thể xử lý yêu cầu. Vui lòng thử lại.')
    if (props.confirm) {
      password.value = ''; repeated.value = ''; done.value = true
      // Password change invalidates existing JWTs; clear the current browser session too.
      logout('Đã đặt lại mật khẩu. Vui lòng đăng nhập bằng mật khẩu mới.')
      history.replaceState(null, '', location.pathname + '#/login')
      window.dispatchEvent(new HashChangeEvent('hashchange'))
    } else { message.value = data.message }
  } catch (cause) {
    error.value = cause instanceof Error && cause.name !== 'AbortError' ? cause.message : 'Kết nối bị gián đoạn. Vui lòng thử lại.'
  } finally { clearTimeout(timer); busy.value = false }
}
onBeforeUnmount(() => { request?.abort(); password.value = ''; repeated.value = '' })
</script>

<template>
  <main class="login-page">
    <section class="panel login-card">
      <h1>{{ confirm ? 'Đặt mật khẩu mới' : 'Quên mật khẩu' }}</h1>
      <p>{{ confirm ? 'Liên kết có hiệu lực 15 phút và chỉ dùng được một lần.' : 'Nhập email tài khoản để nhận liên kết đặt lại mật khẩu.' }}</p>
      <p v-if="error" role="alert">{{ error }}</p>
      <p v-if="message" role="status">{{ message }}</p>
      <p v-if="confirm && !token" role="alert">Liên kết thiếu mã đặt lại. Hãy yêu cầu liên kết mới.</p>
      <form v-else @submit.prevent="submit">
        <template v-if="confirm">
          <label>Mật khẩu mới<input v-model="password" type="password" autocomplete="new-password" minlength="8" maxlength="72" required :disabled="busy" /></label>
          <label>Nhập lại mật khẩu mới<input v-model="repeated" type="password" autocomplete="new-password" minlength="8" maxlength="72" required :disabled="busy" /></label>
        </template>
        <label v-else>Email tài khoản<input v-model="email" type="email" autocomplete="email" maxlength="254" required :disabled="busy" /></label>
        <button type="submit" :disabled="busy || done">{{ busy ? 'Đang xử lý…' : confirm ? 'Lưu mật khẩu mới' : 'Gửi liên kết' }}</button>
      </form>
      <p><a href="#/forgot-password" v-if="confirm">Yêu cầu liên kết mới</a></p>
      <a href="#/login">Về đăng nhập</a>
    </section>
  </main>
</template>
