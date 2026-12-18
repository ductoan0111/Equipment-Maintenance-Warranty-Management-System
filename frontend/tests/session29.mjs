// Run against a Vite preview. API responses are isolated fixtures; no real stock changes.
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'
const require = createRequire(import.meta.url)
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright')
const browser = await chromium.launch({ channel: 'chrome', headless: true })
try {
  const page = await browser.newPage()
  let stock = 5, attempts = [], uncertain = true
  const ticket = { id: 'ticket-one', asset_code: 'PC-010', status: 'IN_PROGRESS', version: 2, assignee_id: 'tech', assignee_name: 'TECH', reporter_name: 'USER', repair_route: 'INTERNAL', description: 'RAM test' }
  let costs = [{ id: 'old', ticket_id: 'ticket-old', code: 'RAM', quantity: 2, unit_price: 200000, line_total: 400000, occurred_at: '2026-12-18T01:00:00Z' }]
  await page.route('**/api/**', async route => {
    const path = new URL(route.request().url()).pathname
    let data = [], status = 200
    if (path === '/api/auth/login') data = { accessToken: 'fixture-token', expiresIn: 900, user: { id: 'tech', email: 'fixture@example.com', fullName: 'TECH', role: 'TECH' } }
    else if (path === '/api/tickets/work') data = { items: [ticket], totalPages: 1 }
    else if (path === '/api/parts') data = { items: [{ id: 'ram', code: 'RAM', name: 'RAM test', unit: 'thanh', stock }], totalElements: 1 }
    else if (path.endsWith('/asset-costs')) data = { scope: 'ASSIGNED', items: costs, totalCost: costs.reduce((s, r) => s + r.line_total, 0) }
    else if (path === '/api/tickets/ticket-one/parts' && route.request().method() === 'POST') {
      attempts.push(route.request().postDataJSON())
      if (uncertain) { uncertain = false; await route.abort('failed'); return }
      stock = 4
      costs = [...costs, { id: 'new', ticket_id: 'ticket-one', code: 'RAM', quantity: 1, unit_price: 100000, line_total: 100000, occurred_at: '2026-12-18T02:00:00Z' }]
      data = { id: 'new', movementId: 'movement', remainingStock: 4, unitPrice: 100000 }; status = 201
    }
    await route.fulfill({ status, contentType: 'application/json', body: JSON.stringify(data) })
  })
  await page.goto(process.env.UI_BASE_URL || 'http://127.0.0.1:15173')
  await page.getByLabel('Email', { exact: true }).fill('fixture@example.com')
  await page.getByLabel('Mật khẩu', { exact: true }).fill('fixture-password')
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click()
  await page.getByRole('link', { name: 'Phiếu được giao' }).click()
  await page.getByRole('button', { name: 'Linh kiện và chi phí — PC-010' }).click()
  await page.locator('.ticket-parts select').selectOption('ram')
  await page.getByLabel('Số lượng xuất').fill('6')
  assert.equal(await page.getByRole('button', { name: 'Xuất linh kiện cho phiếu này' }).isDisabled(), true)
  await page.getByLabel('Số lượng xuất').fill('1')
  await page.getByLabel('Ghi chú thay thế').fill('Replace RAM')
  await page.getByRole('button', { name: 'Xuất linh kiện cho phiếu này' }).click()
  await page.getByRole('button', { name: 'Gửi lại cùng lần xuất' }).waitFor()
  assert.equal(await page.getByLabel('Số lượng xuất').isDisabled(), true)
  await page.getByRole('button', { name: 'Gửi lại cùng lần xuất' }).click()
  await page.getByText('Tổng chi phí linh kiện: 500.000 VND', { exact: true }).waitFor()
  assert.deepEqual(attempts[0], attempts[1])
  assert.equal(attempts.length, 2)
  assert.equal(await page.locator('.ticket-parts select').inputValue(), '')
  await page.setViewportSize({ width: 390, height: 844 })
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true)
  console.log('PASS: stock validation, network retry retains requestId/body, cost across two tickets, form reset, mobile width')
} finally { await browser.close() }

