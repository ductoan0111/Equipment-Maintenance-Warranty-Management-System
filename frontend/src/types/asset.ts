export type AssetStatus = 'Hoạt động' | 'Báo hỏng' | 'Đang bảo trì'
export interface Asset {
  id: string
  code: string
  name: string
  room: string
  status: AssetStatus
}
