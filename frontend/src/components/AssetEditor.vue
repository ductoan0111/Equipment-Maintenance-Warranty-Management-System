<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref } from 'vue'
import { apiFetch } from '../auth/session'
import type { Asset } from '../types/asset'
const props = defineProps<{ asset: Asset }>()
const emit = defineEmits<{ close: []; saved: [] }>()
interface Detail {
  code: string; name: string; roomCode: string; status: string;
  serialNumber: string | null; warrantyEndDate: string | null; version: number;
}
const form = ref<Detail | null>(null)
const rooms = ref<{ code: string; name: string }[]>([])
const busy = ref(false)
const error = ref('')
const success = ref('')
const conflict = ref(false)
let request: AbortController | undefined
async function load() {
  if (busy.value) return
  busy.value = true; error.value = ''; success.value = ''
  const controller = new AbortController(); request = controller
  const timeout = setTimeout(() => controller.abort(), 15000)
  try {
    const [assetResponse, roomResponse] = await Promise.all([
      apiFetch(`/api/assets/${props.asset.id}`, { signal: controller.signal }),
      apiFetch('/api/rooms', { signal: controller.signal }),
    ])
    if (!assetResponse.ok || !roomResponse.ok) throw new Error('Không tải được thiết bị hoặc danh sách phòng. Hãy thử lại.')
    const detail = await assetResponse.json()
    const roomData = await roomResponse.json()
    if (!Number.isSafeInteger(detail.version) || !Array.isArray(roomData)) throw new Error('Dữ liệu trả về không hợp lệ.')
    form.value = detail; rooms.value = roomData; conflict.value = false
  } catch (cause) { showError(cause) }
  finally { clearTimeout(timeout); busy.value = false }
}
function showError(cause: unknown) {
  error.value = cause instanceof Error && cause.name !== 'AbortError'
    ? cause.message : 'Kết nối bị gián đoạn. Nội dung đang nhập được giữ lại; hãy tải lại dữ liệu để kiểm tra trước khi lưu tiếp.'
}
async function save() {
  if (busy.value || conflict.value || !form.value) return
  error.value = ''; success.value = ''
  if (![form.value.code, form.value.name, form.value.roomCode, form.value.status].every(v => v.trim())) {
    error.value = 'Vui lòng điền đủ mã, tên thiết bị, phòng và trạng thái.'; return
  }
  busy.value = true
  const controller = new AbortController(); request = controller
  const timeout = setTimeout(() => controller.abort(), 15000)
  try {
    const response = await apiFetch(`/api/assets/${props.asset.id}`, {
      method: 'PUT', headers: { 'Content-Type': 'application/json' }, signal: controller.signal,
      body: JSON.stringify({ ...form.value, serialNumber: form.value.serialNumber || null,
        warrantyEndDate: form.value.warrantyEndDate || null }),
    })
    const data = await response.json()
    if (!response.ok) {
      if (response.status === 409) conflict.value = true
      throw new Error(data.message || 'Không lưu được thiết bị. Nội dung đang nhập được giữ lại.')
    }
    form.value = data; success.value = 'Đã lưu thay đổi thiết bị.'; emit('saved')
  } catch (cause) { showError(cause) }
  finally { clearTimeout(timeout); busy.value = false }
}
onMounted(load)
onBeforeUnmount(() => request?.abort())
</script>

<template>
  <section class="editor panel" aria-labelledby="edit-title" :aria-busy="busy">
    <div class="editor-heading"><h2 id="edit-title">Chỉnh sửa thiết bị — {{ asset.code }}</h2><button :disabled="busy" @click="emit('close')">Đóng chỉnh sửa</button></div>
    <p>Các trường có dấu * là bắt buộc.</p>
    <p v-if="busy" role="status">Đang xử lý…</p>
    <div v-if="error" class="edit-error" role="alert">
      <p>{{ error }}</p>
      <p v-if="conflict">Nội dung bạn nhập vẫn được giữ ở biểu mẫu. Hãy ghi lại phần cần sửa trước khi tải bản mới; tải lại sẽ thay thế nội dung đang nhập.</p>
      <button v-if="conflict || !form" :disabled="busy" @click="load">Tải lại dữ liệu mới</button>
    </div>
    <form v-if="form" @submit.prevent="save">
      <fieldset :disabled="busy">
        <label>Mã thiết bị *<input v-model="form.code" required maxlength="30" :pattern="'.*\\S.*'" /></label>
        <label>Tên thiết bị *<input v-model="form.name" required maxlength="150" :pattern="'.*\\S.*'" /></label>
        <label>Phòng *<select v-model="form.roomCode" aria-label="Phòng *" required><option value="" disabled>Chọn phòng</option><option v-for="room in rooms" :key="room.code" :value="room.code">{{ room.code }} — {{ room.name }}</option></select></label>
        <label>Trạng thái *<select v-model="form.status" aria-label="Trạng thái *" required><option value="ACTIVE">Hoạt động</option><option value="REPORTED">Báo hỏng</option><option value="MAINTENANCE">Đang bảo trì</option></select></label>
        <label>Số sê-ri<input v-model="form.serialNumber" maxlength="100" /></label>
        <label>Ngày hết hạn bảo hành<input v-model="form.warrantyEndDate" type="date" min="0001-01-01" max="9999-12-31" /></label>
        <button type="submit" :disabled="conflict">Lưu thay đổi</button>
      </fieldset>
    </form>
    <p v-if="success" role="status">{{ success }}</p>
  </section>
</template>

<style scoped>
.editor { padding: 24px; margin-bottom: 24px; }
.editor-heading { display: flex; justify-content: space-between; gap: 16px; align-items: center; flex-wrap: wrap; }
h2 { font-size: 22px; margin: 0; }
fieldset { border: 0; padding: 0; margin: 0; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 20px; }
fieldset button { justify-self: start; }
.edit-error { border-left: 4px solid #b47316; padding: 0 16px 16px; margin-bottom: 20px; background: #fff7e7; }
@media (max-width: 680px) { fieldset { grid-template-columns: 1fr; } }
</style>
