-- Tùy chọn sau khi 2 ca nhỏ đã PASS. Lưu bộ mẫu để chụp plan trên lab riêng.
-- Chạy một lần. Muốn chạy lại cả bộ test thì dùng lab trống khác có cùng tên trên máy thử.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
IF @@TRANCOUNT<>0 THROW 51600,N'Mở cửa sổ SSMS mới để không ảnh hưởng giao dịch khác.',1;
IF SYSDATETIME()<'20260701' THROW 51601,N'Đồng hồ máy chủ phải qua tháng 6/2026 để chốt lịch.',1;
IF TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding'))=1 THROW 51602,N'Không chạy test trong phiên nạp dữ liệu.',1;

DECLARE @T datetime2(0)='2026-06-16T00:00:00', @Tu datetime2(0)='2026-01-01',
        @NgayMai date=DATEADD(DAY,2,CONVERT(date,SYSDATETIME()));

IF DB_NAME()<>N'FitLifeHub_Hieu03_Lab' OR EXISTS(SELECT 1 FROM dbo.LICH_HEN_PT)
    THROW 51902,N'Chỉ nạp 1 lần trên lab riêng khi chưa có lịch. Không dùng trên CSDL chung.',1;
BEGIN TRY
    BEGIN TRANSACTION;
    -- Mã riêng tránh lẫn với các lịch khác của NV0001. Chỉ cần schema và trigger tích hợp.
    INSERT dbo.CHI_NHANH (MaCN,TenCN,DiaChi,SDT,GioMoCua,GioDongCua,SucChuaToiDa)
    VALUES ('H3_A',N'A thử',N'Địa chỉ A','0000000301','05:00','22:00',100),
           ('H3_B',N'B thử',N'Địa chỉ B','0000000302','05:00','22:00',100);
    INSERT dbo.LOAI_DICH_VU (MaLoaiDV,TenLoaiDV) VALUES ('H3_DV',N'PT thử HIEU-03');
    INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc)
    VALUES ('H3_CCA','H3_A','H3_DV',@Tu),('H3_CCB','H3_B','H3_DV',@Tu);
    INSERT dbo.NHAN_VIEN (MaNV,HoTen,SDT,ChucVu,ThoiDiemVaoLam)
    VALUES ('H3_PT',N'HLV kiểm thử','0000000303',N'HLV',@Tu),
           ('H3_LT',N'Lễ tân kiểm thử','0000000304',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
    VALUES ('H3_CTA','H3_PT','H3_A',N'HLV',@Tu),('H3_CTLT','H3_LT','H3_A',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT)
    VALUES ('H3_L1','H3_PT',@Tu,'20260620',9000000,90000),
           ('H3_L2','H3_PT','20260620',NULL,9000000,100000),
           ('H3_L3','H3_LT',@Tu,NULL,8000000,0);
    INSERT dbo.HOI_VIEN (MaHV,HoTen,SDT,CCCD,NgayDangKy)
    VALUES ('H3_HV',N'Hội viên kiểm thử','0000000305','H3_CCCD_01','20260101');
    INSERT dbo.GOI_DICH_VU (MaGoi,TenGoi,MaLoaiDV,SoBuoiPT,Gia)
    VALUES ('H3_GOI',N'Gói PT thử', 'H3_DV',25,5000000);
    INSERT dbo.HOA_DON (MaHD,MaHV,MaNVLap,MaCN,MaCongTacLap,NgayLap,HinhThucThanhToan)
    VALUES ('H3_HD','H3_HV','H3_LT','H3_A','H3_CTLT','20260501',N'Tiền mặt');
    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,SoLuong,DonGiaBan) VALUES ('H3_HD',1,'H3_GOI',1,5000000);
    UPDATE dbo.HOA_DON SET TrangThai=N'Đã thanh toán' WHERE MaHD='H3_HD';
    INSERT dbo.DANG_KY_GOI (MaDK,MaHV,MaGoi,MaLoaiDV,MaHD,MaCTHD,NgayBatDau,NgayKetThuc,SoBuoiPTConLai)
    VALUES ('H3_DK','H3_HV','H3_GOI','H3_DV','H3_HD',1,'20260501',@NgayMai,25);

    -- Đặt rồi chốt 10 buổi A trước khi điều chuyển, 12 buổi B sau khi điều chuyển.
    -- Đơn giá kỳ vọng được ấn định độc lập với truy vấn đối chiếu lịch sử.
    DECLARE @GiaiDoan int=1,@MaCT varchar(20)='H3_CTA',@CN varchar(20)='H3_A';
    WHILE @GiaiDoan<=2
    BEGIN
        IF @GiaiDoan=2
        BEGIN
            EXEC dbo.usp_DieuChuyenNhanSu 'H3_PT','H3_B',N'HLV',@T,N'Kiểm thử VĐ5';
            SET @CN='H3_B';
            SET @MaCT=(SELECT MaCongTac FROM dbo.LICH_SU_CONG_TAC
                       WHERE MaNV='H3_PT' AND MaCN='H3_B' AND TuLuc=@T AND DenLuc IS NULL);
            IF @MaCT IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC
                WHERE MaCongTac='H3_CTA' AND DenLuc=@T)
                THROW 51603,N'Hai khoảng công tác chưa nối đúng mốc.',1;
        END;
        INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,TrangThai,NgayTao)
        SELECT 'H3_HV','H3_PT',@CN,'H3_DK',b.Tu,DATEADD(HOUR,1,b.Tu),N'Đã đặt',DATEADD(HOUR,-2,b.Tu)
        FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(15),
                     (16),(17),(18),(19),(20),(21),(22),(23),(24),(25),(26),(30)) ds(Ngay)
        CROSS APPLY (VALUES (DATEADD(DAY,ds.Ngay-1,CONVERT(datetime2(0),'2026-06-01T09:00:00')))) b(Tu)
        WHERE (@GiaiDoan=1 AND ds.Ngay<=15) OR (@GiaiDoan=2 AND ds.Ngay>=16);
        UPDATE dbo.LICH_HEN_PT
        SET TrangThai=N'Đã hoàn thành',MaCongTacSnapshot=@MaCT,
            DonGiaHoaHongSnapshot=CASE WHEN BatDau<'20260620' THEN 90000 ELSE 100000 END,
            DiemDanhGia=CASE WHEN BatDau<'20260620' THEN 4 ELSE 5 END
        WHERE MaHLV='H3_PT' AND MaCN=@CN AND TrangThai=N'Đã đặt';
        SET @GiaiDoan+=1;
    END;
    -- Một lịch chưa chốt trong cùng tháng phải bị loại dù thuộc đúng HLV và CN.
    INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,NgayTao)
    VALUES ('H3_HV','H3_PT','H3_B','H3_DK','2026-06-28T09:00:00','2026-06-28T10:00:00','20260627');

    IF (SELECT COUNT(*) FROM dbo.LICH_HEN_PT WHERE MaHLV='H3_PT' AND TrangThai=N'Đã hoàn thành')<>22
        THROW 51903,N'Chưa đủ 22 buổi mẫu.',1;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
EXEC dbo.usp_TinhHoaHongVaHieuSuatPT 6,2026,NULL;
