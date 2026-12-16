<script setup lang="ts">
import {ref,onBeforeUnmount} from 'vue'
import {apiFetch} from '../auth/session'
const props=defineProps<{ticketId:string}>()
interface Event {sequence_no:number;event_type:string;actor_name:string;assignee_name:string|null;occurred_at:string;note:string|null}
const events=ref<Event[]>([]),error=ref(''),busy=ref(false)
const controller=new AbortController()
const labels:Record<string,string>={SENT_WARRANTY:'Gửi bảo hành',CLOSED:'Xác nhận đóng phiếu',CREATED:'Tạo phiếu',ASSIGNED:'Phân công',STARTED:'Bắt đầu sửa',RESTORED:'Khôi phục hoạt động'}
async function load(){busy.value=true;error.value='';try{const r=await apiFetch(`/api/tickets/${props.ticketId}/events`,{signal:controller.signal});const data=await r.json();if(!r.ok)throw Error(data.message);events.value=data}catch(e){if(!controller.signal.aborted)error.value=e instanceof Error?e.message:'Không tải được lịch sử'}finally{busy.value=false}}
onBeforeUnmount(()=>controller.abort())
</script>
<template><section><button @click="load" :disabled="busy">{{busy?'Đang tải…':'Xem lịch sử'}}</button><p v-if="error" role="alert">{{error}}</p><ol><li v-for="event in events" :key="event.sequence_no"><strong>{{labels[event.event_type]||event.event_type}}</strong> — {{event.actor_name}}<span v-if="event.assignee_name"> → {{event.assignee_name}}</span><br>{{new Date(event.occurred_at).toLocaleString('vi-VN')}}<p v-if="event.note" class="note">{{event.note}}</p></li></ol></section></template>
<style scoped>section{margin-top:16px}li{margin:12px 0;overflow-wrap:anywhere}.note{white-space:pre-wrap}[role=alert]{color:#a33030}</style>
