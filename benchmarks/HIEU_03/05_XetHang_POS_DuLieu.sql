-- Dữ liệu riêng cho phép đo Xét hạng / POS. Chỉ chạy một lần trên bản thử trống.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;

IF DB_NAME() NOT LIKE N'FitLifeHub[_]PR13[_]POS%'
   OR EXISTS (SELECT 1 FROM dbo.HOI_VIEN)
   OR EXISTS (SELECT 1 FROM dbo.HOA_DON)
   OR @@TRANCOUNT <> 0
   OR TRY_CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS int) = 1
    THROW 51710, N'Chỉ nạp trên CSDL thử mới FitLifeHub_PR13_POS, trong phiên riêng.', 1;
IF OBJECT_ID(N'dbo.usp_LapVaThanhToanHoaDon', N'P') IS NULL
   OR OBJECT_ID(N'dbo.usp_HoanTienHoaDon', N'P') IS NULL
   OR OBJECT_ID(N'dbo.usp_XetLaiHangHoiVienHangNgay', N'P') IS NULL
    THROW 51711, N'Cần đủ thủ tục POS và xét hạng của bản tích hợp.', 1;

DECLARE @Nay datetime2(0) = SYSDATETIME(), @Tu datetime2(0) = DATEADD(MONTH, -15, SYSDATETIME());
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.CHI_NHANH (MaCN,TenCN,DiaChi,SDT,GioMoCua,GioDongCua,SucChuaToiDa)
    VALUES ('POS_CN',N'Chi nhánh thử',N'Lab','0000000001','05:00','22:00',100);
    INSERT dbo.NHAN_VIEN (MaNV,HoTen,SDT,ChucVu,ThoiDiemVaoLam)
    VALUES ('POS_NV',N'Lễ tân thử','0000000002',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
    VALUES ('POS_CT','POS_NV','POS_CN',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,LuongCoBan,DonGiaHoaHongPT)
    VALUES ('POS_L','POS_NV',@Tu,8000000,0);
    INSERT dbo.LOAI_DICH_VU (MaLoaiDV,TenLoaiDV) VALUES ('POS_DV',N'Dịch vụ thử');
    INSERT dbo.GOI_DICH_VU (MaGoi,TenGoi,MaLoaiDV,ThoiHan,Gia)
    VALUES ('POS_GOI',N'Gói thử','POS_DV',30,2000000);

    ;WITH So AS (
        SELECT TOP (80000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    )
    INSERT dbo.HOI_VIEN (MaHV,HoTen,SDT,CCCD,NgayDangKy)
    SELECT CONCAT('HV',n), CONCAT(N'Hội viên ',n), CONCAT('09',10000000+n),
           CONCAT('012',100000000+n), @Tu
    FROM So;

    -- 80.000 hóa đơn tháng trọn, 80.000 tháng hiện tại và 20.000 đã hết hạn 7 ngày.
    -- Nạp lịch sử theo seed_invoice_backfill.py. Phiên POS luôn chạy với trigger bật.
    EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=1;
    INSERT dbo.HOA_DON (MaHD,MaHV,MaNVLap,MaCN,MaCongTacLap,NgayLap,HinhThucThanhToan,TongTien,TrangThai)
    SELECT CONCAT(m.Ma,hv.MaHV),hv.MaHV,'POS_NV','POS_CN','POS_CT',m.NgayLap,N'Tiền mặt',m.Tien,N'Đã thanh toán'
    FROM dbo.HOI_VIEN hv
    CROSS JOIN (VALUES ('A',DATEADD(MONTH,-3,@Nay),5000000),('B',DATEADD(MINUTE,-10,@Nay),4000000),
                       ('C',DATEADD(DAY,-7,DATEADD(MONTH,-12,@Nay)),2000000)) m(Ma,NgayLap,Tien)
    WHERE m.Ma <> 'C' OR CONVERT(int,SUBSTRING(hv.MaHV,3,20)) <= 20000;

    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,SoLuong,DonGiaBan)
    SELECT MaHD,1,'POS_GOI',1,TongTien FROM dbo.HOA_DON;
    INSERT dbo.DANG_KY_GOI (MaDK,MaHV,MaGoi,MaLoaiDV,MaHD,MaCTHD,NgayBatDau,NgayKetThuc)
    SELECT CONCAT('DK',MaHD), MaHV,'POS_GOI','POS_DV',MaHD,1,NgayLap,DATEADD(DAY,30,NgayLap)
    FROM dbo.HOA_DON;

    EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=NULL;
    INSERT dbo.CHI_TIEU_THANG_HOI_VIEN (MaHV,NamThang,TongChiTieuThang,SoHoaDonHopLe)
    SELECT MaHV,CONVERT(char(6),NgayLap,112),SUM(SoTienThucTra),COUNT(*)
    FROM dbo.HOA_DON GROUP BY MaHV,CONVERT(char(6),NgayLap,112);

    INSERT dbo.THONG_KE_DOANH_THU_NGAY (Ngay,MaCN,SoHoaDonThanhToan,TongTienHang,TongGiamGia)
    SELECT CONVERT(date,NgayLap),MaCN,COUNT(*),SUM(TongTien),SUM(GiamGia)
    FROM dbo.HOA_DON GROUP BY CONVERT(date,NgayLap),MaCN;

    INSERT dbo.LICH_SU_DIEM_HANG (MaHV,MaHD,LoaiSuKien,DiemThayDoi,TienThayDoi)
    SELECT MaHV,MaHD,'PAYMENT',CONVERT(int,FLOOR(SoTienThucTra / 100000.0)),SoTienThucTra
    FROM dbo.HOA_DON;

    UPDATE hv SET DiemLoyalty = d.Diem, ChiTieu12ThangHienTai = d.Tien
    FROM dbo.HOI_VIEN hv JOIN (
        SELECT hd.MaHV, SUM(DiemThayDoi) AS Diem,
               SUM(CASE WHEN NgayLap >= DATEADD(MONTH,-12,@Nay) THEN SoTienThucTra ELSE 0 END) AS Tien
        FROM dbo.HOA_DON hd JOIN dbo.LICH_SU_DIEM_HANG ls ON ls.MaHD = hd.MaHD
        GROUP BY hd.MaHV
    ) d ON d.MaHV = hv.MaHV;

    IF (SELECT COUNT(*) FROM dbo.HOI_VIEN) <> 80000
       OR (SELECT COUNT(*) FROM dbo.HOA_DON) <> 180000
       OR (SELECT COUNT(*) FROM dbo.CHI_TIEU_THANG_HOI_VIEN) <> 180000
       OR EXISTS (SELECT 1 FROM dbo.HOI_VIEN WHERE MaHang <> 'SILVER' OR ChiTieu12ThangHienTai <> 9000000)
        THROW 51712, N'Dữ liệu thử chưa đủ hoặc sai số dư ban đầu.', 1;
    COMMIT TRANSACTION;
    SELECT N'PASS' AS NapDuLieu, 80000 AS HoiVien, 180000 AS HoaDon;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    EXEC sys.sp_set_session_context @key=N'IsBulkSeeding', @value=NULL;
    THROW;
END CATCH;
