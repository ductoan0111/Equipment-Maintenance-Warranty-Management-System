// Real HTTP + PostgreSQL through the isolated Test-Session33.ps1 server.
import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
const require=createRequire(import.meta.url)
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright')
const browser=await chromium.launch({channel:'chrome',headless:true})
try {
 const page=await browser.newPage()
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 async function login(){
   await page.getByLabel('Email',{exact:true}).fill(process.env.UI_TEST_EMAIL)
   await page.getByLabel('Mật khẩu',{exact:true}).fill(process.env.UI_TEST_PASSWORD)
   await page.getByRole('button',{name:'Đăng nhập',exact:true}).click()
   await page.getByRole('link',{name:'Lịch bảo trì',exact:true}).click()
   await page.getByLabel('Ngày đầu tuần').waitFor()
   await page.getByRole('button',{name:'Xem lịch',exact:true}).waitFor()
   await page.waitForFunction(()=>!document.querySelector('.filters button')?.disabled)
   await page.getByLabel('Ngày đầu tuần').fill('2026-12-21')
   await page.getByRole('button',{name:'Xem lịch',exact:true}).click()
 }
 async function open(){await page.locator('section.order').filter({hasText:'UI Session33'}).getByRole('button').click();await page.locator('.checklist').waitFor()}
 await page.goto(process.env.UI_BASE_URL||'http://127.0.0.1:15173')
 await login();await open()
 const complete=page.getByRole('button',{name:'Hoàn tất bảo trì',exact:true})
 assert.equal(await complete.isDisabled(),true)
 await page.getByLabel('Clean fans (Bắt buộc)',{exact:true}).click()
 await page.getByText('Đã lưu checklist.',{exact:true}).waitFor()
 // Full reload requires login because the application keeps tokens in memory.
 await page.reload();await login();await open()
 assert.equal(await page.getByLabel('Clean fans (Bắt buộc)',{exact:true}).isChecked(),true)
 assert.equal(await complete.isDisabled(),true)
 await page.getByLabel('Test RAM (Bắt buộc)',{exact:true}).click()
 await page.getByText('Đã lưu checklist.',{exact:true}).waitFor()
 await complete.click();await page.getByText('Đã hoàn tất phiếu bảo trì.',{exact:true}).waitFor()
 await page.reload();await login();await open()
 await page.locator('.checklist').getByText('Đã hoàn tất',{exact:true}).waitFor()
 assert.equal(await complete.isDisabled(),true)
 assert.equal(await page.getByLabel('Check SSD (Tùy chọn)',{exact:true}).isChecked(),false)
 assert.equal(await page.getByLabel('Clean fans (Bắt buộc)',{exact:true}).isDisabled(),true)
 await page.setViewportSize({width:390,height:844})
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true)
 await page.screenshot({path:process.env.UI_SCREENSHOT||'../docs/kiem-thu/Buoi_33_giao_dien.png',fullPage:true})
 await page.getByRole('button',{name:'Tuần sau',exact:true}).click()
 await page.getByText('Không có phiếu bảo trì trong khoảng 7 ngày đã chọn.',{exact:true}).waitFor()
 assert.deepEqual(errors,[])
 console.log('PASS: real UI mandatory guard, tick persisted after reload/login, complete persisted, optional item, locked completed form, week navigation, mobile width')
} finally {await browser.close()}
