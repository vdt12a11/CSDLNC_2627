import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function POSCheckoutPage() {
  return (
    <TeammateWorkspaceShell
      title="Quầy thu ngân & Thanh toán"
      subtitle="Lập hóa đơn mua gói tập, bán lẻ sản phẩm, tự động cập nhật hạng thành viên và xử lý hoàn tiền."
      pingEndpoint="/invoices/ping"
      metrics={[
        { label: 'Tổng hóa đơn', tableName: 'HOA_DON', fallbackValue: '180.000', sub: 'Đã thanh toán & hoàn tiền' },
        { label: 'Chi tiết hóa đơn', tableName: 'CT_HOA_DON', fallbackValue: '300.000', sub: 'Gói tập & Sản phẩm lẻ' },
        { label: 'Chi tiêu tích lũy tháng', tableName: 'CHI_TIEU_THANG_HOI_VIEN', fallbackValue: '140.000+', sub: 'Cập nhật hạng O(1)' },
        { label: 'Nhật ký điểm hạng', tableName: 'LICH_SU_DIEM_HANG', fallbackValue: '180.000+', sub: 'Chống cộng/trừ lặp' },
      ]}
      previewColumns={['Mã hóa đơn', 'Hội viên', 'Mặt hàng / Gói tập', 'Thành tiền', 'Trạng thái']}
      previewEmptyHint="Khung quầy thu ngân thanh toán & hoàn tiền đã sẵn sàng kết nối."
      moduleNote="Sẵn sàng tích hợp POST /api/invoices và POST /api/invoices/:id/refund trên nhánh feat/tai-invoice-report."
    />
  );
}
