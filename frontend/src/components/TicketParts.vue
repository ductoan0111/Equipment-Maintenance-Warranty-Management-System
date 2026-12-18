<script setup lang="ts">
import { computed, onBeforeUnmount, ref } from 'vue'
import { apiFetch } from '../auth/session'
const props = defineProps<{ ticketId: string; assetCode: string; canIssue: boolean }>()
const emit = defineEmits<{ pending: [value: boolean] }>()
interface Part { id: string; code: string; name: string; unit: string; stock: number }
interface Cost { id: string; ticket_id: string; code: string; quantity: number; unit_price: number; line_total: number; occurred_at: string; note: string }
const opened = ref(false), busy = ref(false), error = ref(''), notice = ref('')
const parts = ref<Part[]>([]), rows = ref<Cost[]>([]), total = ref(0), scope = ref('')
const partId = ref(''), quantity = ref(1), note = ref(''), page = ref(0), count = ref(0)
const pending = ref<{ requestId: string; partId: string; quantity: number; note: string } | null>(null)
const selected = computed(() => parts.value.find(p => p.id === partId.value))
const valid = computed(() => selected.value && Number.isInteger(quantity.value) && quantity.value > 0 && quantity.value <= Math.min(selected.value.stock, 1000000))
const lifetime = new AbortController()
const money = (value: number) => Number(value).toLocaleString('vi-VN', { maximumFractionDigits: 2 }) + ' VND'
async function get(path: string) {
  const r = await apiFetch(path, { signal: lifetime.signal }); const data = await r.json()
  if (!r.ok) throw Error(data.message || 'Không tải được dữ liệu.')
  return data
}
async function refresh() {
  const [stock, costs] = await Promise.all([get(`/api/parts?page=${page.value}`), get(`/api/tickets/${props.ticketId}/parts/asset-costs`)])
  parts.value = stock.items; count.value = stock.totalElements
  rows.value = costs.items; total.value = costs.totalCost; scope.value = costs.scope
}
async function load() {
  if (busy.value) return
  opened.value = true; busy.value = true; error.value = ''
  try { await refresh() } catch (e) { if (!lifetime.signal.aborted) error.value = e instanceof Error ? e.message : 'Không tải được dữ liệu.' }
  finally { busy.value = false }
}
async function turn(delta: number) { page.value += delta; partId.value = ''; await load() }
async function issue() {
  if (busy.value || !props.canIssue || (!pending.value && !valid.value)) return
  if (!pending.value) pending.value = { requestId: crypto.randomUUID(), partId: partId.value, quantity: quantity.value, note: note.value.trim() }
  emit('pending', true); busy.value = true; error.value = ''; notice.value = ''
  try {
    const r = await apiFetch(`/api/tickets/${props.ticketId}/parts`, { method: 'POST', signal: lifetime.signal,
      headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(pending.value) })
    const data = await r.json()
    if (!r.ok) {
      if (r.status >= 400 && r.status < 500) { pending.value = null; emit('pending', false) }
      throw Error(data.message || 'Không xuất được linh kiện.')
    }
    pending.value = null; emit('pending', false)
    notice.value = `Đã ghi nhận xuất linh kiện. Tồn sau lần xuất: ${data.remainingStock}.`
    partId.value = ''; quantity.value = 1; note.value = ''
    await refresh()
  } catch (e) { if (!lifetime.signal.aborted) error.value = e instanceof Error ? e.message : 'Kết nối bị gián đoạn.' }
  finally { busy.value = false }
}
onBeforeUnmount(() => lifetime.abort())
</script>
<template>
  <section class="ticket-parts">
    <button type="button" :disabled="busy" @click="load">Linh kiện và chi phí — {{ assetCode }}</button>
    <div v-if="opened">
      <p v-if="error" role="alert">{{ error }}</p><p v-if="notice" role="status">{{ notice }}</p>
      <p v-if="pending" role="alert">Chưa xác nhận được kết quả. Giữ trang này và bấm Gửi lại để kiểm tra cùng lần xuất, tránh trừ kho hai lần.</p>
      <form v-if="canIssue" @submit.prevent="issue">
        <label>Linh kiện<select v-model="partId" required :disabled="busy || !!pending"><option value="">Chọn linh kiện</option><option v-for="p in parts" :key="p.id" :value="p.id" :disabled="p.stock === 0">{{p.code}} — {{p.name}} (còn {{p.stock}} {{p.unit}})</option></select></label>
        <div><button type="button" :disabled="busy || !!pending || page === 0" @click="turn(-1)">Linh kiện trước</button> Trang {{page + 1}} <button type="button" :disabled="busy || !!pending || (page+1)*50 >= count" @click="turn(1)">Linh kiện sau</button></div>
        <label>Số lượng xuất<input v-model.number="quantity" type="number" required min="1" :max="selected ? Math.min(selected.stock,1000000) : 1000000" step="1" :disabled="busy || !!pending"></label>
        <label>Ghi chú thay thế<textarea v-model="note" maxlength="1000" rows="2" :disabled="busy || !!pending" /></label>
        <p v-if="selected">Tồn kho: {{selected.stock}} {{selected.unit}}. Đơn giá được ghi nhận từ lần nhập gần nhất khi xuất.</p>
        <button :disabled="busy || (!pending && !valid)">{{busy ? 'Đang xử lý…' : pending ? 'Gửi lại cùng lần xuất' : 'Xuất linh kiện cho phiếu này'}}</button>
      </form>
      <h3>Chi phí linh kiện của thiết bị {{assetCode}}</h3>
      <p>{{scope === 'ALL' ? 'Tất cả phiếu của thiết bị.' : 'Các phiếu của thiết bị được giao cho bạn; ADMIN xem được toàn bộ.'}}</p>
      <p v-if="!rows.length">Chưa có lần thay linh kiện nào trong phạm vi này.</p>
      <ol><li v-for="r in rows" :key="r.id"><strong>{{r.code}}: {{r.quantity}} × {{money(r.unit_price)}} = {{money(r.line_total)}}</strong><br>Phiếu: {{r.ticket_id}}<br>{{new Date(r.occurred_at).toLocaleString('vi-VN')}}<p>{{r.note}}</p></li></ol>
      <p><strong>Tổng chi phí linh kiện: {{money(total)}}</strong></p>
    </div>
  </section>
</template>
<style scoped>.ticket-parts{margin:20px 0;padding-top:16px;border-top:1px solid #ccd9de;overflow-wrap:anywhere}form{display:grid;gap:14px}select,input,textarea{width:100%;box-sizing:border-box}textarea{font:inherit;padding:12px;border:1px solid #bccdd7;border-radius:8px}li{margin:14px 0}[role=alert]{color:#a33030}</style>
