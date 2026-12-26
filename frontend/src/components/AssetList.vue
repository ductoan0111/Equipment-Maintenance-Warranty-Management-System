<script setup lang="ts">
import type { Asset } from '../types/asset'
defineProps<{ assets: Asset[]; canEdit: boolean }>()
defineEmits<{ warranty: [asset: Asset]; edit: [asset: Asset]; history: [asset: Asset] }>()
</script>

<template>
  <div v-if="assets.length" class="table-scroll">
    <table>
      <thead><tr><th scope="col">Mã thiết bị</th><th scope="col">Thiết bị</th><th scope="col">Phòng</th><th scope="col">Trạng thái</th><th scope="col">Thao tác</th></tr></thead>
      <tbody>
        <tr v-for="asset in assets" :key="asset.id">
          <td class="asset-code">{{ asset.code }}</td>
          <td>{{ asset.name }}</td><td>{{ asset.room }}</td>
          <td><span class="status" :class="{ 'status-warning': asset.status !== 'Hoạt động' }">{{ asset.status }}</span></td>
          <td><button v-if="canEdit" :aria-label="'Chỉnh sửa ' + asset.code" @click="$emit('edit', asset)">Chỉnh sửa</button> <button :aria-label="'Bảo hành ' + asset.code" @click="$emit('warranty', asset)">Hồ sơ bảo hành</button> <button :aria-label="'Lịch sử công việc ' + asset.code" @click="$emit('history', asset)">Lịch sử công việc</button></td>
        </tr>
      </tbody>
    </table>
  </div>
  <p v-else class="empty-state">Không tìm thấy thiết bị. Hãy đổi mã tìm kiếm hoặc bộ lọc.</p>
</template>
