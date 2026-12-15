import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
const base='http://127.0.0.1:18093/api';
const password=process.env.S23_PASSWORD;
let checks=0;
async function request(path,status,{token,body,method='GET',form}={}) {
 const r=await fetch(base+path,{method,headers:{...(token?{Authorization:`Bearer ${token}`} :{}),...(body?{'Content-Type':'application/json'}:{})},body:form|| (body?JSON.stringify(body):undefined)});
 assert.equal(r.status,status,`${method} ${path}: ${await (r.status===status?Promise.resolve(''):r.text())}`);checks++;return r;
}
async function login(email){return (await (await request('/auth/login',200,{method:'POST',body:{email,password}})).json()).accessToken;}
if(process.argv.includes('--verify')) {
 const saved=JSON.parse(await fs.readFile(process.env.S23_STATE,'utf8'));
 const token=await login('owner23@example.com');
 const r=await request(`/tickets/${saved.ticket}/attachments/${saved.image}`,200,{token});
 assert.equal(Buffer.from(await r.arrayBuffer()).toString('base64'),saved.bytes);
 console.log('PASS: image bytes preserved after backend restart and new login');
}else{
 for(const email of ['owner23@example.com','other23@example.com'])await request('/auth/register',201,{method:'POST',body:{email,password,fullName:'Session 23'}});
 const token=await login('owner23@example.com'),other=await login('other23@example.com');
 const ticket=(await (await request('/tickets',201,{method:'POST',token,body:{assetId:'30000000-0000-0000-0000-000000000010',description:'Image test',priority:'NORMAL'}})).json()).id;
 const endpoint=`/tickets/${ticket}/attachments`;
 const bytes=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aX1sAAAAASUVORK5CYII=','base64');
 function form(data=bytes,type='image/png'){const f=new FormData();f.append('file',new Blob([data],{type}),'../../sample.png');return f;}
 await request(endpoint,401);
 await request(endpoint,403,{token:other});
 await request(endpoint,403,{method:'POST',token:other,form:form()});
 await request(endpoint,400,{method:'POST',token,form:form(Buffer.from('<html>not an image</html>'))});
 await request(endpoint,413,{method:'POST',token,form:form(Buffer.alloc(5242881))});
 const image=await (await request(endpoint,201,{method:'POST',token,form:form()})).json();
 const listed=await (await request(endpoint,200,{token})).json();assert.equal(listed.length,1);assert.equal(listed[0].id,image.id);assert(!('storageKey' in image));
 const r=await request(endpoint+'/'+image.id,200,{token});assert.equal(r.headers.get('content-type'),'image/png');assert.equal(r.headers.get('cache-control'),'no-store');
 const stored=Buffer.from(await r.arrayBuffer());assert(stored.length>0);
 await request(endpoint+'/'+image.id,403,{token:other});
 await request(endpoint+'/'+image.id,401);
 await request(endpoint+'/00000000-0000-0000-0000-000000000001',404,{token});
 await fs.writeFile(process.env.S23_STATE,JSON.stringify({ticket,image:image.id,bytes:stored.toString('base64')}));
 console.log(`PASS: ${checks} HTTP checks, valid PNG, list, access isolation, forged image, size limit and private content`);
}
