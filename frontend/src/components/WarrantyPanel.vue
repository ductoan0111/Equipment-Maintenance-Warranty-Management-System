<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref } from 'vue'
import { apiFetch } from '../auth/session'
import type { Asset } from '../types/asset'
const props = defineProps<{ asset: Asset; canEdit: boolean }>()
const emit = defineEmits<{ close: []; saved: [] }>()
interface Profile {
  hasProfile: boolean; vendor: string | null; referenceNumber: string | null;
  endDate: string | null; status: 'ACTIVE' | 'EXPIRED' | 'UNKNOWN'; evaluatedOn: string;
}
const profile = ref<Profile | null>(null)
const vendor = ref('')
const referenceNumber = ref('')
const endDate = ref('')
const busy = ref(false)
const error = ref('')
const success = ref('')
let request: AbortController | undefined
const labels = { ACTIVE: 'Còn hạn', EXPIRED: 'Hết hạn', UNKNOWN: 'Chưa có thông tin' }
function dateLabel(value: string | null) {
  if (!value) return 'Chưa có thông tin'
  return value.split('-').reverse().join('/')
}
async function send(save: boolean) {
  if (busy.value || (save && !props.canEdit)) return
  busy.value = true; error.value = ''; success.value = ''
  const controller = new AbortController(); request = controller
  const timeout = setTimeout(() => controller.abort(), 15000)
  try {
    const response = await apiFetch(`/api/assets/${props.asset.id}/warranty`, {
      method: save ? 'PUT' : 'GET', signal: controller.signal,
      ...(save ? { headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ vendor: vendor.value, referenceNumber: referenceNumber.value || null, endDate: endDate.value || null }) } : {}),
    })
    const data = await response.json()
    if (!response.ok) throw new Error(data.message || 'Không thể xử lý hồ sơ bảo hành.')
    if (!Object.hasOwn(labels, data.status) || typeof data.hasProfile !== 'boolean'
      || typeof data.evaluatedOn !== 'string') throw new Error('Phản hồi hồ sơ không hợp lệ.')
    profile.value = data
    vendor.value = data.vendor || ''; referenceNumber.value = data.referenceNumber || ''; endDate.value = data.endDate || ''
    if (save) { success.value = 'Đã lưu hồ sơ bảo hành.'; emit('saved') }
  } catch (cause) {
    error.value = cause instanceof Error && cause.name !== 'AbortError' ? cause.message : 'Kết nối quá lâu. Vui lòng thử lại.'
  } finally { clearTimeout(timeout); busy.value = false }
}
onMounted(() => send(false))
onBeforeUnmount(() => request?.abort())
</script>

<template>
  <section class="warranty-panel panel" aria-labelledby="warranty-title" :aria-busy="busy">
    <div class="warranty-heading"><h2 id="warranty-title">Hồ sơ bảo hành — {{ asset.code }}</h2><button @click="emit('close')">Đóng hồ sơ</button></div>
    <p>{{ asset.name }}</p>
    <p v-if="busy" role="status">Đang xử lý hồ sơ…</p>
    <div v-if="error" role="alert"><p>{{ error }}</p><button v-if="!profile" :disabled="busy" @click="send(false)">Tải lại hồ sơ</button></div>
    <template v-if="profile">
      <p class="warranty-summary"><strong>{{ labels[profile.status] }}</strong> — Hạn bảo hành: {{ dateLabel(profile.endDate) }}<br />Nhà cung cấp: {{ profile.vendor || 'Chưa có thông tin' }}<br />Số phiếu: {{ profile.referenceNumber || 'Chưa có thông tin' }}</p>
      <p v-if="!profile.hasProfile">Thiết bị chưa có hồ sơ bảo hành. Thông tin sẽ hiển thị khi được bổ sung.</p>
      <p v-else-if="!profile.endDate">Hồ sơ chưa có ngày hết hạn nên chưa xác định được còn hạn hay hết hạn.</p>
      <form v-if="canEdit" @submit.prevent="send(true)">
        <fieldset :disabled="busy">
          <label>Nhà cung cấp<input v-model="vendor" required maxlength="150" :pattern="'.*\\S.*'" /></label>
          <label>Số phiếu bảo hành<input v-model="referenceNumber" maxlength="100" /></label>
          <label>Ngày hết hạn<input v-model="endDate" type="date" min="0001-01-01" max="9999-12-31" /></label>
          <p>Có hiệu lực đến hết ngày ghi trên hồ sơ theo giờ Việt Nam. Có thể để trống ngày nếu chưa có thông tin.</p>
          <button type="submit">{{ busy ? 'Đang lưu…' : 'Lưu bảo hành' }}</button>
        </fieldset>
      </form>
      <p v-if="success" role="status">{{ success }}</p>
      <p class="sample-note">Ngày đối chiếu: {{ dateLabel(profile.evaluatedOn) }} (giờ Việt Nam). Hồ sơ có nhãn “dữ liệu mẫu” chỉ dùng để minh họa.</p>
    </template>
  </section>
</template>

<style scoped>
.warranty-panel { padding: 24px; margin-bottom: 24px; }
.warranty-heading { display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap; }
h2 { font-size: 22px; margin: 0; }
fieldset { border: 0; padding: 0; margin: 0; display: grid; gap: 16px; }
.warranty-summary { line-height: 1.8; }
fieldset button { justify-self: start; }
</style>
