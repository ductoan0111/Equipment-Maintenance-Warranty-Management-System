<script setup lang="ts">
import { computed, onMounted, onBeforeUnmount, ref } from 'vue'
import AssetList from './components/AssetList.vue'
import type { Asset, AssetStatus } from './types/asset'

const assets = ref<Asset[]>([])
const loading = ref(false)
const error = ref('')
let request: AbortController | undefined
const statusLabels: Record<string, AssetStatus> = {
  ACTIVE: 'Hoạt động', REPORTED: 'Báo hỏng', MAINTENANCE: 'Đang bảo trì',
}
async function loadAssets() {
  if (loading.value) return
  loading.value = true
  error.value = ''
  assets.value = []
  request = new AbortController()
  const timeout = setTimeout(() => request?.abort(), 15000)
  try {
    const response = await fetch('/api/assets', { signal: request.signal })
    if (!response.ok) throw new Error('Không thể tải danh sách thiết bị. Hãy kiểm tra kết nối và thử lại.')
    const data = await response.json()
    if (!data || !Array.isArray(data.items)) throw new Error('Dữ liệu trả về không hợp lệ.')
    assets.value = data.items.map((item: Record<string, unknown>): Asset => {
      if (!item || typeof item.code !== 'string' || typeof item.name !== 'string'
        || typeof item.roomCode !== 'string' || typeof item.status !== 'string'
        || !Object.hasOwn(statusLabels, item.status)) throw new Error('Dữ liệu thiết bị không hợp lệ.')
      return { code: item.code, name: item.name, room: item.roomCode, status: statusLabels[item.status]! }
    })
  } catch (cause) {
    error.value = cause instanceof Error && cause.name !== 'AbortError'
      ? cause.message : 'Kết nối quá lâu hoặc bị gián đoạn. Vui lòng thử lại.'
  } finally {
    clearTimeout(timeout)
    loading.value = false
  }
}
onMounted(loadAssets)
onBeforeUnmount(() => request?.abort())
const searchCode = ref('')
const selectedRoom = ref('')
const selectedStatus = ref<AssetStatus | ''>('')
const rooms = computed(() => [...new Set(assets.value.map((asset) => asset.room))].sort())
const statuses: AssetStatus[] = ['Hoạt động', 'Báo hỏng', 'Đang bảo trì']

const filteredAssets = computed(() => {
  const query = searchCode.value.trim().toUpperCase()
  return assets.value.filter((asset) =>
    asset.code.toUpperCase().includes(query)
    && (!selectedRoom.value || asset.room === selectedRoom.value)
    && (!selectedStatus.value || asset.status === selectedStatus.value),
  )
})

function resetFilters() {
  searchCode.value = ''
  selectedRoom.value = ''
  selectedStatus.value = ''
}
</script>

<template>
  <header class="topbar"><span class="brand">Quản lý thiết bị</span><span>Phòng máy thực hành</span></header>
  <main>
    <div class="page-heading">
      <div><h1>Danh sách máy</h1><p>Tra cứu thiết bị theo mã, phòng và trạng thái.</p></div>
      <button type="button" :disabled="loading" @click="loadAssets">{{ loading ? 'Đang tải…' : 'Tải lại' }}</button>
    </div>
    <section class="panel" aria-label="Tra cứu thiết bị" :aria-busy="loading">
      <div class="filters">
        <label class="search-field">Tìm mã thiết bị
          <input v-model="searchCode" type="search" placeholder="Ví dụ PC-012" autocomplete="off" />
        </label>
        <label>Phòng
          <select v-model="selectedRoom" aria-label="Phòng"><option value="">Tất cả phòng</option><option v-for="room in rooms" :key="room" :value="room">{{ room }}</option></select>
        </label>
        <label>Trạng thái
          <select v-model="selectedStatus" aria-label="Trạng thái"><option value="">Tất cả trạng thái</option><option v-for="status in statuses" :key="status" :value="status">{{ status }}</option></select>
        </label>
        <button type="button" @click="resetFilters">Đặt lại</button>
      </div>
      <p v-if="!loading && !error" class="result-count" role="status">Hiển thị {{ filteredAssets.length }} / {{ assets.length }} thiết bị</p>
            <p v-if="loading" class="empty-state" role="status">Đang tải danh sách thiết bị…</p>
      <div v-else-if="error" class="empty-state" role="alert">
        <p>{{ error }}</p>
        <button type="button" @click="loadAssets">Thử lại</button>
      </div>
      <p v-else-if="assets.length === 0" class="empty-state">Chưa có thiết bị trong hệ thống.</p>
      <AssetList v-else :assets="filteredAssets" />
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
