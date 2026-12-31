import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function CheckinHistoryPage() {
  return (
    <TeammateWorkspaceShell
      title="Nhật ký tập luyện & Mật độ phòng tập"
      subtitle="Theo dõi lịch sử check-in theo khoảng ngày và tỷ lệ lấp đầy phòng tập theo từng khung giờ."
      pingEndpoint="/reports/occupancy/ping"
      metrics={[
        { label: 'Bản ghi Check-in', tableName: 'CHECK_IN', fallbackValue: '570.000', sub: 'Phân vùng theo tháng' },
        { label: 'Khung giờ tổng hợp', tableName: 'THONG_KE_LAP_DAY_KHUNG_GIO', fallbackValue: '2.880', sub: 'Bảng tổng hợp mật độ' },
        { label: 'Cửa kiểm soát', tableName: 'CUA_KIEM_SOAT', fallbackValue: '48', sub: 'Đang hoạt động' },
        { label: 'Khung giờ cao điểm', fallbackValue: '17:00 – 20:00', sub: 'Theo dõi sức chứa chi nhánh' },
      ]}
      previewColumns={['Ngày', 'Khung giờ', 'Chi nhánh', 'Lượt vào', 'Tỷ lệ lấp đầy']}
      previewEmptyHint="Khung báo cáo mật độ & lịch sử check-in đã sẵn sàng hiển thị dữ liệu theo ngày."
      moduleNote="Sẵn sàng tích hợp GET /api/checkin/history và GET /api/reports/occupancy trên nhánh feat/tung-checkin."
    />
  );
}
