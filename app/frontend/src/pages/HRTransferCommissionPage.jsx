import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function HRTransferCommissionPage() {
  return (
    <TeammateWorkspaceShell
      title="Nhân sự, Điều chuyển & Hoa hồng PT"
      subtitle="Quản lý quá trình công tác theo khoảng thời gian hiệu lực và bảng tính hoa hồng huấn luyện viên theo chi nhánh."
      pingEndpoint="/staff/ping"
      metrics={[
        { label: 'Nhân sự toàn chuỗi', tableName: 'NHAN_VIEN', fallbackValue: '400', sub: 'Lễ tân · HLV · Quản lý' },
        { label: 'Lịch sử công tác', tableName: 'LICH_SU_CONG_TAC', fallbackValue: '1.200', sub: 'Khoảng hiệu lực nửa mở' },
        { label: 'Bậc lương & Hoa hồng', tableName: 'LICH_SU_LUONG', fallbackValue: '1.200', sub: 'Theo thời điểm hiệu lực' },
        { label: 'Buổi dạy PT ghi nhận', tableName: 'LICH_HEN_PT', fallbackValue: '102.303', sub: 'Chốt theo Snapshot' },
      ]}
      previewColumns={['Mã NV', 'Huấn luyện viên', 'Chi nhánh công tác', 'Số buổi hoàn thành', 'Hoa hồng ước tính']}
      previewEmptyHint="Khung điều chuyển nhân sự & tính hoa hồng PT đã sẵn sàng kết nối."
      moduleNote="Sẵn sàng tích hợp POST /api/staff/transfer và GET /api/reports/pt-commission trên nhánh feat/hieu-hr-member."
    />
  );
}
