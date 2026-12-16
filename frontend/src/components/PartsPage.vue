<script setup lang="ts">
import {ref,onMounted} from 'vue'
import {apiFetch,session} from '../auth/session'
interface Part {id:string;code:string;name:string;unit:string;stock:number}
interface Movement {id:string;movement_type:string;quantity:number;unit_price:number;actor_name:string;occurred_at:string;note:string}
const items=ref<Part[]>([]),history=ref<Movement[]>([]),selected=ref(''),page=ref(0),total=ref(0),historyPage=ref(0)
const code=ref(''),name=ref(''),unit=ref('cái'),quantity=ref(5),price=ref(0),note=ref(''),busy=ref(false),error=ref(''),notice=ref('')
async function request(path:string,options:RequestInit={}){const r=await apiFetch(path,options);const d=await r.json();if(!r.ok)throw Error(d.message||'Không thực hiện được yêu cầu');return d}
async function load(){const d=await request(`/api/parts?page=${page.value}`);items.value=d.items;total.value=d.totalElements}
async function run(action:()=>Promise<void>){if(busy.value)return;busy.value=true;error.value='';notice.value='';try{await action()}catch(e){error.value=e instanceof Error?e.message:'Lỗi kết nối'}finally{busy.value=false}}
function post(body:unknown){return {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}}
async function create(){await run(async()=>{await request('/api/parts',post({code:code.value,name:name.value,unit:unit.value}));code.value='';name.value='';await load();notice.value='Đã tạo linh kiện.'})}
async function movements(){history.value=await request(`/api/parts/${selected.value}/movements?page=${historyPage.value}`)}
async function choose(id:string){await run(async()=>{selected.value=id;historyPage.value=0;history.value=[];await movements()})}
async function receive(){await run(async()=>{await request(`/api/parts/${selected.value}/receipts`,post({quantity:quantity.value,unitPrice:price.value,note:note.value}));await load();historyPage.value=0;await movements();notice.value='Đã nhập kho và ghi chứng từ.'})}
async function turn(n:number){await run(async()=>{page.value+=n;await load()})}
onMounted(()=>run(load))
</script>
<template><main><h1>Linh kiện và tồn kho</h1><p v-if="error" role="alert">{{error}}</p><p v-if="notice" role="status">{{notice}}</p>
<form v-if="session.user.value?.role==='ADMIN'" class="panel" @submit.prevent="create"><h2>Tạo linh kiện</h2><label>Mã linh kiện<input v-model="code" required pattern="[A-Za-z0-9_-]{1,30}" maxlength="30" :disabled="busy"></label><label>Tên linh kiện<input v-model="name" required maxlength="150" :disabled="busy"></label><label>Đơn vị<input v-model="unit" required maxlength="30" :disabled="busy"></label><button :disabled="busy">Tạo linh kiện</button></form>
<button @click="run(load)" :disabled="busy">Tải lại tồn kho</button><p v-if="!items.length">Chưa có linh kiện.</p>
<article v-for="p in items" :key="p.id" class="panel"><h2>{{p.code}} — {{p.name}}</h2><p>Tồn kho: {{p.stock}} {{p.unit}}</p><button @click="choose(p.id)" :disabled="busy">Nhập kho / Xem chứng từ</button></article>
<div><button :disabled="busy||page===0" @click="turn(-1)">Trang trước</button> Trang {{page+1}} <button :disabled="busy||(page+1)*50>=total" @click="turn(1)">Trang sau</button></div>
<section v-if="selected" class="panel"><h2>Chứng từ linh kiện {{items.find(p=>p.id===selected)?.code||selected}}</h2>
<form v-if="session.user.value?.role==='ADMIN'" @submit.prevent="receive"><label>Số lượng nhập<input type="number" v-model.number="quantity" required min="1" max="1000000" step="1" :disabled="busy"></label><label>Đơn giá (VND)<input type="number" v-model.number="price" required min="0" max="9999999999999999" step="0.01" :disabled="busy"></label><label>Ghi chú<input v-model="note" maxlength="1000" :disabled="busy"></label><button :disabled="busy">Nhập kho</button></form>
<p v-if="!history.length">Chưa có chứng từ.</p><ol><li v-for="m in history" :key="m.id"><strong>{{m.movement_type==='IN'?'Nhập':'Xuất'}} {{m.quantity}}</strong> — đơn giá {{Number(m.unit_price).toLocaleString('vi-VN')}} VND<br>{{m.actor_name}} — {{new Date(m.occurred_at).toLocaleString('vi-VN')}}<br>Mã chứng từ: {{m.id}}<p>{{m.note}}</p></li></ol><button :disabled="busy||historyPage===0" @click="run(async()=>{historyPage--;await movements()})">Chứng từ trước</button><button :disabled="busy||history.length<50" @click="run(async()=>{historyPage++;await movements()})">Chứng từ sau</button>
</section></main></template>
<style scoped>main{max-width:900px}.panel{padding:24px;margin:20px 0;overflow-wrap:anywhere}form{display:grid;gap:14px}li{margin:16px 0}[role=alert]{color:#a33030}</style>
