-- Bản thử duy nhất, không chạy trên CSDL vận hành. Có thể khóa các hóa đơn tới khi ROLLBACK.
-- Mọi thay đổi trong giao dịch thử đều được hoàn tác. IDENTITY có thể tăng.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
IF @@TRANCOUNT<>0 THROW 51700,N'Mở cửa sổ SSMS mới.',1;
IF TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding'))=1 THROW 51701,N'Mở phiên không nạp dữ liệu.',1;
DECLARE @Nay datetime2(0)=SYSDATETIME();
DECLARE @Moc datetime2(0)=DATEADD(MONTH,-12,@Nay),@Tu datetime2(0)=DATEADD(MONTH,-14,@Nay);
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT dbo.CHI_NHANH (MaCN,TenCN,DiaChi,SDT,GioMoCua,GioDongCua,SucChuaToiDa)
    VALUES ('H3_CN4',N'Kiểm thử VĐ4',N'Chi nhánh thử','0000000401','05:00','22:00',100);
    INSERT dbo.NHAN_VIEN (MaNV,HoTen,SDT,ChucVu,ThoiDiemVaoLam)
    VALUES ('H3_NV4',N'Nhân viên VĐ4','0000000402',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
    VALUES ('H3_CT4','H3_NV4','H3_CN4',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,LuongCoBan,DonGiaHoaHongPT)
    VALUES ('H3_L4','H3_NV4',@Tu,8000000,0);
    INSERT dbo.HOI_VIEN (MaHV,HoTen,SDT,CCCD,NgayDangKy)
    VALUES ('H3_HV4',N'Hội viên VĐ4','0000000403','H3_CCCD_04',@Tu),
           ('H3_HV5',N'Hội viên quá hạn','0000000404','H3_CCCD_05',@Tu);
    INSERT dbo.LOAI_DICH_VU (MaLoaiDV,TenLoaiDV) VALUES ('H3_DV4',N'Gói tháng HIEU-03');
    INSERT dbo.GOI_DICH_VU (MaGoi,TenGoi,MaLoaiDV,ThoiHan,Gia)
    VALUES ('H3_GOI4',N'Gói kiểm thử VĐ4','H3_DV4',30,1000000);

    DECLARE @Mau TABLE (MaHD varchar(20) PRIMARY KEY, MaHV varchar(20), Luc datetime2(0), SoGoi int);
    INSERT @Mau VALUES ('H3_HD41','H3_HV4',DATEADD(HOUR,-6,@Moc),2),  -- vừa hết hạn
                       ('H3_HD42','H3_HV4',DATEADD(HOUR, 1,@Moc),1),  -- còn hiệu lực
                       ('H3_HD43','H3_HV4',DATEADD(MONTH,-5,@Nay),6), -- tháng trọn
                       ('H3_HD44','H3_HV4',DATEADD(MINUTE,-5,@Nay),2),
                       ('H3_HD45','H3_HV4',DATEADD(MONTH,-3,@Nay),4), -- sẽ hoàn
                       ('H3_HD51','H3_HV5',DATEADD(DAY,-7,@Moc),11); -- đã hết hạn 7 ngày
    INSERT dbo.HOA_DON (MaHD,MaHV,MaNVLap,MaCN,MaCongTacLap,NgayLap,HinhThucThanhToan)
    SELECT MaHD,MaHV,'H3_NV4','H3_CN4','H3_CT4',Luc,N'Tiền mặt' FROM @Mau;
    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,SoLuong,DonGiaBan)
    SELECT MaHD,1,'H3_GOI4',SoGoi,1000000 FROM @Mau;
    UPDATE dbo.HOA_DON SET TrangThai=N'Đã thanh toán' WHERE MaHD IN (SELECT MaHD FROM @Mau);
    UPDATE dbo.HOA_DON SET TrangThai=N'Đã hoàn tiền' WHERE MaHD='H3_HD45';

    -- Giả lập hồ sơ chưa được xét lại kể từ trước khi hóa đơn hết hạn.
    UPDATE dbo.HOI_VIEN SET MaHang='GOLD',ChiTieu12ThangHienTai=11000000
    WHERE MaHV IN ('H3_HV4','H3_HV5');
    DECLARE @KetQua TABLE (Lan int,MaHV varchar(20),Hang varchar(20),SoTien decimal(18,2),Diem int);
    DECLARE @Job TABLE (LucTinh datetime2(0),BienCu datetime2(0),BienMoi datetime2(0),
                        SoHoiVienCanXet int,SoHoiVienCapNhat int);
    DECLARE @Lan int=0;
    WHILE @Lan<=2
    BEGIN
        IF @Lan>0
        BEGIN
            DELETE FROM @Job;
            INSERT @Job EXEC dbo.usp_XetLaiHangHoiVienHangNgay;
            IF NOT EXISTS (SELECT 1 FROM @Job WHERE SoHoiVienCanXet=(SELECT COUNT(*) FROM dbo.HOI_VIEN)
                           AND ((@Lan=1 AND SoHoiVienCapNhat>=2) OR (@Lan=2 AND SoHoiVienCapNhat=0)))
                THROW 51703,N'Job phải xét toàn bộ, sửa cả hai hồ sơ lần đầu và giữ nguyên khi chạy lại.',1;
        END;
        INSERT @KetQua
        SELECT @Lan,MaHV,MaHang,ChiTieu12ThangHienTai,DiemLoyalty
        FROM dbo.HOI_VIEN WHERE MaHV IN ('H3_HV4','H3_HV5');
        SET @Lan+=1;
    END;
    SELECT * FROM @KetQua ORDER BY MaHV,Lan;

    DECLARE @LucTinh datetime2(0)=(SELECT LucTinh FROM @Job);
    DECLARE @Goc decimal(18,2)=(
        SELECT SUM(SoTienThucTra) FROM dbo.HOA_DON
        WHERE MaHV='H3_HV4' AND TrangThai=N'Đã thanh toán'
          AND NgayLap>=DATEADD(MONTH,-12,@LucTinh) AND NgayLap<=@LucTinh);
    IF COALESCE(@Goc,-1)<>9000000 OR
       (SELECT COUNT(*) FROM @KetQua WHERE Lan IN (1,2) AND MaHV='H3_HV4'
        AND Hang='SILVER' AND SoTien=@Goc AND Diem=110)<>2
       OR (SELECT SUM(TongChiTieuThang) FROM dbo.CHI_TIEU_THANG_HOI_VIEN WHERE MaHV='H3_HV4')<>11000000
        THROW 51702,N'Kiểm tra lại cửa sổ, hoàn tiền, hạng, điểm và tổng tháng.',1;
    IF (SELECT COUNT(*) FROM @KetQua WHERE Lan IN (1,2) AND MaHV='H3_HV5'
        AND Hang='SILVER' AND SoTien=0 AND Diem=110)<>2
        THROW 51704,N'Lần đầu bỏ sót hội viên có hóa đơn đã hết hạn 7 ngày.',1;
    ROLLBACK TRANSACTION;
    SELECT N'PASS' AS KetQua,@Goc AS DoiChieuHoaDon,@@TRANCOUNT AS SoGiaoDichConMo;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
