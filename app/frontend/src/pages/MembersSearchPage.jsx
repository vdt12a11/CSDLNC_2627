import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function MembersSearchPage() {
  return (
    <TeammateWorkspaceShell
      title="Hồ sơ & Tra cứu hội viên"
      subtitle="Tìm nhanh hội viên theo số điện thoại, CCCD và theo dõi danh sách gói tập sắp hết hạn."
      pingEndpoint="/members/ping"
      metrics={[
        { label: 'Tổng số hội viên', tableName: 'HOI_VIEN', fallbackValue: '80.000', sub: 'Toàn chuỗi 12 CN' },
        { label: 'Gói tập đang theo dõi', tableName: 'DANG_KY_GOI', fallbackValue: '120.000', sub: 'Hiệu lực & sắp hết hạn' },
        { label: 'Hạng thành viên', tableName: 'HANG_HOI_VIEN', fallbackValue: '3', sub: 'Silver · Gold · Platinum' },
        { label: 'Chế độ tra cứu', fallbackValue: 'SĐT / CCCD', sub: 'Tìm nhanh tức thì' },
      ]}
      previewColumns={['Mã HV', 'Họ và tên', 'Số điện thoại', 'Hạng thành viên', 'Chi tiêu 12 tháng']}
      previewEmptyHint="Khung tra cứu danh bạ hội viên đã sẵn sàng kết nối tìm kiếm nhanh."
      moduleNote="Sẵn sàng tích hợp GET /api/members/search trên nhánh feat/hieu-hr-member."
    />
  );
}
