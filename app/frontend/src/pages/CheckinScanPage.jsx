import { useOutletContext } from 'react-router-dom';
import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function CheckinScanPage() {
  const { portal } = useOutletContext() || {};
  const isMember = portal === 'user';

  return (
    <TeammateWorkspaceShell
      title={isMember ? 'Thẻ thành viên & Quét QR' : 'Cổng kiểm soát Check-in QR'}
      subtitle={
        isMember
          ? 'Xuất trình mã QR tại cổng ra vào chi nhánh FitLife Hub để hệ thống tự động xác thực gói tập.'
          : 'Xác thực thẻ hội viên theo thời gian thực, kiểm tra hiệu lực gói tập và ghi nhận lượt vào/ra.'
      }
      pingEndpoint="/checkin/ping"
      metrics={[
        { label: 'Tổng lượt ra/vào', tableName: 'CHECK_IN', fallbackValue: '570.000', sub: 'Dữ liệu toàn chuỗi' },
        { label: 'Gói đang quản lý', tableName: 'DANG_KY_GOI', fallbackValue: '120.000', sub: 'Hiệu lực theo chi nhánh' },
        { label: 'Lượt đang trong phòng', tableName: 'LUOT_CHECK_IN_DANG_MO', fallbackValue: '240', sub: 'Đang mở chưa Check-out' },
        { label: 'Cửa kiểm soát', tableName: 'CUA_KIEM_SOAT', fallbackValue: '48', sub: '12 chi nhánh' },
      ]}
      previewColumns={['Thời điểm', 'Mã hội viên', 'Cổng / Chi nhánh', 'Gói tập áp dụng', 'Trạng thái']}
      previewEmptyHint="Khung giao diện cổng Check-in QR đã sẵn sàng kết nối quy trình quét thẻ."
      moduleNote="Sẵn sàng tích hợp POST /api/checkin/scan và POST /api/checkin/checkout trên nhánh feat/tung-checkin."
    />
  );
}
