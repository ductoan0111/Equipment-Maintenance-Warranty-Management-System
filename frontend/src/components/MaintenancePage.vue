<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { apiFetch } from '../auth/session'
interface Item { id:string; description:string; required:boolean; completed:boolean }
interface Order { id:string; asset_code?:string; plan_name?:string; assignee_name?:string; scheduled_for:string; status:string; version:number; checklist:Item[] }
function dateText(d:Date) { return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}` }
const monday=new Date(); monday.setDate(monday.getDate()-(monday.getDay()+6)%7)
const week=ref(dateText(monday)), technician=ref(''), technicians=ref<{id:string;full_name:string}[]>([])
const orders=ref<Order[]>([]), selected=ref<Order|null>(null), page=ref(0), pages=ref(0)
const busy=ref(false), error=ref(''), notice=ref('')
const missing=computed(()=>selected.value?.checklist.filter(i=>i.required&&!i.completed).length ?? 0)
const labels:Record<string,string>={PENDING:'Chờ thực hiện',IN_PROGRESS:'Đang thực hiện',COMPLETED:'Đã hoàn tất'}
async function request(path:string, options:RequestInit={}) {
  const r=await apiFetch(path,options)
  if(r.status===204)return null
  const data=await r.json()
  if(!r.ok)throw Error(data.message||'Không lưu được thay đổi. Hãy tải lại phiếu rồi thử lại.')
  return data
}
async function load() {
  const q=new URLSearchParams({weekStart:week.value,page:String(page.value),size:'10'})
  if(technician.value)q.set('assigneeId',technician.value)
  const data=await request(`/api/work-orders?${q}`);orders.value=data.items;pages.value=data.totalPages
}
async function run(action:()=>Promise<void>) {
  if(busy.value)return
  busy.value=true;error.value='';notice.value=''
  try { await action() } catch(e) { error.value=e instanceof Error?e.message:'Lỗi kết nối.' }
  finally { busy.value=false }
}
async function filter() { page.value=0;selected.value=null;await load() }
async function moveWeek(days:number) { const d=new Date(week.value+'T12:00:00');d.setDate(d.getDate()+days);week.value=dateText(d);await filter() }
async function open(id:string) { selected.value=await request(`/api/work-orders/${id}`) }
async function tick(item:Item,event:Event) {
  const input=event.target as HTMLInputElement, value=input.checked;input.checked=item.completed
  await run(async()=>{
    const order=selected.value!
    await request(`/api/work-orders/${order.id}/checklist/${item.id}`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({completed:value,version:order.version})})
    await open(order.id);await load();notice.value='Đã lưu checklist.'
  })
}
async function complete() {
  const order=selected.value!
  await request(`/api/work-orders/${order.id}/complete`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({version:order.version})})
  await open(order.id);await load();notice.value='Đã hoàn tất phiếu bảo trì.'
}
onMounted(()=>run(async()=>{technicians.value=await request('/api/work-orders/technicians');await load()}))
</script>

<template>
<main class="maintenance-page">
  <h1>Lịch bảo trì theo tuần</h1>
  <p>Xem lịch được giao, lưu từng mục kiểm tra và hoàn tất phiếu bảo trì.</p>
  <section class="panel filters">
    <form @submit.prevent="run(filter)">
      <label>Ngày đầu tuần<input v-model="week" type="date" min="2000-01-01" max="9990-12-24" required :disabled="busy" /></label>
      <label>Kỹ thuật viên<select v-model="technician" :disabled="busy"><option value="">Tất cả trong phạm vi được phép</option><option v-for="t in technicians" :key="t.id" :value="t.id">{{t.full_name}}</option></select></label>
      <button :disabled="busy">Xem lịch</button>
    </form>
    <div class="actions"><button :disabled="busy || week<='2000-01-07'" @click="run(()=>moveWeek(-7))">Tuần trước</button><button :disabled="busy || week>='9990-12-18'" @click="run(()=>moveWeek(7))">Tuần sau</button></div>
  </section>
  <p v-if="error" role="alert">{{error}}</p><p v-if="notice" role="status">{{notice}}</p><p v-if="busy" role="status">Đang xử lý…</p>
  <p v-if="!busy&&!orders.length">Không có phiếu bảo trì trong khoảng 7 ngày đã chọn.</p>
  <section v-for="order in orders" :key="order.id" class="panel order">
    <h2>{{order.asset_code}} — {{order.plan_name}}</h2>
    <p>{{order.scheduled_for}} · {{order.assignee_name}} · {{labels[order.status]}}</p>
    <button :disabled="busy" @click="run(()=>open(order.id))">Mở checklist — {{order.asset_code}}</button>
  </section>
  <div class="actions"><button :disabled="busy||page===0" @click="run(async()=>{page--;await load()})">Trang trước</button><span>Trang {{page+1}} / {{Math.max(1,pages)}}</span><button :disabled="busy||page+1>=pages" @click="run(async()=>{page++;await load()})">Trang sau</button></div>
  <section v-if="selected" class="panel checklist">
    <h2>Checklist ngày {{selected.scheduled_for}}</h2><p>{{labels[selected.status]}}</p>
    <label v-for="item in selected.checklist" :key="item.id" class="check-item"><input type="checkbox" :checked="item.completed" :disabled="busy||selected.status==='COMPLETED'" @change="tick(item,$event)" /><span>{{item.description}} {{item.required?'(Bắt buộc)':'(Tùy chọn)'}}</span></label>
    <p v-if="missing">Còn {{missing}} mục bắt buộc chưa hoàn thành.</p>
    <div class="actions"><button :disabled="busy" @click="run(()=>open(selected!.id))">Tải lại phiếu</button><button :disabled="busy||missing>0||selected.status==='COMPLETED'" @click="run(complete)">Hoàn tất bảo trì</button></div>
  </section>
</main>
</template>
<style scoped>
.maintenance-page{max-width:1000px}.panel{padding:24px;margin:20px 0;overflow-wrap:anywhere}.filters form{display:grid;gap:16px}.actions{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin-top:16px}.check-item{display:flex;flex-direction:row;text-align:left;align-items:center;gap:14px;margin:20px 0}.check-item input{width:22px;height:22px;margin:0;flex-shrink:0}[role=alert]{color:#a33030}h2{font-size:1.2rem}
</style>
