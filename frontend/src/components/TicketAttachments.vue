<script setup lang="ts">
import { ref, onBeforeUnmount } from 'vue'
import { apiFetch } from '../auth/session'
const props=defineProps<{ ticketId: string }>()
const items=ref<{id:string;contentType:string;sizeBytes:number}[]>([])
const error=ref(''), busy=ref(false), loaded=ref(false), image=ref('')
const controller=new AbortController()
async function checked(response:Response){if(!response.ok){const data=await response.json();throw new Error(data.message || 'Không tải được ảnh.')}return response}
async function load(){error.value='';try{items.value=await (await checked(await apiFetch(`/api/tickets/${props.ticketId}/attachments`,{signal:controller.signal}))).json();loaded.value=true}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Không kết nối được máy chủ.'}}
async function upload(event:Event){
 const input=event.target as HTMLInputElement, file=input.files?.[0];if(!file)return
 error.value=''
 if(!['image/png','image/jpeg'].includes(file.type)||file.size>5242880){error.value='Chọn ảnh PNG/JPEG không quá 5 MB.';input.value='';return}
 busy.value=true
 try{const form=new FormData();form.append('file',file);await checked(await apiFetch(`/api/tickets/${props.ticketId}/attachments`,{method:'POST',body:form,signal:controller.signal}));await load()}
 catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Tải ảnh thất bại.'}
 finally{busy.value=false;input.value=''}
}
async function view(id:string){error.value='';try{const blob=await (await checked(await apiFetch(`/api/tickets/${props.ticketId}/attachments/${id}`,{signal:controller.signal}))).blob();if(controller.signal.aborted)return;if(image.value)URL.revokeObjectURL(image.value);image.value=URL.createObjectURL(blob)}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Không mở được ảnh.'}}
onBeforeUnmount(()=>{controller.abort();if(image.value)URL.revokeObjectURL(image.value)})
</script>
<template>
 <section class="attachments" aria-label="Ảnh đính kèm">
  <h4>Ảnh đính kèm</h4>
  <label>Thêm ảnh (PNG/JPEG, tối đa 5 MB)<input type="file" accept="image/png,image/jpeg" :disabled="busy" @change="upload" /></label>
  <p v-if="busy" role="status">Đang tải ảnh…</p><p v-if="error" role="alert">{{error}}</p>
  <button @click="load" :disabled="busy">Xem danh sách ảnh</button>
  <p v-if="loaded && !items.length">Phiếu chưa có ảnh.</p>
  <ul><li v-for="(item,index) in items" :key="item.id"><button @click="view(item.id)">Mở ảnh {{index+1}} ({{Math.ceil(item.sizeBytes/1024)}} KB)</button></li></ul>
  <img v-if="image" :src="image" alt="Ảnh sự cố đính kèm phiếu" />
 </section>
</template>
<style scoped>
.attachments{border-top:1px solid #d3dfe4;margin-top:16px;padding-top:8px}input{max-width:100%;box-sizing:border-box}img{display:block;max-width:100%;max-height:500px;object-fit:contain;margin-top:12px}ul{padding-left:20px}li{margin:8px 0}[role=alert]{color:#a33030}
</style>
