<script setup lang="ts">
import { computed, ref } from 'vue'
import AssetList from './components/AssetList.vue'
import type { Asset, AssetStatus } from './types/asset'

const assets: Asset[] = [
  { code: 'PC-010', name: 'Máy tính Dell OptiPlex', room: 'LAB-A', status: 'Hoạt động' },
  { code: 'PC-011', name: 'Máy tính HP ProDesk', room: 'LAB-A', status: 'Hoạt động' },
  { code: 'PC-012', name: 'Máy tính Dell OptiPlex', room: 'LAB-A', status: 'Báo hỏng' },
  { code: 'PC-013', name: 'Máy tính Lenovo ThinkCentre', room: 'LAB-B', status: 'Đang bảo trì' },
  { code: 'PC-014', name: 'Máy tính HP ProDesk', room: 'LAB-B', status: 'Hoạt động' },
  { code: 'PC-015', name: 'Máy tính Dell OptiPlex', room: 'LAB-C', status: 'Hoạt động' },
]
const searchCode = ref('')
const selectedRoom = ref('')
const selectedStatus = ref<AssetStatus | ''>('')
const rooms = [...new Set(assets.map((asset) => asset.room))]
const statuses: AssetStatus[] = ['Hoạt động', 'Báo hỏng', 'Đang bảo trì']

const filteredAssets = computed(() => {
  const query = searchCode.value.trim().toUpperCase()
  return assets.filter((asset) =>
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
      <span class="sample-note">Dữ liệu mẫu · Buổi 5</span>
    </div>
    <section class="panel" aria-label="Tra cứu thiết bị">
      <div class="filters">
        <label class="search-field">Tìm mã thiết bị
          <input v-model="searchCode" type="search" placeholder="Ví dụ PC-012" autocomplete="off" />
        </label>
        <label>Phòng
          <select v-model="selectedRoom"><option value="">Tất cả phòng</option><option v-for="room in rooms" :key="room" :value="room">{{ room }}</option></select>
        </label>
        <label>Trạng thái
          <select v-model="selectedStatus"><option value="">Tất cả trạng thái</option><option v-for="status in statuses" :key="status" :value="status">{{ status }}</option></select>
        </label>
        <button type="button" @click="resetFilters">Đặt lại</button>
      </div>
      <p class="result-count" role="status">Hiển thị {{ filteredAssets.length }} / {{ assets.length }} thiết bị</p>
      <AssetList :assets="filteredAssets" />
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
