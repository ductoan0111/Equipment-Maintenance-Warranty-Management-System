<script setup lang="ts">
import { computed, onMounted, onBeforeUnmount, ref, watch } from 'vue'
import { apiFetch } from './auth/session'
const props = defineProps<{ canEdit: boolean }>()
import AssetList from './components/AssetList.vue'
import AssetWorkHistory from './components/AssetWorkHistory.vue'
import WarrantyPanel from './components/WarrantyPanel.vue'
import AssetEditor from './components/AssetEditor.vue'
import type { Asset, AssetStatus } from './types/asset'

const assets = ref<Asset[]>([])
const historyAsset = ref<Asset | null>(null)
function openHistory(asset:Asset){editingAsset.value=null;selectedAsset.value=null;historyAsset.value=asset;window.scrollTo({top:0,behavior:'smooth'})}
const selectedAsset = ref<Asset | null>(null)
const editingAsset = ref<Asset | null>(null)
function openEditor(asset: Asset) {
  historyAsset.value=null
  if (!props.canEdit) return
  selectedAsset.value = null
  editingAsset.value = asset
  window.scrollTo({ top: 0, behavior: 'smooth' })
}
function openWarranty(asset: Asset) {
  historyAsset.value=null
  editingAsset.value = null
  selectedAsset.value = asset
  window.scrollTo({ top: 0, behavior: 'smooth' })
}
const loading = ref(false)
const error = ref('')
const total = ref(0)
const totalPages = ref(0)
const rooms = ref<{ code: string; name: string }[]>([])
const roomError = ref('')
let request: AbortController | undefined
const roomRequest = new AbortController()
let generation = 0
let navigating = false
const statusLabels: Record<string, AssetStatus> = {
  ACTIVE: 'Hoạt động', REPORTED: 'Báo hỏng', MAINTENANCE: 'Đang bảo trì',
}
const sortOptions = [
  { value: 'code,asc', label: 'Mã A → Z' }, { value: 'code,desc', label: 'Mã Z → A' },
  { value: 'name,asc', label: 'Tên A → Z' }, { value: 'name,desc', label: 'Tên Z → A' },
  { value: 'roomCode,asc', label: 'Phòng A → Z' }, { value: 'roomCode,desc', label: 'Phòng Z → A' },
  { value: 'status,asc', label: 'Trạng thái tăng dần' }, { value: 'status,desc', label: 'Trạng thái giảm dần' },
]
interface Query { code: string; room: string; status: string; sort: string; page: number; size: number }
function readUrl(): Query {
  const params = new URLSearchParams(window.location.search)
  const integer = (key: string, fallback: number, max: number) => {
    const value = params.get(key)
    const parsed = value === null ? fallback : Number(value)
    return Number.isInteger(parsed) && parsed >= 0 && parsed <= max ? parsed : fallback
  }
  const size = integer('size', 5, 100) || 5
  return {
    code: (params.get('code') || '').slice(0, 30), room: (params.get('room') || '').slice(0, 20),
    status: Object.hasOwn(statusLabels, params.get('status') || '') ? params.get('status')! : '',
    sort: sortOptions.some(o => o.value === params.get('sort')) ? params.get('sort')! : 'code,asc',
    page: integer('page', 0, Math.floor(2147483647 / size)), size,
  }
}
const query = ref<Query>(readUrl())
const hasFilters = computed(() => !!(query.value.code.trim() || query.value.room || query.value.status))
const pageSizes = computed(() => [...new Set([5, 10, 20, 50, 100, query.value.size])].sort((a, b) => a - b))
function parameters() {
  const q = query.value
  const params = new URLSearchParams({ page: String(q.page), size: String(q.size), sort: q.sort })
  if (q.code.trim()) params.set('code', q.code.trim())
  if (q.room) params.set('room', q.room)
  if (q.status) params.set('status', q.status)
  return params
}
function syncUrl(replace = false) {
  const url = new URL(window.location.href)
  for (const key of ['code', 'room', 'status', 'sort', 'page', 'size']) url.searchParams.delete(key)
  parameters().forEach((value, key) => url.searchParams.set(key, value))
  if (url.href !== window.location.href) {
    if (replace) window.history.replaceState(null, '', url)
    else window.history.pushState(null, '', url)
  }
}
function changeFilter(key: 'code' | 'room' | 'status' | 'sort', event: Event) {
  query.value = { ...query.value, [key]: (event.target as HTMLInputElement).value, page: 0 }
}
function changeSize(event: Event) {
  query.value = { ...query.value, size: Number((event.target as HTMLSelectElement).value), page: 0 }
}
function goToPage(page: number) { query.value = { ...query.value, page } }
function resetFilters() {
  query.value = { ...query.value, code: '', room: '', status: '', sort: 'code,asc', page: 0 }
}
async function loadAssets() {
  request?.abort()
  const current = ++generation
  const controller = new AbortController()
  request = controller
  loading.value = true
  error.value = ''
  assets.value = []
  const timeout = setTimeout(() => controller.abort(), 15000)
  try {
    const response = await apiFetch(`/api/assets?${parameters()}`, { signal: controller.signal })
    if (response.status === 403) throw new Error('Tài khoản không có quyền xem danh mục thiết bị.')
    if (!response.ok) throw new Error('Không thể tải danh sách thiết bị. Hãy kiểm tra kết nối và thử lại.')
    const data = await response.json()
    if (current !== generation) return
    if (!data || !Array.isArray(data.items) || !Number.isInteger(data.totalElements)
      || data.totalElements < 0 || !Number.isInteger(data.totalPages) || data.totalPages < 0
      || data.page !== query.value.page || data.size !== query.value.size) throw new Error('Dữ liệu trả về không hợp lệ.')
    total.value = data.totalElements
    totalPages.value = data.totalPages
    // A deleted row or an outdated bookmark can leave the requested page outside the result.
    const lastPage = Math.max(0, data.totalPages - 1)
    if (query.value.page > lastPage) {
      navigating = true
      query.value = { ...query.value, page: lastPage }
      return
    }
    assets.value = data.items.map((item: Record<string, unknown>): Asset => {
      if (!item || typeof item.id !== 'string' || typeof item.code !== 'string' || typeof item.name !== 'string'
        || typeof item.roomCode !== 'string' || typeof item.status !== 'string'
        || !Object.hasOwn(statusLabels, item.status)) throw new Error('Dữ liệu thiết bị không hợp lệ.')
      return { id: item.id, code: item.code, name: item.name, room: item.roomCode, status: statusLabels[item.status]! }
    })
  } catch (cause) {
    if (current !== generation) return
    error.value = cause instanceof Error && cause.name !== 'AbortError'
      ? cause.message : 'Kết nối quá lâu hoặc bị gián đoạn. Vui lòng thử lại.'
  } finally {
    clearTimeout(timeout)
    if (current === generation) loading.value = false
  }
}
async function loadRooms() {
  roomError.value = ''
  const timeout = setTimeout(() => roomRequest.abort(), 15000)
  try {
    const response = await apiFetch('/api/rooms', { signal: roomRequest.signal })
    if (!response.ok) throw new Error()
    const data = await response.json()
    if (!Array.isArray(data) || !data.every(r => typeof r.code === 'string' && typeof r.name === 'string')) throw new Error()
    rooms.value = data
  } catch {
    roomError.value = 'Không tải được danh sách phòng. Hãy tải lại trang để thử lại.'
  } finally { clearTimeout(timeout) }
}
function onPopState() {
  navigating = true
  query.value = readUrl()
}
watch(query, () => {
  syncUrl(navigating)
  navigating = false
  void loadAssets()
})
onMounted(() => {
  syncUrl(true)
  void loadAssets()
  void loadRooms()
  window.addEventListener('popstate', onPopState)
})
onBeforeUnmount(() => {
  generation++
  request?.abort()
  roomRequest.abort()
  window.removeEventListener('popstate', onPopState)
})
</script>

