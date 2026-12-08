<script setup lang="ts">
import type { Asset } from '../types/asset'
defineProps<{ assets: Asset[] }>()
</script>

<template>
  <div v-if="assets.length" class="table-scroll">
    <table>
      <thead><tr><th scope="col">Mã thiết bị</th><th scope="col">Thiết bị</th><th scope="col">Phòng</th><th scope="col">Trạng thái</th></tr></thead>
      <tbody>
        <tr v-for="asset in assets" :key="asset.code">
          <td class="asset-code">{{ asset.code }}</td>
          <td>{{ asset.name }}</td><td>{{ asset.room }}</td>
          <td><span class="status" :class="{ 'status-warning': asset.status !== 'Hoạt động' }">{{ asset.status }}</span></td>
        </tr>
      </tbody>
    </table>
  </div>
  <p v-else class="empty-state">Không tìm thấy thiết bị. Hãy đổi mã tìm kiếm hoặc bộ lọc.</p>
</template>
