<script setup lang="ts">
import {ref} from 'vue'
import {apiFetch} from '../auth/session'
const props=defineProps<{ticketId:string;version:number}>(),emit=defineEmits(['closed']),error=ref(''),busy=ref(false)
async function close(){if(!confirm('Xác nhận thiết bị hoạt động bình thường và đóng phiếu?'))return;busy.value=true;error.value='';try{const r=await apiFetch(`/api/tickets/${props.ticketId}/close`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({version:props.version})});if(!r.ok)throw Error((await r.json()).message);emit('closed')}catch(e){error.value=e instanceof Error?e.message:'Thất bại'}finally{busy.value=false}}
</script><template><button @click="close" :disabled="busy">Xác nhận hoạt động và đóng phiếu</button><p role="alert" v-if="error">{{error}}</p></template>