<template>

  <main>
    <div class="page-heading">
      <div><h1>Danh sách máy</h1><p>Tra cứu thiết bị theo mã, phòng và trạng thái.</p></div>
      <button type="button" :disabled="loading" @click="loadAssets">{{ loading ? 'Đang tải…' : 'Tải lại' }}</button>
    </div>
    <AssetEditor v-if="editingAsset" :key="editingAsset.id" :asset="editingAsset" @close="editingAsset = null" @saved="loadAssets" />
    <AssetWorkHistory v-if="historyAsset" :key="historyAsset.id" :asset="historyAsset" @close="historyAsset=null" />
    <WarrantyPanel v-if="selectedAsset" :key="selectedAsset.id" :asset="selectedAsset" :can-edit="canEdit" @close="selectedAsset = null" @saved="loadAssets" />
    <section class="panel" aria-label="Tra cứu thiết bị" :aria-busy="loading">
      <div class="filters">
        <label class="search-field">Tìm mã thiết bị
          <input :value="query.code" @input="changeFilter('code', $event)" maxlength="30" type="search" placeholder="Ví dụ PC-012" autocomplete="off" />
        </label>
        <label>Phòng
          <select :value="query.room" @change="changeFilter('room', $event)" aria-label="Phòng"><option value="">Tất cả phòng</option><option v-if="query.room && !rooms.some(r => r.code === query.room)" :value="query.room">{{ query.room }}</option><option v-for="room in rooms" :key="room.code" :value="room.code">{{ room.code }} — {{ room.name }}</option></select>
        </label>
        <label>Trạng thái
          <select :value="query.status" @change="changeFilter('status', $event)" aria-label="Trạng thái"><option value="">Tất cả trạng thái</option><option v-for="(label, value) in statusLabels" :key="value" :value="value">{{ label }}</option></select>
        </label>
        <label>Sắp xếp<select aria-label="Sắp xếp" :value="query.sort" @change="changeFilter('sort', $event)"><option v-for="option in sortOptions" :key="option.value" :value="option.value">{{ option.label }}</option></select></label>
        <button type="button" @click="resetFilters">Đặt lại</button>
      </div>
      <p v-if="roomError" class="result-count" role="alert">{{ roomError }}</p>
      <p v-if="!loading && !error" class="result-count" role="status">Hiển thị {{ total ? query.page * query.size + 1 : 0 }}–{{ query.page * query.size + assets.length }} / {{ total }} thiết bị</p>
            <p v-if="loading" class="empty-state" role="status">Đang tải danh sách thiết bị…</p>
      <div v-else-if="error" class="empty-state" role="alert">
        <p>{{ error }}</p>
        <button type="button" @click="loadAssets">Thử lại</button>
      </div>
      <p v-else-if="assets.length === 0" class="empty-state">{{ hasFilters ? 'Không tìm thấy thiết bị. Hãy đổi mã tìm kiếm hoặc bộ lọc.' : 'Chưa có thiết bị trong hệ thống.' }}</p>
      <AssetList v-else :assets="assets" :can-edit="canEdit" @warranty="openWarranty" @edit="openEditor" @history="openHistory" />
      <nav class="pagination" aria-label="Phân trang thiết bị">
        <label>Số dòng mỗi trang<select aria-label="Số dòng mỗi trang" :value="query.size" @change="changeSize"><option v-for="size in pageSizes" :key="size" :value="size">{{ size }}</option></select></label>
        <span v-if="!loading && !error">Trang {{ totalPages ? query.page + 1 : 0 }} / {{ totalPages }}</span>
        <button :disabled="loading || !!error || query.page === 0" @click="goToPage(query.page - 1)">Trang trước</button>
        <button :disabled="loading || !!error || query.page + 1 >= totalPages" @click="goToPage(query.page + 1)">Trang sau</button>
      </nav>
    </section>
  </main>
