<script setup lang="ts">
import {onMounted,onBeforeUnmount,ref} from 'vue'
import {apiFetch} from '../auth/session'
import type {Asset} from '../types/asset'
const props=defineProps<{asset:Asset}>()
defineEmits<{close:[]}>()
interface Item {kind:string;id:string;title:string;status:string;occurred_at:string;scheduled_for:string|null;completed_at:string|null;assignee_name:string|null;reporter_name:string|null;resolution:string|null;checklist?:{position:number;description:string;required:boolean;completed:boolean}[];events?:{sequence_no:number;event_type:string;occurred_at:string;note:string|null}[]}
const items=ref<Item[]>([]),page=ref(0),pages=ref(0),busy=ref(false),error=ref(''),scope=ref('')
const controller=new AbortController()
const labels:Record<string,string>={NEW:'Mới báo hỏng',IN_PROGRESS:'Đang thực hiện',UNDER_WARRANTY:'Đang bảo hành',PENDING_CONFIRMATION:'Chờ xác nhận',CLOSED:'Đã đóng',PENDING:'Chờ thực hiện',COMPLETED:'Đã hoàn tất',CREATED:'Tạo phiếu',ASSIGNED:'Phân công',STARTED:'Bắt đầu sửa',RESTORED:'Khôi phục',SENT_WARRANTY:'Gửi bảo hành'}
function time(s:string){return new Date(s).toLocaleString('vi-VN')}
async function load(){if(busy.value)return;busy.value=true;error.value='';try{const r=await apiFetch(`/api/assets/${props.asset.id}/work-history?page=${page.value}`,{signal:controller.signal});const d=await r.json();if(!r.ok)throw Error(d.message||'Không tải được lịch sử.');items.value=d.items;pages.value=d.totalPages;scope.value=d.scope}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Lỗi kết nối.'}finally{busy.value=false}}
onMounted(load);onBeforeUnmount(()=>controller.abort())
</script>
<template><section class="panel work-history" aria-label="Lịch sử công việc thiết bị">
  <div class="actions"><h2>Lịch sử công việc — {{asset.code}}</h2><button @click="$emit('close')">Đóng lịch sử</button></div>
  <p>{{scope==='ALL'?'ADMIN xem toàn bộ công việc của thiết bị.':'Chỉ hiển thị phiếu sự cố bạn báo/được giao và phiếu bảo trì được giao cho TECH.'}}</p>
  <button :disabled="busy" @click="load">Tải lại lịch sử</button><p v-if="error" role="alert">{{error}}</p><p v-if="busy" role="status">Đang tải lịch sử…</p>
  <p v-if="!busy&&!error&&!items.length">Chưa có công việc trong phạm vi bạn được xem.</p>
  <article v-for="item in items" :key="item.kind+item.id" :data-kind="item.kind">
    <h3>{{item.kind==='INCIDENT'?'Sự cố do người báo':'Bảo trì định kỳ do job tạo'}}</h3>
    <p>{{item.title}}</p><p><strong>{{labels[item.status]||item.status}}</strong> · Tạo lúc {{time(item.occurred_at)}}</p>
    <p v-if="item.reporter_name">Người báo: {{item.reporter_name}}</p><p>Người phụ trách: {{item.assignee_name||'Chưa phân công'}}</p>
    <p v-if="item.scheduled_for">Ngày bảo trì: {{item.scheduled_for}}</p><p v-if="item.completed_at">Hoàn thành/đóng lúc: {{time(item.completed_at)}}</p>
    <p v-if="item.resolution">Kết quả sửa: {{item.resolution}}</p>
    <ul v-if="item.checklist"><li v-for="c in item.checklist" :key="c.position">{{c.completed?'✓ Đã làm':'Chưa làm'}} — {{c.description}} ({{c.required?'Bắt buộc':'Tùy chọn'}})</li></ul>
    <details v-if="item.events"><summary>Các bước xử lý sự cố</summary><ol><li v-for="e in item.events" :key="e.sequence_no">{{labels[e.event_type]||e.event_type}} — {{time(e.occurred_at)}}<p v-if="e.note">{{e.note}}</p></li></ol></details>
    <small>Mã phiếu: {{item.id}}</small>
  </article>
  <div class="actions"><button :disabled="busy||page===0" @click="page--;load()">Lịch sử trước</button><span>Trang {{page+1}} / {{Math.max(1,pages)}}</span><button :disabled="busy||page+1>=pages" @click="page++;load()">Lịch sử sau</button></div>
</section></template>
<style scoped>.work-history{padding:24px;margin:24px 0;overflow-wrap:anywhere}.actions{display:flex;gap:16px;align-items:center;flex-wrap:wrap}article{padding:20px 0;border-top:1px solid #dce5e7;margin-top:20px}li{margin:10px 0}h3{font-size:1.15rem}[role=alert]{color:#a33030}</style>
