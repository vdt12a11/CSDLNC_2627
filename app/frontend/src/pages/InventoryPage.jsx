import TeammateWorkspaceShell from '../components/TeammateWorkspaceShell';

export default function InventoryPage() {
  return (
    <TeammateWorkspaceShell
      title="Quản trị kho & Sổ thẻ kho"
      subtitle="Theo dõi tồn kho bán lẻ theo chi nhánh, cảnh báo chạm ngưỡng tối thiểu và đối chiếu sổ thẻ kho."
      pingEndpoint="/inventory/ping"
      metrics={[
        { label: 'Bản ghi tồn kho', tableName: 'TON_KHO', fallbackValue: '1.800', sub: '12 chi nhánh' },
        { label: 'Sản phẩm bán lẻ', tableName: 'SAN_PHAM_BAN_LE', fallbackValue: '150', sub: '8 nhóm hàng' },
        { label: 'Đơn nhập hàng', tableName: 'DON_NHAP_HANG', fallbackValue: '3.300', sub: 'Lịch sử nhập kho' },
        { label: 'Dòng thẻ kho Cardex', tableName: 'LICH_SU_TON_KHO', fallbackValue: '179.686', sub: 'Truy vết biến động' },
      ]}
      previewColumns={['Mã hàng', 'Tên sản phẩm', 'Nhóm hàng', 'Tồn / Ngưỡng', 'Trạng thái']}
      previewEmptyHint="Khung quản trị tồn kho & thẻ kho sẵn sàng kết nối."
      moduleNote="Hoàn thiện trọn gói trên nhánh feat/tuan-p3-pt-kho."
    />
  );
}
