<script setup lang="ts">
import {ref,onMounted,onBeforeUnmount} from 'vue'
import {apiFetch,session} from '../auth/session'
import TicketParts from './TicketParts.vue'
import TicketHistory from './TicketHistory.vue'
import TicketAttachments from './TicketAttachments.vue'
interface Ticket {repair_route:string|null;warranty_end_date:string|null;warranty_vendor:string|null;id:string;asset_code:string;description:string;status:string;version:number;assignee_id:string|null;assignee_name:string|null;reporter_name:string;resolution:string|null}
const items=ref<Ticket[]>([]),techs=ref<{id:string;full_name:string}[]>([]),selected=ref<Record<string,string>>({}),results=ref<Record<string,string>>({})
const error=ref(''),notice=ref(''),busy=ref(false),page=ref(0),pages=ref(0),generation=ref(0)
const pendingIssues=ref<Record<string,boolean>>({})
const controller=new AbortController()
const labels:Record<string,string>={NEW:'Mới tiếp nhận',IN_PROGRESS:'Đang sửa',PENDING_CONFIRMATION:'Chờ xác nhận',CLOSED:'Đã đóng',UNDER_WARRANTY:'Chờ bảo hành'}
async function request(path:string,options:RequestInit={}){const r=await apiFetch(path,{...options,signal:controller.signal});if(r.status===204)return;const data=await r.json();if(!r.ok)throw Error(data.message||'Thao tác thất bại');return data}
async function refresh(){const data=await request(`/api/tickets/work?page=${page.value}&size=10`);items.value=data.items;pages.value=data.totalPages;generation.value++;for(const t of items.value)selected.value[t.id]=t.assignee_id||''}
async function load(){busy.value=true;error.value='';try{await refresh();if(session.user.value?.role==='ADMIN')techs.value=await request('/api/tickets/technicians')}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Không tải được phiếu'}finally{busy.value=false}}
async function action(t:Ticket,kind:string){busy.value=true;error.value='';notice.value='';try{await request(`/api/tickets/${t.id}/${kind}`,{method:kind==='assignment'?'PUT':'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({version:t.version,assigneeId:selected.value[t.id],resolution:results.value[t.id]})});notice.value='Đã cập nhật phiếu và ghi lịch sử.';await refresh()}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Thao tác thất bại'}finally{busy.value=false}}
function turn(delta:number){page.value+=delta;void load()}
onMounted(load);onBeforeUnmount(()=>controller.abort())
</script>
<template><main class="work"><h1>{{session.user.value?.role==='ADMIN'?'Phân công phiếu':'Phiếu được giao'}}</h1><p>Phân công, theo dõi xử lý và xem lịch sử phiếu sự cố.</p><button @click="load" :disabled="busy">Tải lại phiếu</button><p v-if="error" role="alert">{{error}}</p><p v-if="notice" role="status">{{notice}}</p><p v-if="!busy&&!items.length">Chưa có phiếu.</p>
<article v-for="t in items" :key="t.id" class="panel"><h2>{{t.asset_code}} — {{labels[t.status]||t.status}}</h2><p class="wrap">Mã phiếu: {{t.id}}</p><p class="wrap">{{t.description}}</p><p>Bảo hành đến: {{t.warranty_end_date||'Chưa có thông tin'}} — {{t.warranty_vendor}}</p><p>Hướng xử lý: {{t.repair_route==='WARRANTY'?'Gửi bảo hành':t.repair_route==='INTERNAL'?'Sửa nội bộ':'Chưa quyết định'}}</p><p>Người báo: {{t.reporter_name}}</p><p>Kỹ thuật viên: {{t.assignee_name||'Chưa phân công'}}</p>
<form v-if="session.user.value?.role==='ADMIN'&&t.status==='NEW'" @submit.prevent="action(t,'assignment')"><label>Kỹ thuật viên<select v-model="selected[t.id]" required :disabled="busy"><option value="">Chọn TECH</option><option v-for="tech in techs" :key="tech.id" :value="tech.id">{{tech.full_name}}</option></select></label><button :disabled="busy">Giao phiếu</button></form>
<button v-if="session.user.value?.role==='TECH'&&t.status==='NEW'" @click="action(t,'start')" :disabled="busy">Bắt đầu sửa nội bộ</button><button v-if="session.user.value?.role==='TECH'&&t.status==='NEW'" @click="action(t,'warranty')" :disabled="busy">Gửi bảo hành</button>
<form v-if="session.user.value?.role==='TECH'&&(t.status==='IN_PROGRESS'||t.status==='UNDER_WARRANTY')" @submit.prevent="action(t,'restore')"><label>Kết quả sửa<textarea v-model="results[t.id]" required maxlength="4000" rows="3" :disabled="busy" /></label><button :disabled="busy||pendingIssues[t.id]||!results[t.id]?.trim()">Khôi phục hoạt động</button></form>
<TicketParts :ticket-id="t.id" :asset-code="t.asset_code" :can-issue="session.user.value?.role==='TECH' && t.status==='IN_PROGRESS' && !busy" @pending="pendingIssues[t.id]=$event"/>
<p v-if="t.resolution" class="wrap">Kết quả: {{t.resolution}}</p><TicketHistory :key="`${t.id}-${generation}`" :ticket-id="t.id"/><TicketAttachments :ticket-id="t.id"/>
</article><div v-if="pages>1"><button :disabled="busy||page===0" @click="turn(-1)">Trang trước</button> Trang {{page+1}} / {{pages}} <button :disabled="busy||page+1>=pages" @click="turn(1)">Trang sau</button></div></main></template>
<style scoped>.work{max-width:900px}.panel{padding:24px;margin:20px 0}form{display:grid;gap:14px}.wrap{overflow-wrap:anywhere;white-space:pre-wrap}textarea{width:100%;box-sizing:border-box;font:inherit;padding:12px;border:1px solid #bccdd7;border-radius:8px}[role=alert]{color:#a33030}@media(max-width:600px){.panel{padding:16px}}</style>
