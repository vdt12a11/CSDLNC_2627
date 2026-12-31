import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function BookingPTPage() {
  return (
    <TeammateWorkspaceShell
      title="Lịch huấn luyện viên 1-1"
      subtitle="Đặt lịch tập cá nhân, quản lý trạng thái buổi dạy và đánh giá chất lượng huấn luyện viên."
      pingEndpoint="/pt/ping"
      metrics={[
        { label: 'Lịch hẹn PT', tableName: 'LICH_HEN_PT', fallbackValue: '102.303', sub: 'Toàn hệ thống' },
        { label: 'Gói tập đăng ký', tableName: 'DANG_KY_GOI', fallbackValue: '120.000', sub: 'Theo dõi buổi còn lại' },
        { label: 'Danh mục gói', tableName: 'GOI_DICH_VU', fallbackValue: '30', sub: 'Gói thường & PT 1-1' },
        { label: 'Khung giờ phục vụ', fallbackValue: '06:00 – 21:00', sub: 'Mỗi ca 60 phút' },
      ]}
      previewColumns={['Khung giờ', 'Huấn luyện viên', 'Hội viên', 'Trạng thái', 'Thao tác']}
      previewEmptyHint="Khung quản lý lịch PT sẵn sàng kết nối."
      moduleNote="Hoàn thiện trọn gói trên nhánh feat/tuan-p3-pt-kho."
    />
  );
}
