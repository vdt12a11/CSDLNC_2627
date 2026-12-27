import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function DashboardRevenuePage() {
  return (
    <TeammateWorkspaceShell
      title="Doanh thu & Phân bổ hạng 12 chi nhánh"
      subtitle="Báo cáo doanh thu toàn chuỗi theo chi nhánh, nhóm gói dịch vụ bán chạy 6 tháng và cơ cấu hạng thành viên."
      pingEndpoint="/reports/revenue/ping"
      metrics={[
        { label: 'Hóa đơn hệ thống', tableName: 'HOA_DON', fallbackValue: '180.000', sub: 'Phân vùng theo quý' },
        { label: 'Chi tiết bán hàng', tableName: 'CT_HOA_DON', fallbackValue: '300.000', sub: 'Gói tập & Bán lẻ' },
        { label: 'Tổng hợp doanh thu ngày', tableName: 'THONG_KE_DOANH_THU_NGAY', fallbackValue: '2.880', sub: 'Bảng rút trích' },
        { label: 'Hội viên phân hạng', tableName: 'HOI_VIEN', fallbackValue: '80.000', sub: 'Silver · Gold · Platinum' },
      ]}
      previewColumns={['Chi nhánh', 'Số hóa đơn', 'Doanh thu thực thu', 'Gói bán chạy nhất', 'Tỷ trọng']}
      previewEmptyHint="Khung báo cáo quản trị cấp Ban Giám đốc đã sẵn sàng kết nối biểu đồ doanh thu."
      moduleNote="Sẵn sàng tích hợp GET /api/reports/revenue, /top-packages và /tier-distribution trên nhánh feat/tai-invoice-report."
    />
  );
}
