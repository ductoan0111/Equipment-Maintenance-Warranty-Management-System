<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref } from 'vue'
import { apiFetch } from '../auth/session'
import TicketAttachments from './TicketAttachments.vue'
import TicketClose from './TicketClose.vue'
import TicketHistory from './TicketHistory.vue'
interface Asset { id: string; code: string; name: string }
interface Ticket { version:number; id: string; assetId: string; description: string; priority: string; status: string; dueAt: string; createdAt: string }
const assets = ref<Asset[]>([]), tickets = ref<Ticket[]>([])
const search = ref(''), assetId = ref(''), description = ref(''), priority = ref('NORMAL')
const error = ref(''), listError = ref(''), assetError = ref(''), success = ref('')
const busy = ref(false), loading = ref(false), searching = ref(false), page = ref(0), totalPages = ref(0)
const lifetime = new AbortController()
let searchRequest: AbortController | undefined
let listRequest: AbortController | undefined
async function read(response: Response) {
  const data = await response.json()
  if (!response.ok) throw new Error(data.message || 'Không thực hiện được yêu cầu.')
  return data
}
function message(cause: unknown) { return cause instanceof Error ? cause.message : 'Không kết nối được máy chủ.' }
async function searchAssets() {
  searchRequest?.abort(); const controller = new AbortController(); searchRequest = controller
  searching.value = true; assetError.value = ''; assetId.value = ''; assets.value = []
  try {
    const data = await read(await apiFetch(`/api/assets?status=ACTIVE&size=50&code=${encodeURIComponent(search.value.trim())}`, { signal: controller.signal }))
    if (!controller.signal.aborted) assets.value = data.items
  } catch (cause) { if (!controller.signal.aborted) assetError.value = message(cause) }
  finally { if (!controller.signal.aborted) searching.value = false }
}
async function load() {
  listRequest?.abort(); const controller = new AbortController(); listRequest = controller
  loading.value = true; listError.value = ''
  try {
    const data = await read(await apiFetch(`/api/tickets/mine?page=${page.value}&size=10`, { signal: controller.signal }))
    if (!controller.signal.aborted) { tickets.value = data.items; totalPages.value = data.totalPages }
  } catch (cause) { if (!controller.signal.aborted) listError.value = message(cause) }
  finally { if (!controller.signal.aborted) loading.value = false }
}
async function submit() {
  if (busy.value) return
  if (!description.value.trim()) { error.value = 'Vui lòng mô tả sự cố.'; return }
  busy.value = true; error.value = ''; success.value = ''
  try {
    const data = await read(await apiFetch('/api/tickets', { method: 'POST', signal: lifetime.signal,
      headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ assetId: assetId.value, description: description.value.trim(), priority: priority.value }) }))
    if (lifetime.signal.aborted) return
    success.value = `Đã gửi báo hỏng. Mã phiếu: ${data.id}`
    description.value = ''; assetId.value = ''; priority.value = 'NORMAL'; page.value = 0
    await Promise.all([load(), searchAssets()])
  } catch (cause) { if (!lifetime.signal.aborted) error.value = message(cause) }
  finally { busy.value = false }
}
function changePage(delta: number) { page.value += delta; void load() }
function date(value: string) { return new Date(value).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' }) }
const labels: Record<string, string> = { NEW: 'Mới tiếp nhận', IN_PROGRESS: 'Đang xử lý', UNDER_WARRANTY: 'Chờ bảo hành', PENDING_CONFIRMATION: 'Chờ xác nhận', CLOSED: 'Đã đóng' }
onMounted(() => { void searchAssets(); void load() })
onBeforeUnmount(() => { lifetime.abort(); searchRequest?.abort(); listRequest?.abort() })
</script>

<template>
  <main class="ticket-page">
    <h1>Báo hỏng thiết bị</h1>
    <p>Chọn thiết bị đang hoạt động và mô tả sự cố để gửi yêu cầu xử lý.</p>
    <section class="panel ticket-form">
      <form class="asset-search" @submit.prevent="searchAssets">
        <label>Tìm mã thiết bị<input v-model="search" maxlength="30" placeholder="Ví dụ: PC-010" :disabled="busy" /></label>
        <button :disabled="searching || busy">{{ searching ? 'Đang tìm…' : 'Tìm thiết bị' }}</button>
      </form>
      <p v-if="assetError" role="alert">{{ assetError }}</p>
      <p v-else-if="!searching && !assets.length">Không có thiết bị hoạt động phù hợp.</p>
      <form class="report-form" @submit.prevent="submit">
        <label>Thiết bị<select aria-label="Thiết bị" v-model="assetId" required :disabled="busy || searching"><option value="">Chọn thiết bị</option><option v-for="asset in assets" :key="asset.id" :value="asset.id">{{ asset.code }} — {{ asset.name }}</option></select></label>
        <small>Hiển thị tối đa 50 thiết bị. Nhập mã để tìm cụ thể.</small>
        <label>Mô tả sự cố<textarea v-model="description" required maxlength="4000" rows="4" :disabled="busy" placeholder="Thiết bị gặp vấn đề gì?" /></label>
        <label>Mức ưu tiên<select v-model="priority" :disabled="busy"><option value="NORMAL">Bình thường — hạn 24 giờ</option><option value="HIGH">Cao — hạn 4 giờ</option></select></label>
        <p v-if="error" role="alert">{{ error }}</p>
        <button :disabled="busy || searching || !assetId">{{ busy ? 'Đang gửi…' : 'Gửi báo hỏng' }}</button>
      </form>
      <p v-if="success" role="status" class="ticket-success">{{ success }}</p>
    </section>
    <section aria-labelledby="my-tickets">
      <div class="ticket-heading"><h2 id="my-tickets">Phiếu của tôi</h2><button @click="load" :disabled="loading">Tải lại danh sách</button></div>
      <p v-if="loading" role="status">Đang tải phiếu…</p><p v-if="listError" role="alert">{{ listError }}</p>
      <p v-if="!loading && !listError && !tickets.length">Bạn chưa có phiếu báo hỏng.</p>
      <article v-for="ticket in tickets" :key="ticket.id" class="panel ticket-card">
        <h3>Mã phiếu: {{ ticket.id }}</h3>
        <p class="ticket-description">{{ ticket.description }}</p>
        <dl><dt>Trạng thái</dt><dd>{{ labels[ticket.status] || ticket.status }}</dd><dt>Ưu tiên</dt><dd>{{ ticket.priority === 'HIGH' ? 'Cao' : 'Bình thường' }}</dd><dt>Ngày tạo</dt><dd>{{ date(ticket.createdAt) }}</dd><dt>Hạn xử lý</dt><dd>{{ date(ticket.dueAt) }}</dd></dl>
        <TicketAttachments :ticket-id="ticket.id" />
        <TicketHistory :ticket-id="ticket.id" /><TicketClose v-if="ticket.status==='PENDING_CONFIRMATION'" :ticket-id="ticket.id" :version="ticket.version" @closed="load" />
      </article>
      <div v-if="totalPages > 1" class="ticket-heading"><button :disabled="loading || page === 0" @click="changePage(-1)">Trang trước</button><span>Trang {{ page + 1 }} / {{ totalPages }}</span><button :disabled="loading || page + 1 >= totalPages" @click="changePage(1)">Trang sau</button></div>
    </section>
  </main>
</template>

<style scoped>
.ticket-page { max-width: 900px; }
.ticket-form, .ticket-card { padding: 24px; margin: 20px 0; }
.report-form { display: grid; gap: 16px; margin-top: 20px; }
.asset-search, .ticket-heading { display: flex; gap: 16px; align-items: end; justify-content: space-between; }
.asset-search label { flex: 1; }
textarea { font: inherit; width: 100%; box-sizing: border-box; padding: 12px; border: 1px solid #bccdd7; border-radius: 8px; resize: vertical; }
.ticket-card h3, .ticket-success { overflow-wrap: anywhere; }
.ticket-description { white-space: pre-wrap; overflow-wrap: anywhere; }
dl { display: grid; grid-template-columns: 120px 1fr; gap: 8px; } dd { margin: 0; }
[role="alert"] { color: #a33030; } .ticket-success { color: #126459; }
@media(max-width: 600px) { .ticket-form, .ticket-card { padding: 16px; } .asset-search { align-items: stretch; flex-direction: column; } .ticket-heading { flex-wrap: wrap; } }
</style>
