import {createRequire} from 'node:module';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE || 'playwright');
const api=process.env.TEST_API_URL;
if(!api || !api.match(/^http:\/\/127\.0\.0\.1:18089$/))throw new Error('Run through Test-Session19.ps1 -Browser against isolated backend');
const base=process.env.FRONTEND_URL || 'http://127.0.0.1:5173';
const email='s19-browser-'+randomUUID()+'@example.com', oldPassword='Old-'+randomUUID(), newPassword='New-'+randomUUID();
const register=await fetch(api+'/api/auth/register',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:oldPassword,fullName:'Session 19 browser'})});
assert.equal(register.status,201);
const browser=await chromium.launch({executablePath:process.env.CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true});
const context=await browser.newContext({viewport:{width:1366,height:900}});
await context.route('**/api/**',async route=>{
 const url=new URL(route.request().url());
 await route.fulfill({response:await route.fetch({url:api+url.pathname+url.search})});
});
const page=await context.newPage(), errors=[];
page.on('pageerror',e=>errors.push(e.message));
let messageId;
try{
 await page.goto(base);
 await page.getByRole('link',{name:'Quên mật khẩu?'}).click();
 await page.getByLabel('Email tài khoản',{exact:true}).fill(email);
 await page.getByRole('button',{name:'Gửi liên kết',exact:true}).click();
 await page.getByRole('status').filter({hasText:'Nếu tài khoản'}).waitFor();
 console.log('PASS browser request reset form');
 let mail;
 for(let i=0;i<30;i++){
  const data=await (await fetch('http://127.0.0.1:8025/api/v1/messages?limit=100')).json();
  mail=data.messages.find(m=>m.To.some(t=>t.Address===email));
  if(mail)break;
  await new Promise(r=>setTimeout(r,200));
 }
 assert.ok(mail);messageId=mail.ID;
 const content=await(await fetch('http://127.0.0.1:8025/api/v1/message/'+messageId)).json();
 const token=content.Text.match(/token=([A-Za-z0-9_-]{43})/)[1];
 // New page simulates opening the email link with no prior app state.
 await page.goto(base+'/#/reset-password?token='+token);
 await page.getByRole('heading',{name:'Đặt mật khẩu mới',exact:true}).waitFor();
 console.log('PASS browser direct email link route');
 await page.getByLabel('Mật khẩu mới',{exact:true}).fill(newPassword);
 await page.getByLabel('Nhập lại mật khẩu mới',{exact:true}).fill('MismatchPassword');
 await page.getByRole('button',{name:'Lưu mật khẩu mới',exact:true}).click();
 await page.getByText('Hai mật khẩu chưa trùng khớp.').waitFor();
 console.log('PASS browser matching-password validation');
 await page.getByLabel('Nhập lại mật khẩu mới',{exact:true}).fill(newPassword);
 await page.getByRole('button',{name:'Lưu mật khẩu mới',exact:true}).click();
 await page.getByRole('heading',{name:'Đăng nhập',exact:true}).waitFor();
 assert.ok(!page.url().includes('token='));console.log('PASS browser successful reset clears token URL and returns login');
 await page.getByLabel('Email',{exact:true}).fill(email);
 await page.getByLabel('Mật khẩu',{exact:true}).fill(oldPassword);
 await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();
 await page.getByRole('alert').waitFor();console.log('PASS browser old password rejected');
 await page.getByLabel('Mật khẩu',{exact:true}).fill(newPassword);
 await page.getByRole('button',{name:'Đăng nhập',exact:true}).click();
 await page.getByRole('cell',{name:'PC-010',exact:true}).waitFor();console.log('PASS browser new password login');
 await page.goto(base+'/#/reset-password?token='+token);
 await page.getByLabel('Mật khẩu mới',{exact:true}).fill(newPassword);
 await page.getByLabel('Nhập lại mật khẩu mới',{exact:true}).fill(newPassword);
 await page.getByRole('button',{name:'Lưu mật khẩu mới',exact:true}).click();
 await page.getByText('Liên kết không hợp lệ, đã hết hạn hoặc đã được sử dụng.').waitFor();console.log('PASS browser reused link error');
 await page.setViewportSize({width:390,height:844});
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
 if(process.env.SCREENSHOT_DIR)await page.screenshot({path:process.env.SCREENSHOT_DIR+'/reset-mobile.png',fullPage:true});
 await page.goto(base+'/#/reset-password');
 await page.getByText('Liên kết thiếu mã đặt lại. Hãy yêu cầu liên kết mới.').waitFor();console.log('PASS browser missing token');
 await page.getByRole('link',{name:'Yêu cầu liên kết mới'}).click();
 if(process.env.SCREENSHOT_DIR){await page.setViewportSize({width:1366,height:900});await page.screenshot({path:process.env.SCREENSHOT_DIR+'/forgot-desktop.png',fullPage:true});}
 assert.deepEqual(errors,[]);console.log('PASS browser mobile and runtime checks');
}finally{
 await browser.close();
 if(messageId)await fetch('http://127.0.0.1:8025/api/v1/messages',{method:'DELETE',headers:{'Content-Type':'application/json'},body:JSON.stringify({IDs:[messageId]})});
}
