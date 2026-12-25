<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref } from 'vue'
import { apiFetch } from '../auth/session'
interface Notification {id:string;title:string;message:string;created_at:string;read_at:string|null;target_path:string}
const items=ref<Notification[]>([]), page=ref(0), pages=ref(0), unread=ref(0), unreadOnly=ref(false)
const busy=ref(false), error=ref(''), notice=ref('')
const controller=new AbortController()
let timer:ReturnType<typeof setInterval>|undefined
async function load(){
  const r=await apiFetch(`/api/notifications?page=${page.value}&unreadOnly=${unreadOnly.value}`,{signal:controller.signal})
  if(!r.ok)throw Error('Không tải được hộp thư.')
  const d=await r.json();items.value=d.items;pages.value=d.totalPages;unread.value=d.unreadCount
  if(page.value>0&&page.value>=pages.value){page.value=Math.max(0,pages.value-1);await load()}
}
async function run(action:()=>Promise<void>){
  if(busy.value)return
  busy.value=true;error.value=''
  try{await action()}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Lỗi kết nối.'}finally{busy.value=false}
}
async function mark(id:string){
  const r=await apiFetch(`/api/notifications/${id}/read`,{method:'PATCH',signal:controller.signal})
  if(!r.ok)throw Error('Không đánh dấu được thông báo. Hãy tải lại hộp thư.')
  await load();notice.value='Đã đánh dấu thông báo là đã đọc.'
}
function target(path:string){return ['/work','/maintenance'].includes(path)?'#'+path:'#/assets'}
function time(value:string){return new Date(value).toLocaleString('vi-VN')}
onMounted(()=>{void run(load);timer=setInterval(()=>{if(!document.hidden)void run(load)},15000)})
onBeforeUnmount(()=>{clearInterval(timer);controller.abort()})
</script>
<template><main class="inbox">
  <h1>Hộp thư thông báo</h1><p role="status">Chưa đọc: {{unread}}</p>
  <p>Thông báo phân công và nhắc hạn được gửi vào đây. Hộp thư tự cập nhật mỗi 15 giây khi trang đang mở.</p>
  <section class="panel controls"><label><input v-model="unreadOnly" type="checkbox" :disabled="busy" @change="run(async()=>{page=0;await load()})" />Chỉ hiện chưa đọc</label><button :disabled="busy" @click="run(load)">Tải lại hộp thư</button></section>
  <p v-if="error" role="alert">{{error}}</p><p v-if="notice" role="status">{{notice}}</p>
  <p v-if="!busy&&!items.length">Không có thông báo trong danh sách này.</p>
  <article v-for="item in items" :key="item.id" class="panel" :class="{'unread':!item.read_at}">
    <h2>{{item.title}}</h2><p>{{item.message}}</p><p>{{time(item.created_at)}} — {{item.read_at?'Đã đọc':'Chưa đọc'}}</p>
    <div class="actions"><a :href="target(item.target_path)">Mở công việc</a><button v-if="!item.read_at" :disabled="busy" @click="run(()=>mark(item.id))">Đánh dấu đã đọc</button></div>
  </article>
  <div class="actions"><button :disabled="busy||page===0" @click="run(async()=>{page--;await load()})">Trang trước</button><span>Trang {{page+1}} / {{Math.max(1,pages)}}</span><button :disabled="busy||page+1>=pages" @click="run(async()=>{page++;await load()})">Trang sau</button></div>
</main></template>
<style scoped>
.inbox{max-width:900px}.panel{padding:24px;margin:20px 0;overflow-wrap:anywhere}.unread{border-left:4px solid #007f78}.actions,.controls{display:flex;gap:16px;align-items:center;flex-wrap:wrap}.controls label{display:flex;flex-direction:row;gap:10px;align-items:center}.controls input{width:20px;height:20px;margin:0}h2{font-size:1.25rem}[role=alert]{color:#a33030}
</style>