</template>

<style>
:root { font-family: 'Segoe UI', sans-serif; color: #172b3d; background: #f3f6f8; font-synthesis: none; }
* { box-sizing: border-box; }
body { margin: 0; }
.topbar { display: flex; justify-content: space-between; gap: 16px; align-items: center; padding: 22px 5%; background: #123b3a; color: #c6dcd7; font-size: 14px; }
.brand { font-weight: 700; font-size: 19px; color: white; }
main { max-width: 1180px; margin: 56px auto; padding: 0 24px; }
.page-heading { display: flex; align-items: center; justify-content: space-between; gap: 20px; margin-bottom: 30px; }
h1 { margin: 0 0 10px; font-size: 32px; letter-spacing: -1px; }
p { color: #596c7b; line-height: 1.6; }
.page-heading p { margin: 0; }
.sample-note { font-size: 13px; color: #596c7b; }
.panel { background: white; border: 1px solid #dce4e9; border-radius: 14px; overflow: hidden; }
.filters { padding: 28px; display: flex; gap: 16px; align-items: end; flex-wrap: wrap; }
label { display: flex; flex-direction: column; gap: 9px; font-size: 13px; font-weight: 600; flex: 1; min-width: 170px; }
.search-field { flex: 1.5; }
input, select, button { font: inherit; font-size: 14px; min-height: 44px; border-radius: 7px; padding: 10px 12px; }
input, select { width: 100%; color: #172b3d; background: white; border: 1px solid #c7d3da; }
button { color: #176457; border: 1px solid #b9d1ca; background: #f0f8f4; cursor: pointer; font-weight: 600; }
button:disabled { opacity: .6; cursor: wait; }
button:hover { background: #dfefe7; }
:focus-visible { outline: 3px solid #268f7a; outline-offset: 3px; }
.result-count { margin: 0; padding: 0 28px 20px; font-size: 13px; }
.table-scroll { overflow-x: auto; }
.pagination { display: flex; align-items: center; justify-content: flex-end; flex-wrap: wrap; gap: 16px; padding: 20px 28px; border-top: 1px solid #e6ecef; font-size: 14px; }
.pagination label { flex: 0 1 160px; margin-right: auto; }
table { border-collapse: collapse; width: 100%; text-align: left; white-space: nowrap; }
th { background: #f7f9fa; color: #5d6d78; font-size: 12px; font-weight: 600; }
th, td { padding: 20px 28px; border-top: 1px solid #e6ecef; }
td { font-size: 14px; }
.asset-code { color: #176457; font-weight: 700; }
.status { display: inline-block; font-size: 12px; padding: 5px 10px; border-radius: 6px; color: #226247; background: #eaf5ee; }
.status-warning { color: #885b14; background: #fff3db; }
.empty-state { text-align: center; padding: 48px 24px; margin: 0; border-top: 1px solid #e6ecef; }
@media (max-width: 680px) { main { margin: 30px auto; padding: 0 16px; } .page-heading { align-items: start; flex-direction: column; } .filters { padding: 20px; } label { flex-basis: 100%; } th, td { padding: 16px; } h1 { font-size: 28px; } }
</style>