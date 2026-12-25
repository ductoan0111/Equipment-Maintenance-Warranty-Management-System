// Real browser against the temporary database/server from Test-Session34.ps1.
import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
const require=createRequire(import.meta.url)
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright')
const browser=await chromium.launch({channel:'chrome',headless:true})
try {
 const page=await browser.newPage(), errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 async function login(){
  await page.getByLabel('Email',{exact:true}).fill(process.env.UI_TEST_EMAIL)
  await page.getByLabel('Mật khẩu',{exact:true}).fill(process.env.UI_TEST_PASSWORD)
  await page.getByRole('button',{name:'Đăng nhập',exact:true}).click()
  await page.getByRole('link',{name:'Hộp thư',exact:true}).click()
  await page.getByRole('heading',{name:'Hộp thư thông báo'}).waitFor()
  await page.locator('article').filter({hasText:'Session34 resume worker'}).waitFor()
 }
 await page.goto(process.env.UI_BASE_URL||'http://127.0.0.1:15174')
 await login()
 const item=page.locator('article').filter({hasText:'Session34 resume worker'})
 await item.getByRole('button',{name:'Đánh dấu đã đọc',exact:true}).click()
 await page.getByText('Đã đánh dấu thông báo là đã đọc.',{exact:true}).waitFor()
 assert.equal(await item.getByRole('button').count(),0)
 await page.reload();await login()
 assert.equal(await item.getByRole('button').count(),0)
 assert.equal(await item.locator('p').filter({hasText:'Đã đọc'}).count(),1)
 await page.getByLabel('Chỉ hiện chưa đọc',{exact:true}).check()
 await item.waitFor({state:'hidden'})
 assert.ok(await page.locator('article').count()>0)
 await page.setViewportSize({width:390,height:844})
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true)
 await page.screenshot({path:process.env.UI_SCREENSHOT||'../docs/kiem-thu/Buoi_34_giao_dien.png',fullPage:true})
 await page.locator('article').first().getByRole('link',{name:'Mở công việc'}).click()
 await page.getByRole('heading',{name:'Lịch bảo trì theo tuần'}).waitFor()
 assert.deepEqual(errors,[])
 console.log('PASS: real inbox, read marker persists after reload/login, unread filter, work link, mobile layout')
} finally {await browser.close()}
