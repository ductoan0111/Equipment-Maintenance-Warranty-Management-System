import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
const require=createRequire(import.meta.url)
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright')
const browser=await chromium.launch({channel:'chrome',headless:true})
try {
 const page=await browser.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message))
 async function openHistory(){
  await page.getByLabel('Email',{exact:true}).fill(process.env.UI_TEST_EMAIL)
  await page.getByLabel('Mật khẩu',{exact:true}).fill(process.env.UI_TEST_PASSWORD)
  await page.getByRole('button',{name:'Đăng nhập',exact:true}).click()
  await page.getByRole('button',{name:'Lịch sử công việc PC-010',exact:true}).click()
  await page.getByRole('heading',{name:'Lịch sử công việc — PC-010',exact:true}).waitFor()
  await page.locator('[data-kind=INCIDENT]').waitFor();await page.locator('[data-kind=PREVENTIVE]').waitFor()
 }
 await page.goto(process.env.UI_BASE_URL||'http://127.0.0.1:15175')
 await openHistory()
 assert.equal(await page.locator('[data-kind=INCIDENT]').count(),1)
 assert.equal(await page.locator('[data-kind=PREVENTIVE]').count(),1)
 await page.locator('[data-kind=INCIDENT]').getByText('Đã đóng',{exact:true}).waitFor()
 await page.locator('[data-kind=PREVENTIVE]').getByText('Đã hoàn tất',{exact:true}).waitFor()
 assert.equal(await page.locator('[data-kind=PREVENTIVE] li').count(),3)
 await page.getByText('Các bước xử lý sự cố',{exact:true}).click()
 assert.equal(await page.locator('[data-kind=INCIDENT] li').count(),5)
 await page.reload();await openHistory()
 assert.equal(await page.locator('[data-kind=PREVENTIVE] li').filter({hasText:'✓ Đã làm'}).count(),2)
 await page.setViewportSize({width:390,height:844})
 assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true)
 await page.locator('.work-history').screenshot({path:process.env.UI_SCREENSHOT||'../docs/kiem-thu/Buoi_35_giao_dien.png'})
 await page.getByRole('link',{name:'Hộp thư',exact:true}).click()
 await page.getByText('Kế hoạch bảo trì sắp đến hạn',{exact:true}).waitFor()
 assert.deepEqual(errors,[])
 console.log('PASS: both work types on one asset, five incident events, completed checklist after refresh, reminder demo, mobile layout')
} finally {await browser.close()}
